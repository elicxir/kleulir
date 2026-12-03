#include "util.h"

#include <QThreadPool>

#include <eos/client/error.h>

std::vector<std::string> toStd(const QStringList& list) {
  std::vector<std::string> out;
  out.reserve(static_cast<size_t>(list.size()));
  for (const QString& s : list) out.push_back(s.toStdString());
  return out;
}

QString describe(const std::exception& e) {
  const auto* error = dynamic_cast<const eos::client::Error*>(&e);
  if (error && error->offline()) return QStringLiteral("Cannot reach the server.");
  return QString::fromUtf8(e.what());
}

QThreadPool* newWorkers(int threads) {
  auto* pool = new QThreadPool;
  pool->setMaxThreadCount(threads);
  return pool;
}
