// Playback: the queue and the transport, for QML. It wraps libeos' Player: on an eos
// server the queue and playback are shared with the user's other devices (one of
// them makes the sound, the others are remote controls); on a plain OpenSubsonic
// server, or in a screenshot run, the queue is this device's own.
//
// The shared queue holds track ids only. What the pages show for each track comes
// from what they pass in (remember()) or, for tracks another device added, from the
// server (fetched once, then kept).
#pragma once

#include <QHash>
#include <QMutex>
#include <QObject>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

#include <atomic>
#include <memory>

#include <eos/client/player.h>

class MediaKeys;
class QJSEngine;
class QQmlEngine;
class QTimer;

class Playback : public QObject {
  Q_OBJECT
  QML_ELEMENT
  QML_SINGLETON
  Q_PROPERTY(bool ready READ ready NOTIFY changed)
  // "local" (nothing shared), "connecting", "connected", "unauthorized", "unsupported", "stopped".
  Q_PROPERTY(QString connection READ connection NOTIFY changed)
  // This device makes the sound.
  Q_PROPERTY(bool active READ active NOTIFY changed)
  // Another device of the user is connected.
  Q_PROPERTY(bool shared READ shared NOTIFY changed)
  // Each {id, name, client, connected, active, self, volume (0..100), muted}.
  Q_PROPERTY(QVariantList devices READ devices NOTIFY changed)
  // The device that makes the sound, when it is another one ("" otherwise).
  Q_PROPERTY(QString activeDeviceName READ activeDeviceName NOTIFY changed)
  Q_PROPERTY(bool playing READ playing NOTIFY changed)
  Q_PROPERTY(int volume READ volume NOTIFY changed)  // 0..100
  Q_PROPERTY(bool muted READ muted NOTIFY changed)
  Q_PROPERTY(QString repeat READ repeat NOTIFY changed)
  // The server keeps repeat for all the user's devices (eos 1.3 and later), so a
  // remote control can set it.
  Q_PROPERTY(bool repeatShared READ repeatShared NOTIFY changed)
  Q_PROPERTY(bool stalled READ stalled NOTIFY changed)
  Q_PROPERTY(QString currentEntryId READ currentEntryId NOTIFY changed)
  Q_PROPERTY(int currentIndex READ currentIndex NOTIFY changed)
  // Each {entryId, trackId}, in order.
  Q_PROPERTY(QVariantList queue READ queue NOTIFY queueChanged)
  Q_PROPERTY(double position READ position NOTIFY positionChanged)  // seconds
  // Bumped when more is known about the queue's tracks (track()).
  Q_PROPERTY(int tracksRevision READ tracksRevision NOTIFY tracksChanged)

 public:
  static Playback* instance();
  static Playback* create(QQmlEngine*, QJSEngine*);
  ~Playback() override;

  bool ready() const { return player_ != nullptr; }
  QString connection() const;
  bool active() const { return state_.active; }
  bool shared() const { return state_.shared_with_others; }
  QVariantList devices() const;
  QString activeDeviceName() const;
  bool playing() const { return state_.playing; }
  int volume() const { return state_.volume; }
  bool muted() const { return state_.muted; }
  QString repeat() const { return QString::fromStdString(state_.repeat); }
  bool repeatShared() const { return !state_.local && state_.shared.repeat.has_value(); }
  bool stalled() const { return state_.stalled; }
  QString currentEntryId() const { return QString::fromStdString(state_.current_entry_id.value_or("")); }
  int currentIndex() const;
  QVariantList queue() const;
  double position() const { return position_; }
  int tracksRevision() const { return tracksRevision_; }

  // What the pages know about tracks (Library's track maps), kept by id.
  Q_INVOKABLE void remember(const QVariantList& tracks);
  // A track's map, or an empty one while it is not known yet.
  Q_INVOKABLE QVariantMap track(const QString& id) const;

  // ---- the queue ----
  Q_INVOKABLE void playTracks(const QStringList& ids, int index);
  Q_INVOKABLE void append(const QStringList& ids);
  Q_INVOKABLE void playNext(const QStringList& ids);
  Q_INVOKABLE void remove(const QString& entryId);
  Q_INVOKABLE void move(const QString& entryId, int toIndex);
  Q_INVOKABLE void clear();

  // ---- the transport ----
  Q_INVOKABLE void play();
  Q_INVOKABLE void pause();
  Q_INVOKABLE void toggle();
  Q_INVOKABLE void next();
  Q_INVOKABLE void previous();
  Q_INVOKABLE void seek(double seconds);
  Q_INVOKABLE void jump(const QString& entryId);
  Q_INVOKABLE void setVolume(int volume);
  Q_INVOKABLE void setMuted(bool muted);
  Q_INVOKABLE void setRepeat(const QString& mode);
  // Makes this device the one that plays.
  Q_INVOKABLE void playHere();
  // Moves playback to one of devices (connected; this one too), where it goes on from
  // the same place.
  Q_INVOKABLE void transferTo(const QString& id);
  // Takes a device that isn't connected (and isn't the one playing) off devices.
  Q_INVOKABLE void forget(const QString& id);

 signals:
  void changed();
  void queueChanged();
  void positionChanged();
  void tracksChanged();

 private:
  explicit Playback(QObject* parent = nullptr);
  void sessionChanged();
  void start(std::shared_ptr<eos::client::Api> api);
  // `saved`: the queue a plain server keeps (getPlayQueue), when it could be read.
  void startPlayer(const std::optional<eos::client::PlayQueue>& saved);
  void stop();
  // A plain server: the local queue goes to it too (savePlayQueue), so another client
  // finds it. At once when the tracks or the current one change, else now and then.
  void saveToServer(const eos::client::SyncState& s);
  void sendQueue();
  void apply(const eos::client::PlayerState& state, unsigned what);
  void fetchMissing();
  void updateMediaKeys();
  void setUpMediaKeys();
  eos::client::TrackInfo infoOf(const std::string& id);

  std::shared_ptr<eos::client::Api> api_;
  std::unique_ptr<eos::client::Player> player_;
  eos::client::PlayerState state_;
  double position_ = 0;
  QTimer* positionTimer_ = nullptr;
  int startGeneration_ = 0;  // a start() still reading the server's queue is dropped by a newer one
  QTimer* queueSaveTimer_ = nullptr;
  std::optional<eos::client::SyncState> queueToSend_;
  QStringList queueSent_;     // the track ids last sent, then the current index
  qint64 queueSentAt_ = 0;    // when (ms since the epoch)
  MediaKeys* keys_ = nullptr;  // with an output that leaves the media keys to us (mpv)

  mutable QMutex tracksMutex_;  // tracks_ is read on the player's thread too
  QHash<QString, QVariantMap> tracks_;
  QSet<QString> fetching_;
  int tracksRevision_ = 0;
  // The sound settings (Audio's), for the player's thread: the gain a track is given
  // and the stream it is played from.
  struct Sound {
    QString gain = QStringLiteral("track");  // track, album, off
    double preamp = 0, fallback = 0;
    QString format;  // "" for the original file, else opus or mp3
    int bitRate = 0;
  };
  Sound sound() const;
  mutable QMutex soundMutex_;
  Sound sound_;
};
