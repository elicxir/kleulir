#include "library.h"

#include <QCoreApplication>
#include <QDateTime>
#include <algorithm>
#include <map>
#include <set>
#include <tuple>
#include <QHash>
#include <QSet>
#include <QJSEngine>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocale>
#include <QSettings>
#include <QThreadPool>
#include <QTimer>

#include "cache.h"

#include "session.h"
#include "util.h"

using namespace eos::client;

namespace {

QString capitalized(const QString& s) { return s.left(1).toUpper() + s.mid(1); }

// Stars and unstars go to the server through this one thread, in order.
QThreadPool* starWrites() {
  static QThreadPool* const pool = newWorkers(1);
  return pool;
}

// A link the server worked out itself (by a rule or a language model), not one a tag or
// a person states.
bool estimated(const std::string& provenance) { return provenance == "rule" || provenance == "llm"; }

// The artist as a song or an album shows it.
template <typename T>
QString shownArtist(const T& item) {
  return qs(item.display_artist.empty() ? item.artist : item.display_artist);
}

// Reads a paged /ext list to its end: `fetch(page)` gets one page, `each(item)` takes
// every item.
template <typename Fetch, typename Each>
void eachPage(Fetch fetch, Each each) {
  const int step = 500;
  for (int offset = 0;; offset += step) {
    const auto page = fetch(Paging{.limit = step, .offset = offset});
    for (const auto& item : page.items) each(item);
    if (page.items.empty() || offset + step >= page.total) break;
  }
}

QVariantMap albumMap(const Album& a) {
  return {
      {"id", qs(a.id)},
      {"title", qs(a.name)},
      {"artist", shownArtist(a)},
      {"year", a.year.value_or(0)},
      {"kind", a.kind.empty() ? QStringLiteral("physical") : qs(a.kind)},
      {"coverArt", qs(a.cover_art)},
      {"songCount", a.song_count},
      {"duration", a.duration},
      {"starred", a.starred.has_value()},
      {"created", qs(a.created)},
      {"artistId", qs(a.artist_id)},
  };
}

QVariantMap trackMap(const Song& s, const QString& work) {
  return {
      {"id", qs(s.id)},
      {"title", qs(s.title)},
      {"artist", shownArtist(s)},
      // The first artist's page is where a click on the name goes.
      {"artistId", qs(!s.artists.empty() && !s.artists[0].id.empty() ? s.artists[0].id : s.artist_id)},
      {"artistName", qs(!s.artists.empty() && !s.artists[0].name.empty() ? s.artists[0].name : s.artist)},
      {"duration", s.duration},
      {"coverArt", qs(s.cover_art)},
      {"work", work},
      {"album", qs(s.album)},
      {"albumId", qs(s.album_id)},
      // The virtual albums it is on, in the server's order (eos only): the first one's
      // cover is the track's own, unless set otherwise.
      {"virtualAlbumIds", [&s] {
         QStringList ids;
         for (const std::string& id : s.virtual_album_ids) ids << qs(id);
         return ids;
       }()},
      // The album chosen to stand for it (eos); its coverArt above is then that album's.
      {"mainAlbumId", qs(s.main_album_id.value_or(""))},
      {"starred", s.starred.has_value()},
      // The user's rating, 1 to 5; 0 when there is none.
      {"rating", s.user_rating.value_or(0)},
      {"estimated", estimated(s.arrangement_provenance.value_or(""))},
      // Other recordings of the same composition (eos only).
      {"variations", s.variation_count},
      // ReplayGain of the track in dB; 0 when the file has none.
      {"gain", s.replay_gain ? s.replay_gain->track_gain.value_or(0.0) : 0.0},
      // All of the file's ReplayGain values (gains in dB, peaks as amplitude), for a
      // stream the server converts, which has no tags to read: absent when it has none.
      {"replayGain", [&s] {
         QVariantMap rg;
         if (!s.replay_gain) return rg;
         const auto put = [&rg](const char* key, const std::optional<double>& v) {
           if (v) rg.insert(QLatin1String(key), *v);
         };
         put("trackGain", s.replay_gain->track_gain);
         put("albumGain", s.replay_gain->album_gain);
         put("trackPeak", s.replay_gain->track_peak);
         put("albumPeak", s.replay_gain->album_peak);
         return rg;
       }()},
  };
}

}  // namespace

QVariantMap Library::trackOf(const Song& song, bool partial) {
  QVariantMap map = trackMap(song, {});
  if (partial) map["partial"] = true;
  return map;
}

QVariantMap Library::albumById(const QString& id) const {
  if (id.isEmpty()) return {};
  for (const QVariant& a : albums_) {
    const QVariantMap album = a.toMap();
    if (album.value("id").toString() == id) return album;
  }
  return {};
}

QString Library::mainAlbumOf(const QString& songId, const QString& known) const {
  return mainAlbums_.value(songId, known);
}

void Library::setMainAlbum(const QString& songId, const QString& albumId) {
  auto api = Session::instance()->api();
  if (!api || songId.isEmpty()) return;

  const bool had = mainAlbums_.contains(songId);
  const QString before = mainAlbums_.value(songId);
  const auto apply = [this, songId](bool set, const QString& id) {
    if (set)
      mainAlbums_.insert(songId, id);
    else
      mainAlbums_.remove(songId);
    ++mainAlbumRevision_;
    emit mainAlbumsChanged();
  };
  apply(true, albumId);
  details_.clear();  // their songs' main albums are now out of date
  forgetExt();

  Session::async([this, api, songId, albumId, had, before, apply] {
    try {
      if (albumId.isEmpty())
        api->clear_main_album(songId.toStdString());
      else
        api->set_main_album(songId.toStdString(), albumId.toStdString());
    } catch (const std::exception& e) {
      report(e);
      deliver(api, [had, before, apply] { apply(had, before); });
    }
  });
}

bool Library::includeEstimatedSetting() { return QSettings().value("library/includeEstimated", true).toBool(); }

bool Library::includeEstimated() const { return includeEstimatedSetting(); }

void Library::setIncludeEstimated(bool include) {
  if (include == includeEstimated()) return;
  QSettings().setValue("library/includeEstimated", include);
  if (auto api = Session::instance()->api()) api->set_include_estimated(include);
  emit includeEstimatedChanged();
  // What was read with the other setting goes; pages opened from now on read anew.
  details_.clear();
  forgetExt();
  if (Session::instance()->state() == Session::Ready) refreshAll();
}

int Library::ratingOf(const QString& id, int known) const { return ratings_.value(id, known); }

void Library::setRating(const QStringList& ids, int rating) {
  auto api = Session::instance()->api();
  rating = qBound(0, rating, 5);
  if (!api || ids.isEmpty()) return;

  // Shown at once; put back if the server refuses.
  QHash<QString, std::optional<int>> before;
  for (const QString& id : ids) {
    before.insert(id, ratings_.contains(id) ? std::optional(ratings_.value(id)) : std::nullopt);
    ratings_.insert(id, rating);
  }
  ++ratingRevision_;
  emit ratingsChanged();

  // In order, with the stars: a quick change and another of the same song must reach
  // the server in that order.
  starWrites()->start([this, api, ids, rating, before] {
    QString error;
    for (const QString& id : ids) {
      try {
        api->set_rating(id.toStdString(), rating);
      } catch (const std::exception& e) {
        error = describe(e);
        break;
      }
    }
    if (error.isEmpty()) return;
    deliver(api, [this, ids, rating, before, error] {
      bool changed = false;
      for (const QString& id : ids) {
        // A later change of the same song stays.
        if (ratings_.value(id, -1) != rating) continue;
        const auto was = before.value(id);
        if (was)
          ratings_.insert(id, *was);
        else
          ratings_.remove(id);
        changed = true;
      }
      if (changed) {
        ++ratingRevision_;
        emit ratingsChanged();
      }
      emit problem(error);
    });
  });
}

Library::Library(QObject* parent) : QObject(parent) {
  // Show last run's album list at once; the server's answer replaces it.
  server_ = Session::instance()->serverUrl();
  loadCachedAlbums();
  if (Session::instance()->state() == Session::Ready) refreshAll();

  connect(Session::instance(), &Session::changed, this, [this] {
    const Session* session = Session::instance();
    // Another server, or nobody logged in: nothing of the last one may stay.
    if (session->state() == Session::LoggedOut || session->serverUrl() != server_) {
      const bool otherServer = session->serverUrl() != server_;
      server_ = session->serverUrl();
      reset();
      if (otherServer && session->state() != Session::LoggedOut) {
        loadCachedAlbums();
        if (!albums_.isEmpty()) emit albumsChanged();
      }
    }
    if (session->state() != Session::Ready) return;

    if (artists_.isEmpty()) refreshArtists();
    if (playlists_.isEmpty()) refreshPlaylists();
    if (!deferred_.isEmpty()) {
      const auto calls = deferred_;
      deferred_.clear();
      for (const auto& call : calls) call();
    }
    if (!fresh_ && !loading_) refresh();
  });

  // kleulir stays in the tray for days: pick up what was added to the server meanwhile.
  auto* timer = new QTimer(this);
  timer->setInterval(15 * 60 * 1000);
  connect(timer, &QTimer::timeout, this, [this] {
    if (Session::instance()->state() == Session::Ready && !loading_) refreshAll();
  });
  timer->start();
}

void Library::refreshAll() {
  refresh();
  refreshArtists();
  refreshPlaylists();
}

// Forgets everything that came from a server.
void Library::reset() {
  ++generation_;
  deferred_.clear();
  details_.clear();
  forgetExt();
  fresh_ = false;
  if (!albums_.isEmpty()) {
    albums_.clear();
    emit albumsChanged();
  }
  if (!artists_.isEmpty()) {
    artists_.clear();
    emit artistsChanged();
  }
  if (!playlists_.isEmpty()) {
    playlists_.clear();
    emit playlistsChanged();
  }
  pendingStars_.clear();
  ++starSession_;
  if (!ratings_.isEmpty()) {
    ratings_.clear();
    ++ratingRevision_;
    emit ratingsChanged();
  }
  if (!starred_.isEmpty()) {
    starred_.clear();
    ++starRevision_;
    emit starsChanged();
  }
  if (loading_ || !error_.isEmpty()) {
    loading_ = false;
    error_.clear();
    emit statusChanged();
  }
}

// Hands an answer to the main thread, unless the session it was asked in is over
// (logged out, or logged in again): it would put one server's data into another's.
void Library::deliver(const std::shared_ptr<eos::client::Api>& api, std::function<void()> done) {
  Session::onMain([api, done = std::move(done)] {
    if (Session::instance()->api() == api) done();
  });
}

// For a failed call, from the worker thread: the UI says so instead of showing nothing.
void Library::report(const std::exception& e) {
  const QString text = describe(e);
  Session::onMain([this, text] { emit problem(text); });
}

Library* Library::instance() {
  static Library* library = new Library(QCoreApplication::instance());
  return library;
}

Library* Library::create(QQmlEngine*, QJSEngine*) {
  QJSEngine::setObjectOwnership(instance(), QJSEngine::CppOwnership);
  return instance();
}

void Library::refresh() {
  auto api = Session::instance()->api();
  if (!api) return;
  const bool eos = Session::instance()->eosFeatures();
  const int generation = ++generation_;
  loading_ = true;
  error_.clear();
  details_.clear();
  forgetExt();
  emit statusChanged();
  const QString cacheFile = cache::folder(Session::instance()->serverUrl()) + "/albums.json";

  Session::async([this, api, eos, generation, cacheFile] {
    QVariantList list;
    QString error;
    try {
      if (eos) {
        // /ext lists physical and virtual albums together, in reading order.
        eachPage([&](const Paging& page) { return api->ext_albums("all", page); },
                 [&](const Album& a) { list.append(albumMap(a)); });
      } else {
        const int step = 500;
        for (int offset = 0;; offset += step) {
          const auto page = api->album_list({.type = "alphabeticalByName", .size = step, .offset = offset});
          for (const Album& a : page) list.append(albumMap(a));
          if (static_cast<int>(page.size()) < step) break;
        }
      }
    } catch (const std::exception& e) {
      error = describe(e);
    }
    if (error.isEmpty())
      cache::write(cacheFile, QJsonDocument(QJsonArray::fromVariantList(list)).toJson(QJsonDocument::Compact));
    deliver(api, [this, list, error, generation] {
      if (generation != generation_) return;
      loading_ = false;
      error_ = error;
      if (error.isEmpty()) {
        fresh_ = true;
        // Leave the list alone when nothing changed, so the grid is not rebuilt.
        absorbStars(list);
        if (albums_ != list) {
          albums_ = list;
          emit albumsChanged();
        }
      }
      emit statusChanged();
    });
  });
}

void Library::loadCachedAlbums() {
  const QString folder = cache::folder(Session::instance()->serverUrl());
  if (folder.isEmpty()) return;
  const QJsonDocument doc = QJsonDocument::fromJson(cache::read(folder + "/albums.json"));
  if (doc.isArray()) albums_ = doc.array().toVariantList();
}

void Library::loadAlbum(const QString& id) {
  // Opening an album again is instant; refresh() drops these.
  if (const auto found = details_.constFind(id); found != details_.constEnd()) {
    const QVariantMap album = *found;
    Session::onMain([this, id, album] { emit albumLoaded(id, album); });
    return;
  }
  const bool eos = Session::instance()->eosFeatures();

  fetch([this, id] { loadAlbum(id); },
        [eos, id](Api& api) {
          QVariantMap album;
          QVariantList tracks;
          if (eos) {
            const auto detail = api.ext_album(id.toStdString());
            album = albumMap(detail.album);
            // In the album's own order; each song is labelled with its works, so the page can
            // head runs of songs from one work without moving any song.
            QHash<QString, QStringList> works;
            for (const TitleGroup& group : api.album_titles(id.toStdString()))
              if (group.title)
                for (const Song& s : group.songs) works[qs(s.id)].append(qs(group.title->name));
            // A virtual album is headed by work. A physical album is never cut into works:
            // one of several discs is headed by disc alone ("Disc 1"), one of a single disc
            // gets no headings.
            QSet<int> discs;
            for (const Song& s : detail.album.songs) discs.insert(s.disc_number.value_or(1));
            const bool isVirtual = album.value("kind").toString() == QLatin1String("virtual");
            const bool byDisc = discs.size() > 1 && !isVirtual;
            for (const Song& s : detail.album.songs)
              tracks.append(trackMap(s, byDisc      ? QStringLiteral("Disc %1").arg(s.disc_number.value_or(1))
                                        : isVirtual ? works.value(qs(s.id)).join(" / ")
                                                    : QString()));
          } else {
            const auto full = api.album(id.toStdString());
            album = albumMap(full);
            for (const Song& s : full.songs) tracks.append(trackMap(s, {}));
          }
          // One heading for the whole album (a single work, or none) would only repeat the
          // album's name: the page shows headings when there are at least two.
          QSet<QString> sections;
          for (const QVariant& t : tracks) sections.insert(t.toMap().value("work").toString());
          album["sections"] = sections.size() > 1;
          album["tracks"] = tracks;
          return album;
        },
        [this, id](const QVariantMap& album) {
          if (album.contains("error")) {
            emit albumFailed(id, album.value("error").toString());
            return;
          }
          details_.insert(id, album);
          emit albumLoaded(id, album);
        });
}

void Library::absorbStars(const QVariantList& items) {
  bool changed = false;
  for (const QVariant& item : items) {
    const QVariantMap map = item.toMap();
    const QString id = map.value("id").toString();
    // A star still on its way to the server: this answer may have been made before it.
    if (id.isEmpty() || pendingStars_.contains(id)) continue;
    const bool on = map.value("starred").toBool();
    if (on != starred_.contains(id)) {
      changed = true;
      if (on)
        starred_.insert(id);
      else
        starred_.remove(id);
    }
  }
  if (changed) {
    ++starRevision_;
    emit starsChanged();
  }
}

void Library::setStarred(const QStringList& ids, bool starred) {
  auto api = Session::instance()->api();
  if (!api || ids.isEmpty()) return;

  // Shown at once; the server is told after.
  for (const QString& id : ids) {
    PendingStar& pending = pendingStars_[id];
    if (pending.count++ == 0) pending.confirmed = starred_.contains(id);
    if (starred)
      starred_.insert(id);
    else
      starred_.remove(id);
  }
  ++starRevision_;
  emit starsChanged();

  // One at a time, in the order they were made: a quick star and unstar of the same
  // song must reach the server in that order, or it would keep the first.
  const int session = starSession_;
  starWrites()->start([this, api, ids, starred, session] {
    QString error;
    try {
      if (starred)
        api->star(toStd(ids));
      else
        api->unstar(toStd(ids));
    } catch (const std::exception& e) {
      error = describe(e);
    }
    Session::onMain([this, api, ids, starred, session, error] {
      if (session != starSession_) return;  // logged out since: reset() forgot these
      const bool current = Session::instance()->api() == api;
      bool changed = false;
      for (const QString& id : ids) {
        const auto found = pendingStars_.find(id);
        if (found == pendingStars_.end()) continue;
        if (error.isEmpty()) found->confirmed = starred;
        if (--found->count > 0) continue;  // a later change is still on its way
        // The last change of this one is through: show what the server holds, which
        // undoes the changes it refused.
        const bool confirmed = found->confirmed;
        pendingStars_.erase(found);
        if (current && confirmed != starred_.contains(id)) {
          if (confirmed)
            starred_.insert(id);
          else
            starred_.remove(id);
          changed = true;
        }
      }
      if (changed) {
        ++starRevision_;
        emit starsChanged();
      }
      if (!current) return;
      if (error.isEmpty())
        emit starsSaved(ids, starred);
      else
        emit problem(error);
    });
  });
}

void Library::loadGenres() {
  fetch([this] { loadGenres(); },
        [](Api& api) {
          auto genres = api.genres();
          std::sort(genres.begin(), genres.end(), [](const Genre& a, const Genre& b) {
            return QString::localeAwareCompare(qs(a.name), qs(b.name)) < 0;
          });
          QVariantList list;
          for (const Genre& g : genres) {
            if (g.name.empty()) continue;
            list.append(QVariantMap{{"name", qs(g.name)}, {"songCount", g.song_count}, {"albumCount", g.album_count}});
          }
          return QVariantMap{{"items", list}};
        },
        [this](const QVariantMap& answer) {
          emit genresLoaded(answer.value("items").toList(), answer.value("error").toString());
        });
}

void Library::loadGenre(const QString& name) {
  fetch([this, name] { loadGenre(name); },
        [name](Api& api) {
          QVariantList albums;
          const int step = 500;
          for (int offset = 0;; offset += step) {
            const auto page = api.album_list({.type = "byGenre", .size = step, .offset = offset, .genre = name.toStdString()});
            for (const Album& a : page) albums.append(albumMap(a));
            if (static_cast<int>(page.size()) < step) break;
          }
          return QVariantMap{{"name", name}, {"albums", albums}};
        },
        [this, name](const QVariantMap& genre) { emit genreLoaded(name, genre); });
}

void Library::search(const QString& query) {
  const QString text = query.trimmed();
  if (text.isEmpty()) {
    emit searchLoaded(query, {});
    return;
  }
  const bool eos = Session::instance()->eosFeatures();

  fetch([this, query] { search(query); },
        [eos, text](Api& api) {
          QVariantList albums, songs;
          if (eos) {
            // /ext groups hits by composition; the songs of those groups come first.
            const auto found = api.ext_search(text.toStdString(), 30);
            QSet<QString> seen;
            const auto add = [&](const Song& s) {
              const QString id = qs(s.id);
              if (seen.contains(id)) return;
              seen.insert(id);
              songs.append(trackMap(s, {}));
            };
            for (const auto& hit : found.compositions)
              for (const Song& s : hit.songs) add(s);
            for (const Song& s : found.songs) add(s);
            for (const Album& a : found.albums) albums.append(albumMap(a));
          } else {
            const auto found = api.search({.query = text.toStdString(), .album_count = 30, .song_count = 50});
            for (const Song& s : found.songs) songs.append(trackMap(s, {}));
            for (const Album& a : found.albums) albums.append(albumMap(a));
          }
          return QVariantMap{{"albums", albums}, {"songs", songs}};
        },
        [this, query](const QVariantMap& result) { emit searchLoaded(query, result); });
}

// ---- loads ---------------------------------------------------------------------

void Library::fetch(std::function<void()> again, std::function<QVariantMap(Api&)> work,
                    std::function<void(const QVariantMap&)> done) {
  auto api = Session::instance()->api();
  if (!api) {
    // Still reconnecting (what is on screen came from the cache): ask once the session
    // is ready.
    deferred_.append(std::move(again));
    return;
  }
  Session::async([this, api, work = std::move(work), done = std::move(done)] {
    QVariantMap answer;
    try {
      answer = work(*api);
    } catch (const std::exception& e) {
      answer = {{"error", describe(e)}};
    }
    deliver(api, [this, answer, done] {
      for (const char* key : {"albums", "songs", "tracks"}) absorbStars(answer.value(QLatin1String(key)).toList());
      done(answer);
    });
  });
}

QVariantMap Library::listedTrack(Api& api, const Song& song, bool eos) {
  QVariantMap track = trackOf(song, true);
  if (!eos) return track;
  const QString id = qs(song.id);
  QVariantMap ext;
  {
    QMutexLocker lock(&extMutex_);
    ext = ext_.value(id);
  }
  if (ext.isEmpty()) {
    try {
      const QVariantMap full = trackMap(api.ext_song(song.id), {});
      for (const char* key : {"virtualAlbumIds", "mainAlbumId", "estimated", "variations"})
        ext.insert(QLatin1String(key), full.value(QLatin1String(key)));
    } catch (const std::exception&) {
      return track;  // as /rest gave it, with its own album
    }
    QMutexLocker lock(&extMutex_);
    ext_.insert(id, ext);
  }
  // The rest (its stars, its cover) stays as the list just gave it.
  track.insert(ext);
  track.remove("partial");
  return track;
}

void Library::forgetExt() {
  QMutexLocker lock(&extMutex_);
  ext_.clear();
}

void Library::loadStarred() {
  const bool eos = Session::instance()->eosFeatures();
  fetch([this] { loadStarred(); },
        [this, eos](Api& api) {
          QVariantList albums, songs;
          const auto found = api.starred();
          for (const Album& a : found.albums) albums.append(albumMap(a));
          for (const Song& s : found.songs) songs.append(listedTrack(api, s, eos));  // getStarred2 is /rest
          return QVariantMap{{"albums", albums}, {"songs", songs}};
        },
        [this](const QVariantMap& result) { emit starredLoaded(result); });
}

void Library::loadRandomSongs(int size, const QString& purpose) {
  const int wanted = qBound(1, size, 500);
  // getRandomSongs is plain Subsonic: no main album, no virtual albums. On eos each song
  // is asked for again through /ext, which has them (one call a song: there is no batch).
  const bool eos = Session::instance()->eosFeatures();
  fetch([this, size, purpose] { loadRandomSongs(size, purpose); },
        [wanted, eos](Api& api) {
          QVariantList songs;
          for (const Song& s : api.random_songs({.size = wanted})) {
            if (eos) {
              try {
                songs.append(trackMap(api.ext_song(s.id), {}));
                continue;
              } catch (const std::exception&) {
                // Shown as getRandomSongs gave it, with its own album.
              }
            }
            songs.append(trackOf(s, true));
          }
          return QVariantMap{{"songs", songs}};
        },
        [this, purpose](const QVariantMap& result) { emit randomSongsLoaded(purpose, result); });
}

// ---- artists -------------------------------------------------------------------

void Library::refreshArtists() {
  auto api = Session::instance()->api();
  if (!api) return;
  // An eos server lists everybody who is credited on anything; getArtists knows the
  // album artists only, so a composer or a guest would have no entry.
  const bool everyone = Session::instance()->hasFeature(QStringLiteral("artistDetail"));
  Session::async([this, api, everyone] {
    QVariantList list;
    try {
      if (everyone) {
        for (const ArtistInfo& a : api->ext_artists()) {
          if (a.album_count == 0 && a.song_count == 0 && a.roles.empty()) continue;  // nothing is theirs any more
          list.append(QVariantMap{
              {"id", qs(a.id)},
              {"name", qs(a.name)},
              {"albumCount", a.album_count},
              {"songCount", a.song_count},
              {"index", QString()},
              {"coverArt", qs(a.cover_art)},
          });
        }
      } else {
        const auto all = api->artists();
        for (const ArtistIndex& group : all.index) {
          for (const Artist& a : group.artists) {
            list.append(QVariantMap{
                {"id", qs(a.id)},
                {"name", qs(a.name)},
                {"albumCount", a.album_count},
                {"songCount", 0},
                {"index", qs(group.name)},
                // The artist's picture; empty for most (the server has one only when given).
                {"coverArt", qs(a.cover_art)},
            });
          }
        }
      }
    } catch (const std::exception& e) {
      report(e);
      return;  // keep what we have
    }
    deliver(api, [this, list] {
      if (artists_ == list) return;
      artists_ = list;
      emit artistsChanged();
    });
  });
}

namespace {

// The roles an artist can have on a song, in the order they are named.
const char* const kRoles[] = {"artist", "composer", "lyricist", "arranger", "conductor", "performer"};
const char* const kRoleNames[] = {"Artist", "Composer", "Lyricist", "Arranger", "Conductor", "Performer"};

// An artist's songs, each once, under a heading that says what the artist did on it
// ("Artist · Composer", "Composer", ...). Headings come in the order of the roles; the
// songs keep the server's order (by release).
QVariantList creditedSongs(const std::vector<ArtistCredit>& credits) {
  struct Entry {
    const Song* song;
    unsigned roles = 0;  // bit i: kRoles[i]; bit 6: anything else
  };
  std::vector<Entry> entries;
  QHash<QString, int> at;
  for (const ArtistCredit& credit : credits) {
    unsigned bit = 1u << 6;
    for (int i = 0; i < 6; ++i)
      if (credit.role == kRoles[i]) bit = 1u << i;
    for (const Song& s : credit.songs) {
      const QString id = qs(s.id);
      auto found = at.find(id);
      if (found == at.end()) {
        at.insert(id, static_cast<int>(entries.size()));
        entries.push_back({&s, bit});
      } else {
        entries[*found].roles |= bit;
      }
    }
  }
  auto label = [](unsigned roles) {
    QStringList names;
    for (int i = 0; i < 6; ++i)
      if (roles & (1u << i)) names << QString::fromLatin1(kRoleNames[i]);
    if (roles & (1u << 6)) names << QStringLiteral("Other");
    return names.join(QStringLiteral(" · "));
  };
  // By the first role, the songs with more of the artist's roles ahead: "Artist ·
  // Composer", "Artist", "Composer".
  auto rank = [](unsigned roles) {
    unsigned key = 0;
    for (int i = 0; i < 7; ++i) key = key * 2 + ((roles >> i) & 1u);
    return ~key;
  };
  std::stable_sort(entries.begin(), entries.end(),
                   [&](const Entry& a, const Entry& b) { return rank(a.roles) < rank(b.roles); });
  QVariantList songs;
  for (const Entry& e : entries) songs.append(trackMap(*e.song, label(e.roles)));
  return songs;
}

}  // namespace

void Library::loadArtist(const QString& id) {
  const bool detailed = Session::instance()->hasFeature(QStringLiteral("artistDetail"));
  fetch([this, id] { loadArtist(id); },
        [id, detailed](Api& api) {
          QVariantList albums, songs;
          QString name, coverArt;
          if (detailed) {
            const auto detail = api.ext_artist(id.toStdString());
            for (const Album& a : detail.albums) albums.append(albumMap(a));
            songs = creditedSongs(detail.credits);
            name = qs(detail.artist.name);
            coverArt = qs(detail.artist.cover_art);
          } else {
            const auto artist = api.artist(id.toStdString());
            for (const Album& a : artist.albums) albums.append(albumMap(a));
            name = qs(artist.name);
            coverArt = qs(artist.cover_art);
          }
          return QVariantMap{{"id", id}, {"name", name}, {"albums", albums}, {"songs", songs}, {"coverArt", coverArt}};
        },
        [this, id](const QVariantMap& artist) { emit artistLoaded(id, artist); });
}

// ---- playlists -----------------------------------------------------------------

namespace {

QVariantMap playlistMap(const Playlist& p) {
  return {
      {"id", qs(p.id)},         {"name", qs(p.name)},   {"songCount", p.song_count},
      {"duration", p.duration}, {"owner", qs(p.owner)}, {"comment", qs(p.comment)},
  };
}

// "Added to <where>", or "Added 3 tracks to <where>".
QString addedTo(qsizetype count, const QString& where) {
  const QString added = count == 1 ? QStringLiteral("Added") : QStringLiteral("Added %1 tracks").arg(count);
  return where.isEmpty() ? added : added + QStringLiteral(" to ") + where;
}

}  // namespace

void Library::refreshPlaylists() {
  auto api = Session::instance()->api();
  if (!api) return;
  Session::async([this, api] {
    QVariantList list;
    try {
      for (const Playlist& p : api->playlists()) list.append(playlistMap(p));
    } catch (const std::exception& e) {
      report(e);
      return;
    }
    deliver(api, [this, list] {
      if (playlists_ == list) return;
      playlists_ = list;
      emit playlistsChanged();
    });
  });
}

void Library::loadPlaylist(const QString& id) {
  const bool eos = Session::instance()->eosFeatures();
  fetch([this, id] { loadPlaylist(id); },
        [this, id, eos](Api& api) {
          const auto p = api.playlist(id.toStdString());
          QVariantMap map = playlistMap(p);
          QVariantList tracks;
          for (const Song& s : p.songs) tracks.append(listedTrack(api, s, eos));  // getPlaylist is /rest
          map["tracks"] = tracks;
          return map;
        },
        [this, id](const QVariantMap& playlist) { emit playlistLoaded(id, playlist); });
}

void Library::createPlaylist(const QString& name, const QStringList& songIds) {
  auto api = Session::instance()->api();
  if (!api || name.trimmed().isEmpty()) return;
  Session::async([this, api, name, songIds] {
    try {
      const auto created = api->create_playlist(name.trimmed().toStdString(), toStd(songIds));
      const QString id = qs(created.id);
      deliver(api, [this, id, name, count = songIds.size()] {
        refreshPlaylists();
        emit playlistCreated(id, name.trimmed());
        if (count > 0) emit notice(addedTo(count, QStringLiteral("new playlist ") + name.trimmed()));
      });
    } catch (const std::exception& e) {
      report(e);
    }
  });
}

void Library::addToPlaylist(const QString& id, const QStringList& songIds) {
  auto api = Session::instance()->api();
  if (!api || songIds.isEmpty()) return;
  Session::async([this, api, id, songIds] {
    try {
      PlaylistUpdate update;
      update.add_song_ids = toStd(songIds);
      api->update_playlist(id.toStdString(), update);
      deliver(api, [this, id, count = songIds.size()] {
        refreshPlaylists();
        emit playlistChanged(id);
        QString name;
        for (const QVariant& p : playlists_) {
          const QVariantMap map = p.toMap();
          if (map.value("id").toString() == id) name = map.value("name").toString();
        }
        emit notice(addedTo(count, name));
      });
    } catch (const std::exception& e) {
      report(e);
    }
  });
}

void Library::removeFromPlaylist(const QString& id, const QVariantList& indexes) {
  auto api = Session::instance()->api();
  if (!api || indexes.isEmpty()) return;
  Session::async([this, api, id, indexes] {
    try {
      PlaylistUpdate update;
      for (const QVariant& index : indexes) update.remove_indexes.push_back(index.toInt());
      api->update_playlist(id.toStdString(), update);
      deliver(api, [this, id] {
        refreshPlaylists();
        emit playlistChanged(id);
      });
    } catch (const std::exception& e) {
      report(e);
    }
  });
}

void Library::renamePlaylist(const QString& id, const QString& name) {
  auto api = Session::instance()->api();
  if (!api || name.trimmed().isEmpty()) return;
  Session::async([this, api, id, name] {
    try {
      PlaylistUpdate update;
      update.name = name.trimmed().toStdString();
      api->update_playlist(id.toStdString(), update);
      deliver(api, [this, id] {
        refreshPlaylists();
        emit playlistChanged(id);
      });
    } catch (const std::exception& e) {
      report(e);
    }
  });
}

void Library::deletePlaylist(const QString& id) {
  auto api = Session::instance()->api();
  if (!api) return;
  Session::async([this, api, id] {
    try {
      api->delete_playlist(id.toStdString());
      deliver(api, [this, id] {
        refreshPlaylists();
        emit playlistDeleted(id);
      });
    } catch (const std::exception& e) {
      report(e);
    }
  });
}

// ---- eos: works, compositions, versions, folders --------------------------------

namespace {

QString names(const std::vector<ArtistRef>& artists) {
  QStringList out;
  for (const ArtistRef& a : artists) out << qs(a.name);
  return out.join(QStringLiteral(", "));
}

// What an arrangement is called in a list: its name, else its kind, and
// "Original" for the one a composition has without anybody arranging it.
QString arrangementLabel(const Arrangement& a) {
  if (a.name && !a.name->empty()) return qs(*a.name);
  if (a.is_implicit) return QStringLiteral("Original");
  if (!a.kind.empty()) return capitalized(qs(a.kind));
  return QStringLiteral("Arrangement");
}

// The badge on a song's row in the variations list: the arrangement's name, "Original"
// for the one a composition has without anybody arranging it, and nothing for an
// unnamed arrangement.
QString arrangementBadge(const Arrangement& a) {
  if (a.name && !a.name->empty()) return qs(*a.name);
  return a.is_implicit ? QStringLiteral("Original") : QString();
}

QString relationLabel(const Relation& r) {
  const bool out = r.direction != "in";
  if (r.type == "medley") return out ? QStringLiteral("Contains") : QStringLiteral("Part of a medley");
  if (r.type == "quote") return out ? QStringLiteral("Quotes") : QStringLiteral("Quoted by");
  if (r.type == "derivative") return out ? QStringLiteral("Based on") : QStringLiteral("Derived versions");
  if (r.type == "cover") return out ? QStringLiteral("Cover of") : QStringLiteral("Covered by");
  return QStringLiteral("Related");
}

QVariantMap workMap(const Title& t) {
  return {
      {"id", qs(t.id)},
      {"name", qs(t.name)},
      {"kind", qs(t.kind.value_or(""))},
      {"year", t.year.value_or(0)},
      {"songCount", t.song_count.value_or(0)},
  };
}

}  // namespace

void Library::loadWorks() {
  fetch([this] { loadWorks(); },
        [](Api& api) {
          QVariantList list;
          eachPage([&](const Paging& page) { return api.titles({}, page); },
                   [&](const Title& t) { list.append(workMap(t)); });
          return QVariantMap{{"items", list}};
        },
        [this](const QVariantMap& answer) {
          emit worksLoaded(answer.value("items").toList(), answer.value("error").toString());
        });
}

void Library::loadWork(const QString& id) {
  fetch([this, id] { loadWork(id); },
        [id](Api& api) {
          const auto detail = api.title(id.toStdString());
          QVariantMap map = workMap(detail.title);
          QVariantList albums, songs;
          for (const Album& a : detail.albums) albums.append(albumMap(a));
          for (const Song& s : detail.songs) songs.append(trackMap(s, {}));
          map["albums"] = albums;
          map["songs"] = songs;
          return map;
        },
        [this, id](const QVariantMap& work) { emit workLoaded(id, work); });
}

void Library::loadCompositions() {
  fetch([this] { loadCompositions(); },
        [](Api& api) {
          QVariantList list;
          eachPage(
              [&](const Paging& page) { return api.compositions({}, page); },
              [&](const Composition& c) {
                list.append(QVariantMap{{"id", qs(c.id)}, {"name", qs(c.name)}, {"composers", names(c.composers)}});
              });
          return QVariantMap{{"items", list}};
        },
        [this](const QVariantMap& answer) {
          emit compositionsLoaded(answer.value("items").toList(), answer.value("error").toString());
        });
}

void Library::loadComposition(const QString& id) {
  fetch([this, id] { loadComposition(id); },
        [id](Api& api) {
          const auto detail = api.composition(id.toStdString());
          QVariantList songs;
          for (const ArrangementSongs& group : detail.arrangements)
            for (const Song& s : group.songs) songs.append(trackMap(s, arrangementLabel(group.arrangement)));
          return QVariantMap{{"id", id},
                             {"name", qs(detail.composition.name)},
                             {"composers", names(detail.composition.composers)},
                             {"songs", songs}};
        },
        [this, id](const QVariantMap& composition) { emit compositionLoaded(id, composition); });
}

void Library::loadVersions(const QString& songId) {
  fetch([this, songId] { loadVersions(songId); },
        [songId](Api& api) {
          QVariantMap map;
          QVariantList songs, compositions;
          {
            const auto v = api.song_versions(songId.toStdString());
            // Every song to list, with the badge on its row: its arrangement, or how a related
            // song is related. The first time a song comes up wins.
            struct Entry {
              Song song;
              QString badge, section;
            };
            std::vector<Entry> entries;
            std::set<std::string> seen;
            const auto add = [&](const Song& s, const QString& badge) {
              if (seen.insert(s.id).second) entries.push_back({s, badge, QString()});
            };
            if (v.composition) {
              map["compositionId"] = qs(v.composition->id);
              map["compositionName"] = qs(v.composition->name);
              map["composers"] = names(v.composition->composers);
              // The composition lists every arrangement, the song's own included.
              for (const ArrangementSongs& group : api.composition(v.composition->id).arrangements)
                for (const Song& s : group.songs) add(s, arrangementBadge(group.arrangement));
            }
            add(v.song, QString());  // listed even when it has no composition
            for (const RelatedItem& item : v.related) {
              if (item.song) {
                add(*item.song, relationLabel(item.relation));
              } else if (item.composition) {
                compositions.append(QVariantMap{{"id", qs(item.composition->id)},
                                                {"name", qs(item.composition->name)},
                                                {"relation", relationLabel(item.relation)}});
              }
            }

            // Sections are works (作品); a song in none falls under its album.
            std::map<std::string, QString> workNames;
            for (const Entry& e : entries)
              for (const std::string& t : e.song.title_ids)
                if (!workNames.count(t)) {
                  try {
                    workNames[t] = qs(api.title(t).title.name);
                  } catch (const Error& err) {
                    if (err.offline()) throw;
                    workNames[t] = QString();
                  }
                }
            const auto sectionOf = [&](const Song& s) {
              for (const std::string& t : s.title_ids)
                if (const auto it = workNames.find(t); it != workNames.end() && !it->second.isEmpty())
                  return it->second;
              return qs(s.album);
            };
            std::map<QString, int> earliest;  // section -> its earliest year
            for (Entry& e : entries) {
              e.section = sectionOf(e.song);
              const int year = e.song.year.value_or(9999);
              if (const auto [it, fresh] = earliest.emplace(e.section, year); !fresh)
                it->second = std::min(it->second, year);
            }
            // The song's own work first, the rest by release; the song leads its section.
            const QString own = sectionOf(v.song);
            const auto key = [&](const Entry& e) {
              return std::make_tuple(e.section != own, earliest[e.section], e.section, e.song.id != v.song.id,
                                     e.song.year.value_or(9999), qs(e.song.album), e.song.disc_number.value_or(0),
                                     e.song.track.value_or(0));
            };
            std::stable_sort(entries.begin(), entries.end(),
                             [&](const Entry& a, const Entry& b) { return key(a) < key(b); });
            for (const Entry& e : entries) {
              QVariantMap track = trackMap(e.song, e.section);
              track["badge"] = e.badge;
              songs.append(track);
            }
          }
          map["songs"] = songs;
          map["compositions"] = compositions;
          return map;
        },
        [this, songId](const QVariantMap& versions) { emit versionsLoaded(songId, versions); });
}

// ---- song details ----

namespace {

QVariantMap textItem(const QString& text) { return {{"text", text}}; }

QVariantMap navItem(const QString& text, const QVariantMap& nav) { return {{"text", text}, {"nav", nav}}; }

QVariantMap urlItem(const QString& text, const QString& url) { return {{"text", text}, {"url", url}}; }

QVariantMap rowOf(const QString& label, const QVariantList& items, const QString& note = {}, bool estimated = false) {
  return {{"label", label}, {"items", items}, {"note", note}, {"estimated", estimated}};
}

// A row with one plain value; nothing when the value is empty.
void addRow(QVariantList& rows, const QString& label, const QString& value) {
  if (!value.isEmpty()) rows.append(rowOf(label, {textItem(value)}));
}

void addSection(QVariantList& sections, const QString& title, const QVariantList& rows) {
  if (!rows.isEmpty()) sections.append(QVariantMap{{"title", title}, {"rows", rows}});
}

QVariantMap artistNav(const ArtistRef& a) {
  return {{"page", "artist"}, {"artist", QVariantMap{{"id", qs(a.id)}, {"name", qs(a.name)}}}};
}

QVariantList artistItems(const std::vector<ArtistRef>& artists) {
  QVariantList items;
  for (const ArtistRef& a : artists) {
    if (a.name.empty()) continue;
    items.append(a.id.empty() ? textItem(qs(a.name)) : navItem(qs(a.name), artistNav(a)));
  }
  return items;
}

// "2026-11-28 21:47" in local time from the server's ISO 8601 (UTC); the text as it is
// when it does not parse.
QString localTime(const std::string& iso) {
  if (iso.empty()) return {};
  const QDateTime t = QDateTime::fromString(qs(iso), Qt::ISODateWithMs);
  return t.isValid() ? t.toLocalTime().toString(QStringLiteral("yyyy-MM-dd HH:mm")) : qs(iso);
}

QString sizeText(int64_t bytes) {
  if (bytes <= 0) return {};
  const QLocale c = QLocale::c();
  if (bytes < 1024 * 1024) return c.toString(bytes / 1024.0, 'f', 0) + QStringLiteral(" KB");
  return c.toString(bytes / (1024.0 * 1024.0), 'f', 1) + QStringLiteral(" MB");
}

QString roleLabel(const Contributor& c) {
  if (c.role == "performer") return c.sub_role.empty() ? QStringLiteral("Performer") : capitalized(qs(c.sub_role));
  if (!c.sub_role.empty()) return capitalized(qs(c.role)) + " (" + qs(c.sub_role) + ")";
  return capitalized(qs(c.role));
}

QString gainText(const std::optional<double>& gain, const std::optional<double>& peak) {
  if (!gain && !peak) return {};
  QStringList parts;
  if (gain)
    parts << (*gain > 0 ? QStringLiteral("+") : QString()) + QString::number(*gain, 'f', 2) + QStringLiteral(" dB");
  if (peak) parts << QStringLiteral("peak ") + QString::number(*peak, 'f', 3);
  return parts.join(QStringLiteral(" · "));
}

// Where a link came from, in a few words: "Tag", "Manual", or for an estimate what it
// rests on, how sure it is and the rule that made it.
QString linkNote(const LinkInfo& l) {
  if (l.provenance == "tag") return QStringLiteral("Tag");
  if (l.provenance == "manual") return QStringLiteral("Manual");
  const std::string origin = l.origin.value_or(l.provenance == "llm" ? "llm" : "");
  QStringList parts;
  parts << (origin == "external" ? QStringLiteral("Estimated from an outside database")
            : origin == "audio"  ? QStringLiteral("Estimated from the audio")
            : origin == "name"   ? QStringLiteral("Estimated from names")
            : origin == "llm"    ? QStringLiteral("Estimated by a language model")
                                 : QStringLiteral("Estimated"));
  if (l.confidence) parts << QString::number(qRound(*l.confidence * 100)) + QStringLiteral("%");
  if (l.rule && !l.rule->empty()) parts << qs(*l.rule);
  return parts.join(QStringLiteral(" · "));
}

QString provenanceNote(const std::string& provenance) {
  if (provenance == "tag") return QStringLiteral("Tag");
  if (provenance == "manual") return QStringLiteral("Manual");
  return estimated(provenance) ? QStringLiteral("Estimated") : QString();
}

// What every server tells about a song. `albumNav` is the entry the album name opens;
// `virtualAlbums` are rows that go right under the album (eos only).
QVariantList songSections(const Song& s, const QVariantMap& albumNav, const QVariantList& virtualAlbums = {}) {
  QVariantList sections, rows;

  addRow(rows, QStringLiteral("Title"), qs(s.title));
  QVariantList artists = artistItems(s.artists);
  if (artists.isEmpty()) {
    const QString name = shownArtist(s);
    if (!name.isEmpty())
      artists.append(s.artist_id.empty() ? textItem(name)
                                         : navItem(name, artistNav({s.artist_id, name.toStdString()})));
  }
  if (!artists.isEmpty()) rows.append(rowOf(QStringLiteral("Artist"), artists));
  if (!s.album.empty())
    rows.append(
        rowOf(QStringLiteral("Album"), {albumNav.isEmpty() ? textItem(qs(s.album)) : navItem(qs(s.album), albumNav)}));
  rows.append(virtualAlbums);
  QVariantList albumArtists = artistItems(s.album_artists);
  if (albumArtists.isEmpty() && !s.display_album_artist.empty())
    albumArtists.append(textItem(qs(s.display_album_artist)));
  if (!albumArtists.isEmpty()) rows.append(rowOf(QStringLiteral("Album artist"), albumArtists));
  QStringList position;
  if (s.disc_number) position << QStringLiteral("Disc %1").arg(*s.disc_number);
  if (s.track) position << QStringLiteral("Track %1").arg(*s.track);
  addRow(rows, QStringLiteral("Position"), position.join(QStringLiteral(" · ")));
  if (s.year) addRow(rows, QStringLiteral("Year"), QString::number(*s.year));
  QStringList genres;
  for (const std::string& g : s.genres) genres << qs(g);
  if (genres.isEmpty() && !s.genre.empty()) genres << qs(s.genre);
  QVariantList genreItems;
  for (const QString& g : std::as_const(genres))
    genreItems.append(navItem(g, QVariantMap{{"page", "genre"}, {"genre", QVariantMap{{"id", g}, {"name", g}}}}));
  if (!genreItems.isEmpty()) rows.append(rowOf(QStringLiteral("Genre"), genreItems));
  if (s.duration > 0) {
    const int m = s.duration / 60, sec = s.duration % 60;
    addRow(rows, QStringLiteral("Length"), QStringLiteral("%1:%2").arg(m).arg(sec, 2, 10, QLatin1Char('0')));
  }
  addSection(sections, QStringLiteral("Track"), rows);

  // People by what they did, in the order the server gives them.
  rows.clear();
  QStringList labels;
  QHash<QString, QVariantList> people;
  for (const Contributor& c : s.contributors) {
    if (c.artist.name.empty()) continue;
    const QString label = roleLabel(c);
    if (!people.contains(label)) labels << label;
    people[label].append(c.artist.id.empty() ? textItem(qs(c.artist.name))
                                             : navItem(qs(c.artist.name), artistNav(c.artist)));
  }
  for (const QString& label : labels) rows.append(rowOf(label, people[label]));
  if (!people.contains(QStringLiteral("Composer"))) addRow(rows, QStringLiteral("Composer"), qs(s.display_composer));
  addSection(sections, QStringLiteral("Credits"), rows);

  rows.clear();
  addRow(rows, QStringLiteral("Plays"), QString::number(s.play_count));
  addRow(rows, QStringLiteral("Last played"), localTime(s.played.value_or("")));
  addRow(rows, QStringLiteral("Starred"), localTime(s.starred.value_or("")));
  addSection(sections, QStringLiteral("Listening"), rows);
  return sections;
}

// The audio and the file, as far as a song from /rest says.
QVariantList fileRows(const Song& s) {
  QVariantList rows;
  QStringList format;
  if (!s.suffix.empty()) format << qs(s.suffix).toUpper();
  if (s.bit_depth && *s.bit_depth > 0) format << QStringLiteral("%1 bit").arg(*s.bit_depth);
  if (s.sampling_rate && *s.sampling_rate > 0)
    format << QString::number(*s.sampling_rate / 1000.0, 'g', 4) + QStringLiteral(" kHz");
  if (s.channel_count && *s.channel_count > 0)
    format << (*s.channel_count == 1   ? QStringLiteral("Mono")
               : *s.channel_count == 2 ? QStringLiteral("Stereo")
                                       : QStringLiteral("%1 channels").arg(*s.channel_count));
  if (s.bit_rate && *s.bit_rate > 0) format << QStringLiteral("%1 kbps").arg(*s.bit_rate);
  addRow(rows, QStringLiteral("Format"), format.join(QStringLiteral(" · ")));
  addRow(rows, QStringLiteral("Size"), sizeText(s.size));
  if (s.replay_gain) {
    addRow(rows, QStringLiteral("Track gain"), gainText(s.replay_gain->track_gain, s.replay_gain->track_peak));
    addRow(rows, QStringLiteral("Album gain"), gainText(s.replay_gain->album_gain, s.replay_gain->album_peak));
  }
  return rows;
}

}  // namespace

void Library::loadSong(const QString& id) {
  const bool eos = Session::instance()->eosFeatures();
  const bool detailed = Session::instance()->hasFeature(QStringLiteral("songDetail"));
  fetch([this, id] { loadSong(id); },
        [id, eos, detailed](Api& api) {
          QVariantMap map{{"id", id}};
          {
            SongDetail d;
            if (detailed)
              d = api.song_detail(id.toStdString());
            else
              d.song = eos ? api.ext_song(id.toStdString()) : api.song(id.toStdString());
            const Song& s = d.song;

            map["title"] = qs(s.title);
            map["artist"] = shownArtist(s);
            map["album"] = qs(s.album);
            map["albumId"] = qs(s.album_id);
            map["coverArt"] = qs(s.cover_art);
            map["duration"] = s.duration;
            map["track"] = trackMap(s, QString());

            QVariantMap albumNav;
            if (detailed)
              albumNav = {{"page", "album"}, {"album", albumMap(d.album)}};
            else if (!s.album_id.empty())
              albumNav = {{"page", "album"},
                          {"album", QVariantMap{{"id", qs(s.album_id)},
                                                {"title", qs(s.album)},
                                                {"artist", QString()},
                                                {"year", 0},
                                                {"kind", "physical"},
                                                {"coverArt", qs(s.cover_art)}}}};
            // Each virtual album the song is on, with its place there and where that came from.
            QVariantList virtualAlbums;
            for (const SongDetail::VirtualAlbumLink& v : d.virtual_albums) {
              QStringList about;
              if (v.disc_number) about << QStringLiteral("Disc %1").arg(*v.disc_number);
              if (v.track_number) about << QStringLiteral("Track %1").arg(*v.track_number);
              about << linkNote(v.link);
              virtualAlbums.append(
                  rowOf(QStringLiteral("Virtual album"),
                        {navItem(qs(v.album.name), QVariantMap{{"page", "album"}, {"album", albumMap(v.album)}})},
                        about.join(QStringLiteral(" · ")), estimated(v.link.provenance)));
            }
            QVariantList sections = songSections(s, albumNav, virtualAlbums);

            // The albums that may stand for the song: its own, then its virtual albums.
            QVariantList choices;
            if (detailed && !d.album.id.empty()) {
              choices.append(albumMap(d.album));
              for (const SongDetail::VirtualAlbumLink& v : d.virtual_albums) choices.append(albumMap(v.album));
            }
            map["albumChoices"] = choices;
            map["mainAlbumId"] = qs(s.main_album_id.value_or(""));

            // What the music is: composition, arrangement, works. Only an eos server knows.
            QVariantList music;
            if (d.composition) {
              const QVariantMap nav{
                  {"page", "composition"},
                  {"composition", QVariantMap{{"id", qs(d.composition->id)}, {"name", qs(d.composition->name)}}}};
              const bool guess = d.arrangement_link && estimated(d.arrangement_link->provenance);
              music.append(rowOf(QStringLiteral("Composition"), {navItem(qs(d.composition->name), nav)},
                                 d.arrangement_link ? linkNote(*d.arrangement_link) : QString(), guess));
              if (d.arrangement_link && d.arrangement_link->origin_ref &&
                  d.arrangement_link->origin_ref->starts_with("http"))
                music.append(rowOf(QStringLiteral("Source"), {urlItem(qs(*d.arrangement_link->origin_ref),
                                                                      qs(*d.arrangement_link->origin_ref))}));
              const QVariantList composers = artistItems(d.composition->composers);
              if (!composers.isEmpty())
                music.append(rowOf(QStringLiteral("Composed by"), composers, provenanceNote(d.composition->provenance),
                                   estimated(d.composition->provenance)));
              if (d.composition->music_brainz_work_id && !d.composition->music_brainz_work_id->empty())
                music.append(
                    rowOf(QStringLiteral("MusicBrainz work"),
                          {urlItem(qs(*d.composition->music_brainz_work_id),
                                   "https://musicbrainz.org/work/" + qs(*d.composition->music_brainz_work_id))}));
            }
            if (d.arrangement) {
              music.append(rowOf(QStringLiteral("Arrangement"), {textItem(arrangementLabel(*d.arrangement))},
                                 provenanceNote(d.arrangement->provenance), estimated(d.arrangement->provenance)));
              const QVariantList arrangers = artistItems(d.arrangement->arrangers);
              if (!arrangers.isEmpty()) music.append(rowOf(QStringLiteral("Arranged by"), arrangers));
            }
            for (const SongDetail::TitleLink& t : d.titles) {
              QStringList about;
              if (t.title.kind && !t.title.kind->empty()) about << capitalized(qs(*t.title.kind));
              if (t.title.year && *t.title.year > 0) about << QString::number(*t.title.year);
              about << linkNote(t.link);
              const QVariantMap nav{{"page", "work"},
                                    {"work", QVariantMap{{"id", qs(t.title.id)}, {"name", qs(t.title.name)}}}};
              music.append(rowOf(QStringLiteral("Work"), {navItem(qs(t.title.name), nav)},
                                 about.join(QStringLiteral(" · ")), estimated(t.link.provenance)));
            }
            if (s.performance_kind) addRow(music, QStringLiteral("Performance"), capitalized(qs(*s.performance_kind)));
            if (s.recorded_date) addRow(music, QStringLiteral("Recorded"), qs(*s.recorded_date));
            if (!music.isEmpty())
              sections.insert(qMin<qsizetype>(2, sections.size()), QVariantMap{{"title", "Music"}, {"rows", music}});

            QVariantList file = fileRows(s);
            const QString path = detailed ? qs(d.file.path) : qs(s.path);
            addRow(file, QStringLiteral("Path"), path);
            if (detailed) {
              addRow(file, QStringLiteral("Library"), qs(d.file.library));
              addRow(file, QStringLiteral("Added"), localTime(d.file.added));
              addRow(file, QStringLiteral("File changed"), localTime(d.file.modified));
              addRow(file, QStringLiteral("Cover in file"),
                     d.file.has_embedded_art ? QStringLiteral("Yes") : QStringLiteral("No"));
              addRow(file, QStringLiteral("Audio MD5"), qs(d.file.audio_md5.value_or("")));
              if (d.file.music_brainz_recording_id && !d.file.music_brainz_recording_id->empty())
                file.append(
                    rowOf(QStringLiteral("MusicBrainz recording"),
                          {urlItem(qs(*d.file.music_brainz_recording_id),
                                   "https://musicbrainz.org/recording/" + qs(*d.file.music_brainz_recording_id))}));
            } else {
              addRow(file, QStringLiteral("Added"), localTime(s.created));
              if (!s.music_brainz_id.empty())
                file.append(rowOf(
                    QStringLiteral("MusicBrainz recording"),
                    {urlItem(qs(s.music_brainz_id), "https://musicbrainz.org/recording/" + qs(s.music_brainz_id))}));
            }
            addRow(file, QStringLiteral("ID"), qs(s.id));
            addSection(sections, QStringLiteral("File"), file);

            QVariantList tags;
            for (const SongTag& t : d.tags) {
              QStringList values;
              for (const std::string& v : t.values) values << qs(v);
              addRow(tags, qs(t.key), values.join(QStringLiteral("; ")));
            }
            addSection(sections, QStringLiteral("Tags"), tags);

            map["sections"] = sections;
          }
          return map;
        },
        [this, id](const QVariantMap& song) {
          if (song.contains("track")) absorbStars({song["track"]});
          emit songLoaded(id, song);
        });
}

void Library::loadFolders() {
  fetch([this] { loadFolders(); },
        [](Api& api) {
          QVariantList list;
          for (const Folder& f : api.folders()) {
            list.append(QVariantMap{
                {"id", qs(f.id)},
                {"name", qs(f.name)},
                {"parentId", qs(f.parent_id.value_or(""))},
                {"sortOrder", f.sort_order.value_or(0)},
                {"albumCount", f.album_count},
                {"childCount", f.child_count},
            });
          }
          return QVariantMap{{"items", list}};
        },
        [this](const QVariantMap& answer) {
          emit foldersLoaded(answer.value("items").toList(), answer.value("error").toString());
        });
}

void Library::loadFolder(const QString& id) {
  fetch([this, id] { loadFolder(id); },
        [id](Api& api) {
          const auto detail = api.folder(id.toStdString());
          QVariantList albums;
          for (const Album& a : detail.albums) albums.append(albumMap(a));
          return QVariantMap{{"id", id}, {"name", qs(detail.folder.name)}, {"albums", albums}};
        },
        [this, id](const QVariantMap& folder) { emit folderLoaded(id, folder); });
}

// ---- eos: the graph of related songs ----------------------------------------------

namespace {

QString edgeLabel(const GraphEdge& e) {
  if (e.type == "performance") {
    if (e.arrangement_name && !e.arrangement_name->empty()) return qs(*e.arrangement_name);
    return e.is_original ? QStringLiteral("Original") : capitalized(qs(e.arrangement_kind.value_or("arrangement")));
  }
  if (e.type == "credit") return capitalized(qs(e.role.value_or("")));
  if (e.type == "similar") return e.score ? QString::number(*e.score, 'f', 2) : QString();
  if (e.directed) return capitalized(qs(e.type));  // medley, quote, derivative, cover, related
  return {};
}

}  // namespace

void Library::loadGraph(const QString& seed, const QString& mode) {
  fetch([this, seed, mode] { loadGraph(seed, mode); },
        [seed, mode](Api& api) {
          GraphQuery q{.seed = seed.toStdString()};
          if (mode == "similar") {
            q.depth = 1;
            q.include = {"similar"};
            q.similar_k = 10;
          } else {
            q.depth = 2;
            q.include = {"composition", "relation", "title"};
            q.limit = 120;
            // "sure": tags, people, and what an outside database (MusicBrainz) states; name and
            // audio matches are left out.
            if (mode == "sure") q.origins = std::vector<std::string>{"external", "tag", "manual"};
          }
          QVariantMap map;
          QVariantList nodes, edges, songs;
          {
            const Graph g = api.graph(q);
            for (const GraphNode& n : g.nodes) {
              QVariantMap node{{"id", qs(n.id)},
                               {"type", qs(n.type)},
                               {"label", qs(n.label)},
                               {"distance", n.distance},
                               {"degree", n.degree},
                               {"expanded", n.expanded},
                               {"itemId", qs(n.id.substr(n.id.find(':') + 1))}};
              if (n.song) {
                const QVariantMap track = trackMap(*n.song, QString());
                node["track"] = track;
                node["subtitle"] = track["album"].toString();
                songs.append(track);
              } else if (n.composition) {
                node["subtitle"] = names(n.composition->composers);
              } else if (n.title) {
                QStringList parts;
                if (n.title->kind) parts << capitalized(qs(*n.title->kind));
                if (n.title->year) parts << QString::number(*n.title->year);
                node["subtitle"] = parts.join(QStringLiteral(" · "));
              } else if (n.album) {
                node["subtitle"] = shownArtist(*n.album);
              }
              nodes.append(node);
            }
            for (const GraphEdge& e : g.edges) {
              edges.append(QVariantMap{{"from", qs(e.from)},
                                       {"to", qs(e.to)},
                                       {"type", qs(e.type)},
                                       {"label", edgeLabel(e)},
                                       {"score", e.score.value_or(0.0)},
                                       {"directed", e.directed},
                                       {"estimated", estimated(e.provenance)}});
            }
            map["truncated"] = g.truncated;
          }
          map["nodes"] = nodes;
          map["edges"] = edges;
          map["songs"] = songs;  // for their stars
          return map;
        },
        [this, seed, mode](const QVariantMap& graph) { emit graphLoaded(seed, mode, graph); });
}
