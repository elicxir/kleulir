// Server: what an account changes on the server beyond the library: its own password,
// its share links and, for an administrator, the users and the server's settings.
//
// Every call goes to the server at once and, when it has answered, the list it changed
// is read again. A call that is refused says so through problem(); one that leaves
// nothing to see says so through notice().
#pragma once

#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QtQml/qqmlregistration.h>

#include <functional>

#include <eos/client/api.h>

class QQmlEngine;
class QJSEngine;

class Server : public QObject {
  Q_OBJECT
  QML_ELEMENT
  QML_SINGLETON
  // Every user, by name: { username, admin }. An administrator's to read.
  Q_PROPERTY(QVariantList users READ users NOTIFY usersChanged)
  // Why the users could not be read, "" when they were.
  Q_PROPERTY(QString usersError READ usersError NOTIFY usersChanged)
  // The server's settings, an administrator's to read: false until they have been.
  Q_PROPERTY(bool settingsKnown READ settingsKnown NOTIFY settingsChanged)
  Q_PROPERTY(bool shareEnabled READ shareEnabled NOTIFY settingsChanged)
  // The address share links start with, from the server's config file; "" when it has
  // none and builds them from the address a request came to.
  Q_PROPERTY(QString sharePublicUrl READ sharePublicUrl NOTIFY settingsChanged)
  // The user's own share links, newest first: { id, url, description, created, expires,
  // lastVisited, visitCount, songCount, firstTitle }. The times are ISO 8601, "" for none.
  Q_PROPERTY(QVariantList shares READ shares NOTIFY sharesChanged)
  Q_PROPERTY(QString sharesError READ sharesError NOTIFY sharesChanged)

 public:
  static Server* instance();
  static Server* create(QQmlEngine*, QJSEngine*);

  QVariantList users() const { return users_; }
  QString usersError() const { return usersError_; }
  bool settingsKnown() const { return settingsKnown_; }
  bool shareEnabled() const { return shareEnabled_; }
  QString sharePublicUrl() const { return sharePublicUrl_; }
  QVariantList shares() const { return shares_; }
  QString sharesError() const { return sharesError_; }

  // ---- users (administrators; a password of one's own is anybody's) ----
  Q_INVOKABLE void refreshUsers();
  Q_INVOKABLE void createUser(const QString& username, const QString& password, bool admin);
  // The server refuses to take the last administrator's role away.
  Q_INVOKABLE void setUserAdmin(const QString& username, bool admin);
  Q_INVOKABLE void setPassword(const QString& username, const QString& password);
  // With the user go their keys, devices, stars, playlists, queue and share links.
  Q_INVOKABLE void deleteUser(const QString& username);

  // ---- settings (administrators) ----
  Q_INVOKABLE void refreshSettings();
  Q_INVOKABLE void setShareEnabled(bool enabled);

  // ---- share links (while Session.share) ----
  Q_INVOKABLE void refreshShares();
  // Songs, albums and playlists by id. Answers with shareCreated.
  Q_INVOKABLE void createShare(const QStringList& ids, const QString& description);
  Q_INVOKABLE void setShareDescription(const QString& id, const QString& description);
  // From now; 0 days: it never expires.
  Q_INVOKABLE void setShareExpiry(const QString& id, int days);
  Q_INVOKABLE void deleteShare(const QString& id);

 signals:
  void usersChanged();
  void settingsChanged();
  void sharesChanged();
  void shareCreated(const QString& url);
  void notice(const QString& message);
  void problem(const QString& message);

 private:
  explicit Server(QObject* parent = nullptr);
  // `work` on a worker thread; what it returns, on the main thread, if the session is
  // still the same one. What it throws goes to `failed`, or to problem() without one.
  void run(std::function<std::function<void()>(eos::client::Api&)> work,
           std::function<void(const QString&)> failed = {});
  void applySettings(const eos::client::ServerSettings& settings);

  QVariantList users_, shares_;
  QString usersError_, sharesError_;
  bool settingsKnown_ = false;
  bool shareEnabled_ = false;
  QString sharePublicUrl_;
};
