// Library: what the browsing screens show. Loads from the server on worker threads
// and hands QML plain lists and maps.
#pragma once

#include <QHash>
#include <QMutex>
#include <QSet>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

#include <eos/client/types.h>

#include <exception>
#include <functional>
#include <memory>

namespace eos::client {
class Api;
}

class QQmlEngine;
class QJSEngine;

class Library : public QObject {
  Q_OBJECT
  QML_ELEMENT
  QML_SINGLETON
  // Each album: id, title, artist, year, kind ("physical" | "virtual"), coverArt, songCount.
  Q_PROPERTY(QVariantList albums READ albums NOTIFY albumsChanged)
  Q_PROPERTY(bool loading READ loading NOTIFY statusChanged)
  Q_PROPERTY(QString error READ error NOTIFY statusChanged)
  // Bumped whenever a star changes; bindings that call isStarred() read it to re-run.
  // Read it in the result (`Library.starRevision >= 0 && Library.isStarred(id)`): a
  // compiled binding drops a bare read standing as a statement of its own.
  Q_PROPERTY(int starRevision READ starRevision NOTIFY starsChanged)
  // Goes up whenever a rating is set here (setRating).
  Q_PROPERTY(int ratingRevision READ ratingRevision NOTIFY ratingsChanged)
  // Goes up whenever a song's main album is set or cleared here.
  Q_PROPERTY(int mainAlbumRevision READ mainAlbumRevision NOTIFY mainAlbumsChanged)
  // The artists, in reading order: id, name, albumCount, songCount, index ("A", "カ",
  // "#"..., or "" on eos) and coverArt (their picture, or ""). An eos server lists
  // everybody credited on anything; other servers the album artists only.
  Q_PROPERTY(QVariantList artists READ artists NOTIFY artistsChanged)
  // eos: whether links the server only estimated (by a rule or a language model, not yet
  // confirmed) are shown. Kept between runs; a change reads the library again.
  Q_PROPERTY(bool includeEstimated READ includeEstimated WRITE setIncludeEstimated NOTIFY includeEstimatedChanged)
  // The user's playlists: id, name, songCount, duration, owner.
  Q_PROPERTY(QVariantList playlists READ playlists NOTIFY playlistsChanged)

 public:
  // A song as the pages show a track (title, artist, album, cover, gain, ...).
  // `partial`: /rest told it. On eos that leaves out what only /ext knows (its virtual
  // albums, the main album chosen for it); Playback asks for the rest once it is queued.
  static QVariantMap trackOf(const eos::client::Song& song, bool partial = false);

  // The setting as kept, for the Api's Options (any thread).
  static bool includeEstimatedSetting();
  bool includeEstimated() const;
  void setIncludeEstimated(bool include);

  static Library* instance();
  static Library* create(QQmlEngine*, QJSEngine*);

  QVariantList albums() const { return albums_; }
  bool loading() const { return loading_; }
  QString error() const { return error_; }

  Q_INVOKABLE void refresh();
  // Albums, artists and playlists. Also runs by itself every 15 minutes.
  Q_INVOKABLE void refreshAll();
  // Answers with albumLoaded: the album's fields plus `tracks`, each with id, title,
  // artist, duration, coverArt, work (the title it belongs to, or "") and estimated.
  Q_INVOKABLE void loadAlbum(const QString& id);

  int starRevision() const { return starRevision_; }
  Q_INVOKABLE bool isStarred(const QString& id) const { return starred_.contains(id); }
  // An album in the list, physical or virtual (id, title, coverArt, kind...); empty
  // when it is not there.
  Q_INVOKABLE QVariantMap albumById(const QString& id) const;

  // A song's main album: the album, physical or virtual, chosen to stand for it (eos,
  // shared by every client; only an administrator may change it). `known` is what the
  // song's data said; a choice made here since then wins. "" when none is chosen.
  int mainAlbumRevision() const { return mainAlbumRevision_; }
  Q_INVOKABLE QString mainAlbumOf(const QString& songId, const QString& known) const;
  // Sets it, or clears it with "". Shown at once; put back if the server refuses.
  Q_INVOKABLE void setMainAlbum(const QString& songId, const QString& albumId);
  // A song's rating, 0 to 5 (0: none). `known` is what the song's data said (its
  // `rating`); a rating set here since then wins.
  int ratingRevision() const { return ratingRevision_; }
  Q_INVOKABLE int ratingOf(const QString& id, int known) const;
  // 1 to 5, or 0 to take it away. Shown at once; put back if the server refuses.
  Q_INVOKABLE void setRating(const QStringList& ids, int rating);
  // Songs or albums. Shown at once; put back if the server refuses. starsSaved says
  // when the server has it.
  Q_INVOKABLE void setStarred(const QStringList& ids, bool starred);

  // Answers with searchLoaded: albums and songs (shaped like the lists above; a
  // song also carries album and albumId).
  Q_INVOKABLE void search(const QString& query);

  QVariantList artists() const { return artists_; }
  QVariantList playlists() const { return playlists_; }

  // Answers with starredLoaded: albums and songs.
  Q_INVOKABLE void loadStarred();
  // `size` songs from anywhere in the library, picked by the server. Answers with
  // randomSongsLoaded: songs (or error), and `purpose` as given, to tell the askers apart.
  Q_INVOKABLE void loadRandomSongs(int size, const QString& purpose);
  // Answers with artistLoaded: id, name, albums, coverArt and, on an eos server, songs:
  // every song that credits the artist, once, its `work` naming what they did on it
  // ("Artist · Composer", "Arranger"...; the list's section).
  Q_INVOKABLE void loadArtist(const QString& id);
  Q_INVOKABLE void refreshArtists();

  Q_INVOKABLE void refreshPlaylists();
  // Answers with playlistLoaded: the playlist's fields plus tracks.
  Q_INVOKABLE void loadPlaylist(const QString& id);
  // Answers with playlistCreated once the server has it.
  Q_INVOKABLE void createPlaylist(const QString& name, const QStringList& songIds);
  Q_INVOKABLE void addToPlaylist(const QString& id, const QStringList& songIds);
  // `indexes` are positions in the playlist as last loaded.
  Q_INVOKABLE void removeFromPlaylist(const QString& id, const QVariantList& indexes);
  Q_INVOKABLE void renamePlaylist(const QString& id, const QString& name);
  Q_INVOKABLE void deletePlaylist(const QString& id);

  // Answers with genresLoaded: name, songCount, albumCount, in reading order.
  Q_INVOKABLE void loadGenres();
  // Answers with genreLoaded: name and albums (the server's, by name).
  Q_INVOKABLE void loadGenre(const QString& name);

  // ---- eos only (Session.eosFeatures) ----
  // Works are what the server calls titles: the game, film or show music belongs
  // to. Answers with worksLoaded: id, name, kind, year, songCount.
  Q_INVOKABLE void loadWorks();
  // Answers with workLoaded: id, name, kind, year, albums, songs.
  Q_INVOKABLE void loadWork(const QString& id);
  // Answers with compositionsLoaded: id, name, composers.
  Q_INVOKABLE void loadCompositions();
  // Answers with compositionLoaded: id, name, composers and songs, each song's
  // `work` naming its arrangement (the list's section).
  Q_INVOKABLE void loadComposition(const QString& id);
  // Every recording of what `songId` is, that song first. Answers with versionsLoaded:
  // compositionId, compositionName, composers, songs and compositions (related ones:
  // id, name, relation). Each song's `work` is its work (its album when it has none),
  // the song's own first and the rest by release; `badge` names its arrangement
  // ("Original", "Piano Ver.") or, for a related song, the relation.
  Q_INVOKABLE void loadVersions(const QString& songId);
  // Everything known about one song, on any server; an eos server adds the composition,
  // works, file and tags. Answers with songLoaded: id, title, artist, album, albumId,
  // coverArt, duration, track (as in the lists, for playing it), and sections, each
  // { title, rows }. A row is { label, items, note, estimated }; an item is { text } and
  // may carry `nav` (a Nav entry to open) or `url`. On failure: error.
  Q_INVOKABLE void loadSong(const QString& id);
  // Answers with foldersLoaded: every folder, flat: id, name, parentId,
  // albumCount, childCount.
  Q_INVOKABLE void loadFolders();
  // Answers with folderLoaded: id, name, albums.
  Q_INVOKABLE void loadFolder(const QString& id);
  // The graph around `seed` ("song:<id>", "composition:<id>", ...; a node's id can be
  // passed back). mode "related": compositions, relations and works, two steps;
  // "similar": the songs that sound most alike (Session.hasFeature("similarity")).
  // Answers with graphLoaded: nodes (id, type, label, subtitle, distance, degree,
  // expanded, track for songs, itemId), edges (from, to, type, label, score, estimated),
  // truncated, and error when the server refused.
  Q_INVOKABLE void loadGraph(const QString& seed, const QString& mode);

 signals:
  void albumsChanged();   // the list itself changed
  void statusChanged();   // loading or error changed
  // Something the user did (a star, a change to a playlist) or a refresh in the
  // background was refused; `message` is for the user. A load that fails says so in its
  // own answer instead: the map's `error`, or the `error` beside a list.
  void problem(const QString& message);
  // Something the user did went through where nothing on screen shows it (tracks added
  // to a playlist); `message` is for the user.
  void notice(const QString& message);
  void albumLoaded(const QString& id, const QVariantMap& album);
  void albumFailed(const QString& id, const QString& message);
  void starsChanged();
  // A setStarred() the server has taken: a list of what is starred, asked for from now
  // on, has it.
  void starsSaved(const QStringList& ids, bool starred);
  void mainAlbumsChanged();
  void ratingsChanged();
  void includeEstimatedChanged();
  void searchLoaded(const QString& query, const QVariantMap& result);
  void artistsChanged();
  void playlistsChanged();
  void starredLoaded(const QVariantMap& result);
  void randomSongsLoaded(const QString& purpose, const QVariantMap& result);
  void artistLoaded(const QString& id, const QVariantMap& artist);
  void playlistLoaded(const QString& id, const QVariantMap& playlist);
  // A playlist's contents or name changed on the server.
  void playlistChanged(const QString& id);
  void playlistCreated(const QString& id, const QString& name);
  void playlistDeleted(const QString& id);
  void genresLoaded(const QVariantList& genres, const QString& error);
  void genreLoaded(const QString& name, const QVariantMap& genre);
  void worksLoaded(const QVariantList& works, const QString& error);
  void workLoaded(const QString& id, const QVariantMap& work);
  void compositionsLoaded(const QVariantList& compositions, const QString& error);
  void compositionLoaded(const QString& id, const QVariantMap& composition);
  void versionsLoaded(const QString& songId, const QVariantMap& versions);
  void songLoaded(const QString& id, const QVariantMap& song);
  void foldersLoaded(const QVariantList& folders, const QString& error);
  void folderLoaded(const QString& id, const QVariantMap& folder);
  void graphLoaded(const QString& seed, const QString& mode, const QVariantMap& graph);

 private:
  explicit Library(QObject* parent = nullptr);

  void loadCachedAlbums();
  void reset();
  void deliver(const std::shared_ptr<eos::client::Api>& api, std::function<void()> done);
  void report(const std::exception& e);
  // What every load goes through. `work` runs on a worker thread with the session's Api
  // and its answer goes to `done` on the main thread; when it throws, `done` gets
  // { error: <text for the user> } instead. The stars of the answer's albums, songs and
  // tracks are taken in first. While the session is not ready yet (the app is still
  // reconnecting at start-up) `again`, the call itself, is kept and run once it is.
  void fetch(std::function<void()> again, std::function<QVariantMap(eos::client::Api&)> work,
             std::function<void(const QVariantMap&)> done);
  // A song of a list that /rest gives (a playlist, the starred songs), for `work`. On eos
  // with what only /ext tells (its virtual albums, the main album chosen for it): there
  // is no batch call, so each song is asked for once and that is kept (ext_).
  QVariantMap listedTrack(eos::client::Api& api, const eos::client::Song& song, bool eos);
  void forgetExt();
  // Takes the `starred` flags of freshly loaded albums or songs into starred_.
  void absorbStars(const QVariantList& items);

  QVariantList albums_;
  QVariantList artists_;
  QVariantList playlists_;
  QHash<QString, QVariantMap> details_;  // albums already fetched this run
  QMutex extMutex_;                      // ext_ is filled on worker threads
  QHash<QString, QVariantMap> ext_;      // song id -> its /ext fields, until the next refresh
  QSet<QString> starred_;
  int starRevision_ = 0;
  // Ids whose star is still on its way to the server: answers made meanwhile may not
  // have it, so absorbStars leaves them alone.
  struct PendingStar {
    int count = 0;           // changes not answered yet
    bool confirmed = false;  // what the server holds, as far as is known
  };
  QHash<QString, PendingStar> pendingStars_;
  int starSession_ = 0;  // reset() bumps it: answers to stars from before are dropped
  QHash<QString, QString> mainAlbums_;  // song id -> main album chosen this run ("" cleared)
  int mainAlbumRevision_ = 0;
  QHash<QString, int> ratings_;  // song id -> rating set this run
  int ratingRevision_ = 0;
  QList<std::function<void()>> deferred_;  // loads asked for before the session was ready
  bool loading_ = false;
  bool fresh_ = false;  // the list came from the server this run, not from the cache
  QString error_;
  QString server_;      // the server what is held here came from
  int generation_ = 0;  // drops answers that arrive after a logout or a newer refresh
};
