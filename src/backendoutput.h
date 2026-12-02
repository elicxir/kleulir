// BackendOutput: an AudioBackend (a QObject on the main thread; the Windows media
// player) seen as an eos::client::Output, which libeos' Player calls from its own
// thread. Calls are handed to the main thread; the position is kept in step here.
#pragma once

#include <QObject>

#include <atomic>
#include <eos/client/output.h>
#include <functional>

class AudioBackend;

class BackendOutput : public QObject, public eos::client::Output {
  Q_OBJECT

 public:
  // `backend` stays owned by the caller and must outlive this.
  explicit BackendOutput(AudioBackend* backend, QObject* parent = nullptr);

  bool ok() const override { return ok_; }
  std::string problem() const override;
  void play(const std::string& url, double start_seconds, bool paused, const eos::client::TrackInfo& info) override;
  void set_next(const std::string& url, const eos::client::TrackInfo& info) override;
  void set_paused(bool paused) override;
  void seek(double seconds) override;
  void stop() override;
  void set_volume(int percent) override;
  void set_muted(bool muted) override;
  double position() const override { return position_; }
  double duration() const override { return 0; }  // not known: no early-end check

 signals:
  // The backend answers the media keys itself (the Windows player does).
  void pausedByKeys(bool paused);
  void nextByKeys();
  void previousByKeys();

 private:
  void onMain(std::function<void()> f);

  AudioBackend* backend_;
  std::atomic<bool> ok_{false};
  std::atomic<double> position_{0};
};
