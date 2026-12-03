// AudioBackend: a player that lives on the main thread as a QObject. BackendOutput
// makes one into the eos::client::Output that libeos' Player drives. There is one, the
// Windows media player (WinRtBackend), used when no mpv is found; mpv is an Output of
// libeos' own and does not come through here.
//
// A backend plays "the current track" and can be told which one follows, so the
// change happens inside it without a gap. It knows nothing of ids or the server; it
// is given ready URLs.
#pragma once

#include <QObject>
#include <QString>
#include <QVariantMap>

class AudioBackend : public QObject {
  Q_OBJECT

 public:
  using QObject::QObject;

  virtual QString name() const = 0;
  // false when it could not be set up; problem() says why.
  virtual bool ok() const = 0;
  virtual QString problem() const = 0;

  virtual double position() const = 0;  // seconds

  // `meta`: title, artist, album, coverUrl, and gain: the volume change in dB that
  // ReplayGain asks for (the backend does not read the file's tags itself).
  virtual void play(const QString& url, double startSeconds, bool paused, const QVariantMap& meta) = 0;
  // An empty url means the current track is the last.
  virtual void setNext(const QString& url, const QVariantMap& meta) = 0;
  virtual void setPaused(bool paused) = 0;
  virtual void seek(double seconds) = 0;
  virtual void stop() = 0;
  virtual void setVolume(int percent) = 0;  // 0..100
  virtual void setMuted(bool muted) = 0;

 signals:
  void positionChanged();
  // The current track ended and the one given to setNext() is now playing.
  void advanced();
  // The current track ended and nothing followed it.
  void finished();
  void failed(const QString& reason);
  void statusChanged();  // ok() or problem() changed
  // From the media keys and the system's "now playing" display, which the backend
  // answers itself.
  void pausedChanged(bool paused);
  void nextRequested();
  void previousRequested();
};
