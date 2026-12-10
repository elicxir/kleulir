#include "playback.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QJSEngine>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSettings>
#include <QThreadPool>
#include <QTimer>
#include <QUuid>

#include <algorithm>
#include <cmath>

#include "app.h"
#include "audio.h"
#include "library.h"
#include "mediakeys.h"
#include "session.h"
#include "util.h"

using eos::client::Player;
using eos::client::PlayerState;
using eos::client::PlayRecord;
using eos::client::SyncState;

namespace {

// A screenshot run is a test: it counts no plays, and plays on its own (nothing
// shared with the user's devices) unless KLEULIR_SHARED=1, for checking the shared
// queue against a test server.
bool screenshotRun() { return App::screenshotRun(); }
bool sharedInTests() { return qEnvironmentVariable("KLEULIR_SHARED") == "1"; }

// This device's id for the shared queue: made once, kept with the settings (so a
// KLEULIR_PROFILE run is a device of its own).
std::string deviceId() {
  QSettings settings;
  QString id = settings.value("sync/deviceId").toString();
  if (id.isEmpty()) {
    id = QStringLiteral("kleulir-") + QUuid::createUuid().toString(QUuid::WithoutBraces);
    settings.setValue("sync/deviceId", id);
  }
  return id.toStdString();
}

// ---- the local queue (plain servers), kept in the state folder ----

const QString kQueueState = QStringLiteral("queue");

QString queueJson(const SyncState& s, const QString& server) {
  QJsonArray entries;
  for (const auto& e : s.queue) entries.append(QJsonObject{{"e", qs(e.entry_id)}, {"t", qs(e.track_id)}});
  QJsonObject o{{"version", 2},
                {"server", server},
                {"queue", entries},
                {"current", qs(s.current_entry_id.value_or(""))},
                {"position", double(s.position_ms)},
                {"revision", double(s.revision)},
                {"at", double(s.at)}};
  if (s.volume) o["volume"] = *s.volume;
  if (s.muted) o["muted"] = *s.muted;
  if (s.repeat) o["repeat"] = qs(*s.repeat);
  return QString::fromUtf8(QJsonDocument(o).toJson(QJsonDocument::Compact));
}

std::optional<SyncState> readQueue(const QString& server) {
  const QJsonObject o = QJsonDocument::fromJson(App::loadState(kQueueState).toUtf8()).object();
  // Track ids only mean something to the server they came from (and an older
  // kleulir saved another shape).
  if (o.value("version").toInt() != 2 || o.value("server").toString() != server) return std::nullopt;
  SyncState s;
  for (const QJsonValue& v : o.value("queue").toArray())
    s.queue.push_back({v["e"].toString().toStdString(), v["t"].toString().toStdString()});
  const QString current = o.value("current").toString();
  if (!current.isEmpty()) s.current_entry_id = current.toStdString();
  s.position_ms = static_cast<int64_t>(o.value("position").toDouble());
  s.revision = static_cast<int64_t>(o.value("revision").toDouble());
  s.at = static_cast<int64_t>(o.value("at").toDouble());
  if (o.contains("volume")) s.volume = o.value("volume").toInt();
  if (o.contains("muted")) s.muted = o.value("muted").toBool();
  if (o.contains("repeat")) s.repeat = o.value("repeat").toString().toStdString();
  return s;
}

// The queue a plain server keeps, as a local queue: what to start from when it is newer
// than this computer's copy (`mine`) and not the same tracks (most likely the copy this
// computer sent itself).
std::optional<SyncState> fromServer(const eos::client::PlayQueue& saved, const std::optional<SyncState>& mine) {
  if (saved.songs.empty()) return std::nullopt;
  if (mine) {
    // A copy saved before kleulir kept the time: this computer's stays.
    const QDateTime changed = QDateTime::fromString(qs(saved.changed), Qt::ISODateWithMs);
    if (mine->at <= 0 || !changed.isValid() || changed.toMSecsSinceEpoch() <= mine->at) return std::nullopt;
    bool same = mine->queue.size() == saved.songs.size();
    for (size_t i = 0; same && i < saved.songs.size(); ++i) same = mine->queue[i].track_id == saved.songs[i].id;
    if (same) return std::nullopt;
  }
  SyncState s;
  for (size_t i = 0; i < saved.songs.size(); ++i)
    s.queue.push_back({"local-" + std::to_string(i + 1), saved.songs[i].id});
  size_t current = 0;
  if (saved.current_index && *saved.current_index >= 0 && static_cast<size_t>(*saved.current_index) < s.queue.size())
    current = static_cast<size_t>(*saved.current_index);
  else if (saved.current)
    for (size_t i = 0; i < saved.songs.size(); ++i)
      if (saved.songs[i].id == *saved.current) {
        current = i;
        break;
      }
  s.current_entry_id = s.queue[current].entry_id;
  s.position_ms = saved.position_ms;
  s.revision = 1;
  s.at = QDateTime::currentMSecsSinceEpoch();
  if (mine) {
    s.volume = mine->volume;
    s.muted = mine->muted;
    s.repeat = mine->repeat;
  }
  return s;
}

// ---- plays not yet sent: "<time in ms> <track id>", kept with the settings ----

std::vector<PlayRecord> readPlays(const QString& server) {
  const QSettings settings;
  std::vector<PlayRecord> plays;
  if (settings.value("plays/server").toString() != server) return plays;
  for (const QString& play : settings.value("plays/pending").toStringList()) {
    const qsizetype space = play.indexOf(QLatin1Char(' '));
    if (space > 0) plays.push_back({play.mid(space + 1).toStdString(), play.left(space).toLongLong()});
  }
  return plays;
}

void savePlays(const std::vector<PlayRecord>& plays, const QString& server) {
  QStringList list;
  for (const auto& p : plays) list << QString::number(p.time_ms) + QLatin1Char(' ') + qs(p.track_id);
  QSettings settings;
  settings.setValue("plays/server", server);
  settings.setValue("plays/pending", list);
}

// A track known from /rest only (Library::trackOf).
bool isPartial(const QVariantMap& track) { return track.value("partial").toBool(); }

}  // namespace

Playback::Playback(QObject* parent) : QObject(parent) {
  auto* audio = Audio::instance();
  auto readSound = [this, audio] {
    QMutexLocker lock(&soundMutex_);
    sound_.gain = audio->replayGain();
    sound_.preamp = audio->preamp();
    sound_.fallback = audio->fallback();
    sound_.format = audio->streamFormat() == "original" ? QString() : audio->streamFormat();
    sound_.bitRate = audio->streamBitRate();
  };
  readSound();
  connect(audio, &Audio::settingsChanged, this, readSound);
  connect(audio, &Audio::outputReplaced, this, [this] {
    if (player_) player_->set_output(Audio::instance()->output());
    setUpMediaKeys();
  });
  connect(audio, &Audio::pausedByKeys, this, [this](bool paused) { paused ? pause() : play(); });
  connect(audio, &Audio::nextByKeys, this, &Playback::next);
  connect(audio, &Audio::previousByKeys, this, &Playback::previous);
  setUpMediaKeys();

  positionTimer_ = new QTimer(this);
  positionTimer_->setInterval(200);
  connect(positionTimer_, &QTimer::timeout, this, [this] {
    const double now = player_ ? player_->position_ms() / 1000.0 : 0;
    if (qAbs(now - position_) < 0.05) return;
    position_ = now;
    emit positionChanged();
  });
  positionTimer_->start();

  queueSaveTimer_ = new QTimer(this);
  queueSaveTimer_->setSingleShot(true);
  connect(queueSaveTimer_, &QTimer::timeout, this, &Playback::sendQueue);

  connect(Session::instance(), &Session::changed, this, &Playback::sessionChanged);
  sessionChanged();
}

Playback::~Playback() { stop(); }

Playback* Playback::instance() {
  static Playback* playback = new Playback(QCoreApplication::instance());
  return playback;
}

Playback* Playback::create(QQmlEngine*, QJSEngine*) {
  QJSEngine::setObjectOwnership(instance(), QJSEngine::CppOwnership);
  return instance();
}

// ---- the session ----

void Playback::sessionChanged() {
  auto* session = Session::instance();
  if (session->state() == Session::LoggedOut) {
    stop();
    return;
  }
  auto api = session->api();
  if (session->state() == Session::Ready && api && api != api_) start(api);
}

void Playback::start(std::shared_ptr<eos::client::Api> api) {
  stop();
  api_ = std::move(api);
  const int generation = ++startGeneration_;
  // A plain OpenSubsonic server keeps a queue of its own (savePlayQueue): another client
  // may have left a newer one there.
  if (api_->options().api_key.empty() && !screenshotRun()) {
    Session::async([this, api = api_, generation] {
      std::optional<eos::client::PlayQueue> saved;
      try {
        saved = api->play_queue();
      } catch (const std::exception& e) {
        qWarning("kleulir: the server's play queue could not be read: %s", e.what());
      }
      Session::onMain([this, api, generation, saved] {
        if (generation == startGeneration_ && api == api_) startPlayer(saved);
      });
    });
    return;
  }
  startPlayer(std::nullopt);
}

void Playback::startPlayer(const std::optional<eos::client::PlayQueue>& saved) {
  const QString server = Session::instance()->serverUrl();

  eos::client::PlayerOptions o;
  o.track_info = [this](const std::string& id) { return infoOf(id); };
  // Converted by the server when the settings say so (Audio::streamFormat).
  o.stream_url = [this, api = api_.get()](const std::string& id) {
    const Sound s = sound();
    eos::client::StreamOptions stream;
    if (!s.format.isEmpty()) {
      stream.format = s.format.toStdString();
      stream.max_bit_rate = s.bitRate;
    }
    return api->stream_url(id, stream);
  };
  o.count_plays = !screenshotRun();
  o.pending_plays = readPlays(server);
  o.save_plays = [server](const std::vector<PlayRecord>& plays) { savePlays(plays, server); };
  // A plain OpenSubsonic server (no API key) has no shared queue: it is kept here, and
  // saved to the server as well.
  o.local = screenshotRun() && !sharedInTests();
  if (o.local || api_->options().api_key.empty()) {
    const auto mine = readQueue(server);
    const auto theirs = saved ? fromServer(*saved, mine) : std::nullopt;
    o.local_queue = theirs ? theirs : mine;
    const bool toServer = !o.local;
    o.save_local_queue = [this, server, toServer](const SyncState& s) {
      App::saveState(kQueueState, queueJson(s, server));
      if (toServer) QMetaObject::invokeMethod(this, [this, s] { saveToServer(s); });
    };
  }

  const eos::client::SyncDeviceInfo device{deviceId(), Session::deviceName().toStdString()};
  player_ = std::make_unique<Player>(api_, device, Audio::instance()->output(), std::move(o));
  player_->on_change = [this](const PlayerState& s, unsigned what) {
    QMetaObject::invokeMethod(this, [this, s, what] { apply(s, what); });
  };
  player_->on_error = [](const std::string& message) { qWarning("kleulir: the server refused: %s", message.c_str()); };
  player_->start();
  emit changed();
}

void Playback::stop() {
  ++startGeneration_;
  queueSaveTimer_->stop();
  queueToSend_.reset();
  queueSent_.clear();
  if (!player_) return;
  player_.reset();  // stops: the sound and the connection
  api_.reset();
  state_ = {};
  {
    QMutexLocker lock(&tracksMutex_);
    fetching_.clear();
  }
  updateMediaKeys();
  emit changed();
  emit queueChanged();
}

void Playback::saveToServer(const SyncState& s) {
  if (!player_) return;
  queueToSend_ = s;
  QStringList ids;
  for (const auto& e : s.queue) ids << qs(e.track_id);
  ids << QString::number(s.current_index() ? static_cast<int>(*s.current_index()) : -1);
  // Another track or another order: soon. Only the position moved on: twice a minute.
  const bool changed = ids != queueSent_;
  const qint64 wait = changed ? 1000 : queueSentAt_ + 30'000 - QDateTime::currentMSecsSinceEpoch();
  if (!queueSaveTimer_->isActive() || queueSaveTimer_->remainingTime() > wait)
    queueSaveTimer_->start(static_cast<int>(std::max<qint64>(wait, 0)));
}

void Playback::sendQueue() {
  if (!queueToSend_ || !api_) return;
  const SyncState s = *queueToSend_;
  queueToSend_.reset();
  std::vector<std::string> ids;
  QStringList sent;
  for (const auto& e : s.queue) {
    ids.push_back(e.track_id);
    sent << qs(e.track_id);
  }
  const int current = s.current_index() ? static_cast<int>(*s.current_index()) : -1;
  sent << QString::number(current);
  queueSent_ = sent;
  queueSentAt_ = QDateTime::currentMSecsSinceEpoch();
  // One at a time, in order: an older queue must not land after a newer one.
  static QThreadPool* const saves = newWorkers(1);
  saves->start([api = api_, ids = std::move(ids), current, position = s.position_ms] {
    try {
      api->save_play_queue(ids, std::max(current, 0), position);
    } catch (const std::exception& e) {
      qWarning("kleulir: the play queue could not be saved on the server: %s", e.what());
    }
  });
}

void Playback::apply(const PlayerState& state, unsigned what) {
  if (!player_) return;  // left over from a player that is gone
  state_ = state;
  if (what & eos::client::player_queue) {
    emit queueChanged();
    fetchMissing();
  }
  emit changed();
  updateMediaKeys();
}

// ---- reads ----

QString Playback::connection() const {
  if (!player_) return QStringLiteral("stopped");
  if (state_.local) return QStringLiteral("local");
  switch (state_.connection) {
    case eos::client::SyncStatus::connecting: return QStringLiteral("connecting");
    case eos::client::SyncStatus::connected: return QStringLiteral("connected");
    case eos::client::SyncStatus::unauthorized: return QStringLiteral("unauthorized");
    case eos::client::SyncStatus::unsupported: return QStringLiteral("unsupported");
    default: return QStringLiteral("stopped");
  }
}

QVariantList Playback::devices() const {
  QVariantList out;
  const std::string self = player_ ? deviceId() : std::string();
  for (const auto& d : state_.shared.devices)
    out.append(QVariantMap{{"id", qs(d.id)},
                           {"name", qs(d.name)},
                           {"client", qs(d.client)},
                           {"connected", d.connected},
                           {"active", d.active},
                           {"self", d.id == self},
                           {"volume", d.volume},
                           {"muted", d.muted}});
  return out;
}

QString Playback::activeDeviceName() const {
  if (state_.active || !state_.shared.active_device_id) return {};
  for (const auto& d : state_.shared.devices)
    if (d.id == *state_.shared.active_device_id) return qs(d.name);
  return qs(*state_.shared.active_device_id);
}

int Playback::currentIndex() const {
  if (!state_.current_entry_id) return -1;
  const auto& q = state_.shared.queue;
  for (size_t i = 0; i < q.size(); ++i)
    if (q[i].entry_id == *state_.current_entry_id) return static_cast<int>(i);
  return -1;
}

QVariantList Playback::queue() const {
  QVariantList out;
  for (const auto& e : state_.shared.queue)
    out.append(QVariantMap{{"entryId", qs(e.entry_id)}, {"trackId", qs(e.track_id)}});
  return out;
}

// ---- what is known about tracks ----

void Playback::remember(const QVariantList& tracks) {
  QMutexLocker lock(&tracksMutex_);
  for (const QVariant& t : tracks) {
    const QVariantMap map = t.toMap();
    const QString id = map.value("id").toString();
    if (id.isEmpty()) continue;
    // What /rest told does not replace what /ext told: it knows less.
    const auto known = tracks_.constFind(id);
    if (known != tracks_.constEnd() && isPartial(map) && !isPartial(*known)) continue;
    tracks_.insert(id, map);
  }
}

QVariantMap Playback::track(const QString& id) const {
  QMutexLocker lock(&tracksMutex_);
  return tracks_.value(id);
}

// Tracks another device put in the queue, or that were in it when kleulir started:
// asked for once each. On eos through /ext, which tells the albums a track is shown with
// (its virtual albums, the main album chosen for it); so are the queued tracks a page
// had from /rest only (a playlist, the starred songs).
void Playback::fetchMissing() {
  const bool eos = Session::instance()->eosFeatures();
  QStringList missing;
  {
    QMutexLocker lock(&tracksMutex_);
    for (const auto& e : state_.shared.queue) {
      const QString id = qs(e.track_id);
      const auto known = tracks_.constFind(id);
      const bool complete = known != tracks_.constEnd() && !(eos && isPartial(*known));
      if (complete || fetching_.contains(id) || missing.contains(id)) continue;
      missing << id;
      fetching_.insert(id);
    }
  }
  if (missing.isEmpty() || !api_) return;
  Session::async([this, api = api_, missing, eos] {
    QHash<QString, QVariantMap> found;
    for (const QString& id : missing) {
      try {
        found.insert(id, eos ? Library::trackOf(api->ext_song(id.toStdString()))
                             : Library::trackOf(api->song(id.toStdString()), true));
      } catch (const std::exception&) {
        // Gone, or the server is away: shown as far as it is known; asked again next time.
      }
    }
    Session::onMain([this, api, missing, found] {
      {
        QMutexLocker lock(&tracksMutex_);
        for (const QString& id : missing) fetching_.remove(id);
        if (api != api_) return;
        for (auto it = found.begin(); it != found.end(); ++it) tracks_.insert(it.key(), it.value());
      }
      if (found.isEmpty()) return;
      ++tracksRevision_;
      emit tracksChanged();
      updateMediaKeys();
    });
  });
}

Playback::Sound Playback::sound() const {
  QMutexLocker lock(&soundMutex_);
  return sound_;
}

namespace {

// The gain for a track of a converted stream, which carries no tags: what mpv would
// work out from them. The album's values when levelling by album (the track's where
// there are none), the pre-amp, and no more than its peak allows; the fallback when
// the track has no values or is not known yet.
double levelled(const QVariantMap& track, const QString& mode, double preamp, double fallback) {
  const QVariantMap rg = track.value("replayGain").toMap();
  const bool album = mode == "album" && rg.contains("albumGain");
  const QVariant gain = rg.value(album ? "albumGain" : "trackGain");
  if (!gain.isValid()) return fallback;
  double db = gain.toDouble() + preamp;
  const double peak = rg.value(album ? "albumPeak" : "trackPeak").toDouble();
  if (peak > 0) db = std::min(db, -20 * std::log10(peak));
  return db;
}

}  // namespace

// What the output and the system's media display are told (the player's thread).
eos::client::TrackInfo Playback::infoOf(const std::string& id) {
  eos::client::TrackInfo info;
  info.track_id = id;
  QVariantMap t;
  {
    QMutexLocker lock(&tracksMutex_);
    t = tracks_.value(qs(id));
  }
  info.title = t.value("title").toString().toStdString();
  info.artist = t.value("artist").toString().toStdString();
  info.album = t.value("album").toString().toStdString();
  const QString cover = t.value("coverArt").toString();
  if (!cover.isEmpty() && api_) info.cover_url = api_->cover_art_url(cover.toStdString(), 320);
  const Sound s = sound();
  // A converted stream has no tags: its gain is worked out here, for mpv too.
  info.tagless = !s.format.isEmpty();
  if (s.gain == "off")
    info.gain_db = 0;
  else if (info.tagless)
    info.gain_db = levelled(t, s.gain, s.preamp, s.fallback);
  else  // the Windows player, which reads no tags: the track's value
    info.gain_db = t.value("replayGain").toMap().contains("trackGain") ? t.value("gain").toDouble() + s.preamp
                                                                        : s.fallback;
  return info;
}

// ---- the media keys (for mpv; the Windows player has its own) ----

void Playback::setUpMediaKeys() {
  if (Audio::instance()->ownsMediaKeys()) {
    delete keys_;
    keys_ = nullptr;
    return;
  }
  if (keys_) return;
  keys_ = new MediaKeys(this);
  connect(keys_, &MediaKeys::playRequested, this, &Playback::play);
  connect(keys_, &MediaKeys::pauseRequested, this, &Playback::pause);
  connect(keys_, &MediaKeys::nextRequested, this, &Playback::next);
  connect(keys_, &MediaKeys::previousRequested, this, &Playback::previous);
  updateMediaKeys();
}

void Playback::updateMediaKeys() {
  if (!keys_) return;
  const QString id = qs(state_.current_track_id);
  if (id.isEmpty()) {
    keys_->setState(MediaKeys::Stopped);
    return;
  }
  const auto info = infoOf(state_.current_track_id);
  keys_->setTrack({{"title", qs(info.title)},
                   {"artist", qs(info.artist)},
                   {"album", qs(info.album)},
                   {"coverUrl", qs(info.cover_url)}});
  keys_->setState(state_.playing ? MediaKeys::Playing : MediaKeys::Paused);
}

// ---- commands ----

void Playback::playTracks(const QStringList& list, int index) {
  if (player_) player_->play_tracks(toStd(list), index);
}
void Playback::append(const QStringList& list) {
  if (player_) player_->append(toStd(list));
}
void Playback::playNext(const QStringList& list) {
  if (player_) player_->play_next(toStd(list));
}
void Playback::remove(const QString& entryId) {
  if (player_) player_->remove({entryId.toStdString()});
}
void Playback::move(const QString& entryId, int toIndex) {
  if (player_) player_->move(entryId.toStdString(), toIndex);
}
void Playback::clear() {
  if (player_) player_->clear();
}
void Playback::play() {
  if (player_) player_->play();
}
void Playback::pause() {
  if (player_) player_->pause();
}
void Playback::toggle() {
  if (player_) player_->toggle();
}
void Playback::next() {
  if (player_) player_->next();
}
void Playback::previous() {
  if (player_) player_->previous();
}
void Playback::seek(double seconds) {
  if (!player_) return;
  player_->seek(static_cast<int64_t>(seconds * 1000));
  position_ = seconds;  // shown at once; the timer follows the output from here
  emit positionChanged();
}
void Playback::jump(const QString& entryId) {
  if (player_) player_->jump(entryId.toStdString());
}
void Playback::setVolume(int volume) {
  if (player_) player_->set_volume(volume);
}
void Playback::setMuted(bool muted) {
  if (player_) player_->set_muted(muted);
}
void Playback::setRepeat(const QString& mode) {
  if (player_) player_->set_repeat(mode.toStdString());
}
void Playback::playHere() {
  if (player_) player_->play_here();
}
void Playback::transferTo(const QString& id) {
  if (!player_) return;
  if (id.toStdString() == deviceId()) {
    player_->play_here();
    return;
  }
  // The server moves the place over and tells every device; this one then follows.
  if (auto* sync = player_->sync()) sync->transfer(id.toStdString());
}
void Playback::forget(const QString& id) {
  if (auto* sync = player_ ? player_->sync() : nullptr) sync->forget(id.toStdString());
}
