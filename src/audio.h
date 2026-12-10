// Audio: where the sound goes. It picks the output (mpv when there is one, the
// Windows media player otherwise) and keeps the sound settings (ReplayGain, the
// output device). What plays, and when, is Playback's (libeos' Player).
#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

#include <memory>
#include <vector>

namespace eos::client {
class Mpv;
class Output;
}  // namespace eos::client
class BackendOutput;
class QJSEngine;
class QQmlEngine;
class WinRtBackend;

class Audio : public QObject {
  Q_OBJECT
  QML_ELEMENT
  QML_SINGLETON
  Q_PROPERTY(bool available READ available NOTIFY statusChanged)
  Q_PROPERTY(QString problem READ problem NOTIFY statusChanged)
  // "mpv" or "Windows".
  Q_PROPERTY(QString backend READ backendName NOTIFY statusChanged)
  // Kept between runs. replayGain: "track", "album" or "off"; preamp in dB.
  Q_PROPERTY(QString replayGain READ replayGain WRITE setReplayGain NOTIFY settingsChanged)
  Q_PROPERTY(double preamp READ preamp WRITE setPreamp NOTIFY settingsChanged)
  // dB for a track without ReplayGain values (while levelling is on).
  Q_PROPERTY(double fallback READ fallback WRITE setFallback NOTIFY settingsChanged)
  // What the server sends: "original" (the file as it is), "opus" or "mp3" (converted
  // there, at streamBitRate kbps). Takes effect from the next track loaded.
  Q_PROPERTY(QString streamFormat READ streamFormat WRITE setStreamFormat NOTIFY settingsChanged)
  Q_PROPERTY(int streamBitRate READ streamBitRate WRITE setStreamBitRate NOTIFY settingsChanged)
  // The id of the chosen device, "auto" for the system default. A chosen device
  // that is not connected stays chosen; the default is used until it is back.
  Q_PROPERTY(QString outputDevice READ outputDevice WRITE setOutputDevice NOTIFY settingsChanged)
  // Each {id, name}. Empty when the output cannot choose a device.
  Q_PROPERTY(QVariantList outputDevices READ outputDevices NOTIFY outputDevicesChanged)

 public:
  static Audio* instance();
  static Audio* create(QQmlEngine*, QJSEngine*);
  ~Audio() override;

  bool available() const;
  QString problem() const;
  QString backendName() const;
  QString replayGain() const { return replayGain_; }
  void setReplayGain(const QString& mode);
  double preamp() const { return preamp_; }
  void setPreamp(double db);
  double fallback() const { return fallback_; }
  void setFallback(double db);
  QString streamFormat() const { return format_; }
  void setStreamFormat(const QString& format);
  int streamBitRate() const { return bitRate_; }
  void setStreamBitRate(int kbps);
  // The bit rates offered for a format, lowest first, and the one it starts with.
  Q_INVOKABLE static QVariantList bitRates(const QString& format);
  static int defaultBitRate(const QString& format);
  QString outputDevice() const { return device_; }
  void setOutputDevice(const QString& id);
  QVariantList outputDevices() const { return devices_; }

  // The output in use. Replaced (outputReplaced) when mpv goes away.
  eos::client::Output& output();
  // The output answers the media keys itself (the Windows player); else Playback does.
  bool ownsMediaKeys() const { return !mpv_; }

 signals:
  void statusChanged();
  void settingsChanged();
  void outputDevicesChanged();
  void outputReplaced();
  // From an output that answers the media keys itself.
  void pausedByKeys(bool paused);
  void nextByKeys();
  void previousByKeys();

 private:
  explicit Audio(QObject* parent = nullptr);
  void useWindows();
  void readDevices();
  void applyOutputDevice();
  void applyGain();

  std::unique_ptr<eos::client::Mpv> mpv_;
  // An mpv that went away: kept until the app ends, since the player may still be
  // letting go of it on its own thread.
  std::vector<std::unique_ptr<eos::client::Mpv>> retired_;
  WinRtBackend* winrt_ = nullptr;
  BackendOutput* winrtOutput_ = nullptr;
  QString replayGain_ = QStringLiteral("track");
  double preamp_ = 0;
  double fallback_ = 0;
  QString format_ = QStringLiteral("original");
  int bitRate_ = 0;
  QString device_ = QStringLiteral("auto");
  QVariantList devices_;
};
