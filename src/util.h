// Small things more than one file needs: Qt's types to and from the standard library's
// (libeos speaks std::string), the words for a call that failed, and worker threads.
#pragma once

#include <QString>
#include <QStringList>

#include <exception>
#include <string>
#include <vector>

class QThreadPool;

inline QString qs(const std::string& s) { return QString::fromStdString(s); }

std::vector<std::string> toStd(const QStringList& list);

// What to tell the user when a call to the server threw.
QString describe(const std::exception& e);

// A pool of `threads` workers that is never deleted: Qt waits for a pool's threads when
// the pool goes away, and a request to a server that does not answer would hold the
// exit up for its whole timeout.
QThreadPool* newWorkers(int threads);
