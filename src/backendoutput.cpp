#include "backendoutput.h"

#include <QVariantMap>

#include "audiobackend.h"

namespace {

QVariantMap metaOf(const eos::client::TrackInfo& info) {
  return {
      {"title", QString::fromStdString(info.title)},
      {"artist", QString::fromStdString(info.artist)},
      {"album", QString::fromStdString(info.album)},
      {"coverUrl", QString::fromStdString(info.cover_url)},
      {"gain", info.gain_db},
  };
}

}  // namespace

BackendOutput::BackendOutput(AudioBackend* backend, QObject* parent) : QObject(parent), backend_(backend) {
  ok_ = backend_->ok();
  connect(backend_, &AudioBackend::positionChanged, this, [this] { position_ = backend_->position(); });
  connect(backend_, &AudioBackend::advanced, this, [this] {
    position_ = 0;
    emit_advanced();
  });
  connect(backend_, &AudioBackend::finished, this, [this] { emit_finished(); });
  connect(backend_, &AudioBackend::failed, this, [this](const QString& reason) {
    if (backend_->ok())
      emit_failed(reason.toStdString());
    else
      emit_lost(reason.toStdString());
  });
  connect(backend_, &AudioBackend::statusChanged, this, [this] {
    const bool was = ok_.exchange(backend_->ok());
    if (was && !ok_) emit_lost(backend_->problem().toStdString());
  });
  connect(backend_, &AudioBackend::pausedChanged, this, &BackendOutput::pausedByKeys);
  connect(backend_, &AudioBackend::nextRequested, this, &BackendOutput::nextByKeys);
  connect(backend_, &AudioBackend::previousRequested, this, &BackendOutput::previousByKeys);
}

void BackendOutput::onMain(std::function<void()> f) { QMetaObject::invokeMethod(this, std::move(f), Qt::QueuedConnection); }

std::string BackendOutput::problem() const { return backend_->problem().toStdString(); }

void BackendOutput::play(const std::string& url, double start, bool paused, const eos::client::TrackInfo& info) {
  position_ = start;
  onMain([this, url = QString::fromStdString(url), start, paused, meta = metaOf(info)] {
    backend_->play(url, start, paused, meta);
  });
}

void BackendOutput::set_next(const std::string& url, const eos::client::TrackInfo& info) {
  onMain([this, url = QString::fromStdString(url), meta = metaOf(info)] { backend_->setNext(url, meta); });
}

void BackendOutput::set_paused(bool paused) {
  onMain([this, paused] { backend_->setPaused(paused); });
}

void BackendOutput::seek(double seconds) {
  position_ = seconds;
  onMain([this, seconds] { backend_->seek(seconds); });
}

void BackendOutput::stop() {
  position_ = 0;
  onMain([this] { backend_->stop(); });
}

void BackendOutput::set_volume(int percent) {
  onMain([this, percent] { backend_->setVolume(percent); });
}

void BackendOutput::set_muted(bool muted) {
  onMain([this, muted] { backend_->setMuted(muted); });
}
