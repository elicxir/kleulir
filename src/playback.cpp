#include "playback.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QJSEngine>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSettings>
#include <QTimer>
#include <QUuid>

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
                {"revision", double(s.revision)}};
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
  if (o.contains("volume")) s.volume = o.value("volume").toInt();
  if (o.contains("muted")) s.muted = o.value("muted").toBool();
  if (o.contains("repeat")) s.repeat = o.value("repeat").toString().toStdString();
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
  auto readGain = [this, audio] {
    gainOff_ = audio->replayGain() == "off";
    preamp_ = audio->preamp();
  };
  readGain();
  connect(audio, &Audio::settingsChanged, this, readGain);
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
  const QString server = Session::instance()->serverUrl();

  eos::client::PlayerOptions o;
  o.track_info = [this](const std::string& id) { return infoOf(id); };
  o.count_plays = !screenshotRun();
  o.pending_plays = readPlays(server);
  o.save_plays = [server](const std::vector<PlayRecord>& plays) { savePlays(plays, server); };
  // A plain OpenSubsonic server (no API key) has no shared queue: it is kept here.
  o.local = screenshotRun() && !sharedInTests();
  if (o.local || api_->options().api_key.empty()) {
    o.local_queue = readQueue(server);
    o.save_local_queue = [server](const SyncState& s) { App::saveState(kQueueState, queueJson(s, server)); };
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
  info.gain_db = gainOff_ ? 0 : t.value("gain").toDouble() + preamp_;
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
