#include "audio.h"

#include <QCoreApplication>
#include <QFileInfo>
#include <QJSEngine>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>

#include <eos/client/mpv.h>

#include "backendoutput.h"
#include "winrtbackend.h"

namespace {

// Where mpv.exe is: KLEULIR_MPV, next to kleulir (bundled), PATH, or the usual
// install folders. Empty when there is none.
QString findMpv() {
  const QString fromEnv = qEnvironmentVariable("KLEULIR_MPV");
  if (!fromEnv.isEmpty() && QFileInfo::exists(fromEnv)) return fromEnv;

  const QString appDir = QCoreApplication::applicationDirPath();
  for (const QString& candidate : {appDir + "/mpv.exe", appDir + "/mpv/mpv.exe"}) {
    if (QFileInfo::exists(candidate)) return candidate;
  }

  const QString onPath = QStandardPaths::findExecutable("mpv.exe");
  if (!onPath.isEmpty()) return onPath;

  QStringList folders;
  for (const char* var : {"ProgramFiles", "ProgramFiles(x86)", "LOCALAPPDATA"}) {
    const QString base = qEnvironmentVariable(var);
    if (base.isEmpty()) continue;
    folders << base + "/MPV Player" << base + "/mpv" << base + "/Programs/mpv";
  }
  return QStandardPaths::findExecutable("mpv.exe", folders);
}

bool isGainMode(const QString& mode) { return mode == "track" || mode == "album" || mode == "off"; }
bool isFormat(const QString& format) { return format == "original" || format == "opus" || format == "mp3"; }

}  // namespace

Audio::Audio(QObject* parent) : QObject(parent) {
  const QSettings settings;
  const QString mode = settings.value("audio/replayGain", replayGain_).toString();
  if (isGainMode(mode)) replayGain_ = mode;
  preamp_ = qBound(-15.0, settings.value("audio/preamp", 0.0).toDouble(), 15.0);
  fallback_ = qBound(-15.0, settings.value("audio/fallback", 0.0).toDouble(), 15.0);
  const QString format = settings.value("audio/streamFormat", format_).toString();
  if (isFormat(format)) format_ = format;
  bitRate_ = settings.value("audio/streamBitRate", defaultBitRate(format_)).toInt();
  if (!bitRates(format_).contains(bitRate_)) bitRate_ = defaultBitRate(format_);
  device_ = settings.value("audio/device", device_).toString();

  // mpv when there is one (KLEULIR_AUDIO=windows skips it, for comparing the two).
  const QString exe = qEnvironmentVariable("KLEULIR_AUDIO") == "windows" ? QString() : findMpv();
  if (!exe.isEmpty()) {
    eos::client::MpvOptions o;
    o.executable = exe.toStdString();
    o.client_name = "kleulir";
    o.replay_gain = replayGain_.toStdString();
    o.preamp_db = preamp_;
    o.fallback_db = replayGain_ == "off" ? 0 : fallback_;
    o.volume = 80;
    mpv_ = std::make_unique<eos::client::Mpv>(o);
    if (mpv_->ok()) {
      mpv_->on_audio_devices_changed([this] { QMetaObject::invokeMethod(this, [this] { readDevices(); }); });
      // mpv went away while running: carry on with the Windows player.
      auto* watch = new QTimer(this);
      watch->setInterval(1000);
      connect(watch, &QTimer::timeout, this, [this, watch] {
        if (!mpv_ || mpv_->ok()) return;
        qWarning("kleulir: %s Falling back to the Windows media player.", mpv_->problem().c_str());
        watch->stop();
        retired_.push_back(std::move(mpv_));
        useWindows();
        emit statusChanged();
        emit outputReplaced();
      });
      watch->start();
    } else {
      qWarning("kleulir: %s", mpv_->problem().c_str());
      mpv_.reset();
    }
  }
  if (!mpv_) useWindows();
}

Audio::~Audio() = default;

Audio* Audio::instance() {
  static Audio* audio = new Audio(QCoreApplication::instance());
  return audio;
}

Audio* Audio::create(QQmlEngine*, QJSEngine*) {
  QJSEngine::setObjectOwnership(instance(), QJSEngine::CppOwnership);
  return instance();
}

void Audio::useWindows() {
  winrt_ = new WinRtBackend(this);
  winrtOutput_ = new BackendOutput(winrt_, this);
  connect(winrt_, &AudioBackend::statusChanged, this, &Audio::statusChanged);
  connect(winrtOutput_, &BackendOutput::pausedByKeys, this, &Audio::pausedByKeys);
  connect(winrtOutput_, &BackendOutput::nextByKeys, this, &Audio::nextByKeys);
  connect(winrtOutput_, &BackendOutput::previousByKeys, this, &Audio::previousByKeys);
  devices_.clear();
  emit outputDevicesChanged();
}

eos::client::Output& Audio::output() {
  if (mpv_) return *mpv_;
  return *winrtOutput_;
}

bool Audio::available() const { return mpv_ ? mpv_->ok() : winrt_->ok(); }
QString Audio::problem() const { return mpv_ ? QString::fromStdString(mpv_->problem()) : winrt_->problem(); }
QString Audio::backendName() const { return mpv_ ? QStringLiteral("mpv") : winrt_->name(); }

void Audio::setReplayGain(const QString& mode) {
  if (mode == replayGain_ || !isGainMode(mode)) return;
  replayGain_ = mode;
  QSettings().setValue("audio/replayGain", mode);
  applyGain();
  emit settingsChanged();
}

void Audio::setPreamp(double db) {
  db = qBound(-15.0, db, 15.0);
  if (qFuzzyCompare(db + 100, preamp_ + 100)) return;
  preamp_ = db;
  QSettings().setValue("audio/preamp", db);
  applyGain();
  emit settingsChanged();
}

void Audio::setFallback(double db) {
  db = qBound(-15.0, db, 15.0);
  if (qFuzzyCompare(db + 100, fallback_ + 100)) return;
  fallback_ = db;
  QSettings().setValue("audio/fallback", db);
  applyGain();
  emit settingsChanged();
}

// mpv applies the fallback even while levelling is off, so it gets none then.
void Audio::applyGain() {
  if (mpv_) mpv_->set_replay_gain(replayGain_.toStdString(), preamp_, replayGain_ == "off" ? 0 : fallback_);
}

// The server's ranges: Opus 32 to 256 kbps, MP3 96 to 320.
QVariantList Audio::bitRates(const QString& format) {
  if (format == "opus") return {64, 96, 128, 160, 192, 256};
  if (format == "mp3") return {128, 192, 256, 320};
  return {};
}

int Audio::defaultBitRate(const QString& format) {
  if (format == "opus") return 128;
  if (format == "mp3") return 192;
  return 0;
}

void Audio::setStreamFormat(const QString& format) {
  if (format == format_ || !isFormat(format)) return;
  format_ = format;
  if (!bitRates(format_).contains(bitRate_)) bitRate_ = defaultBitRate(format_);
  QSettings settings;
  settings.setValue("audio/streamFormat", format_);
  settings.setValue("audio/streamBitRate", bitRate_);
  emit settingsChanged();
}

void Audio::setStreamBitRate(int kbps) {
  if (kbps == bitRate_ || !bitRates(format_).contains(kbps)) return;
  bitRate_ = kbps;
  QSettings().setValue("audio/streamBitRate", kbps);
  emit settingsChanged();
}

void Audio::setOutputDevice(const QString& id) {
  if (id == device_ || id.isEmpty()) return;
  device_ = id;
  QSettings().setValue("audio/device", id);
  applyOutputDevice();
  emit settingsChanged();
}

// mpv also lists "auto" and other audio systems; only the Windows devices are offered.
void Audio::readDevices() {
  if (!mpv_) return;
  QVariantList devices;
  for (const auto& d : mpv_->audio_devices()) {
    const QString id = QString::fromStdString(d.id);
    if (!id.startsWith("wasapi/")) continue;
    devices.append(QVariantMap{{"id", id}, {"name", QString::fromStdString(d.name)}});
  }
  if (devices == devices_) return;
  devices_ = devices;
  applyOutputDevice();
  emit outputDevicesChanged();
}

// The chosen device when it is there, the system default while it is not: asking
// for a device that is gone would leave playback silent.
void Audio::applyOutputDevice() {
  if (!mpv_) return;
  bool present = device_ == "auto";
  for (const QVariant& device : std::as_const(devices_)) present = present || device.toMap().value("id") == device_;
  if (present)
    mpv_->set_audio_device(device_.toStdString());
  else if (!devices_.isEmpty())
    mpv_->set_audio_device("auto");
}
