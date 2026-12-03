#include "server.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QJSEngine>
#include <QVariantMap>

#include "session.h"

using namespace eos::client;

namespace {

QString qs(const std::string& s) { return QString::fromStdString(s); }

QString describe(const std::exception& e) {
  if (const auto* error = dynamic_cast<const Error*>(&e)) {
    if (error->offline()) return QStringLiteral("Cannot reach the server.");
  }
  return QString::fromUtf8(e.what());
}

QVariantMap shareMap(const Share& s) {
  return {
      {"id", qs(s.id)},
      {"url", qs(s.url)},
      {"description", qs(s.description)},
      {"created", qs(s.created)},
      {"expires", s.expires ? qs(*s.expires) : QString()},
      {"lastVisited", s.last_visited ? qs(*s.last_visited) : QString()},
      {"visitCount", static_cast<qlonglong>(s.visit_count)},
      {"songCount", static_cast<int>(s.songs.size())},
      {"firstTitle", s.songs.empty() ? QString() : qs(s.songs.front().title)},
  };
}

}  // namespace

Server::Server(QObject* parent) : QObject(parent) {
  // Logged out, or another server: nothing of the last one may stay.
  connect(Session::instance(), &Session::changed, this, [this] {
    if (Session::instance()->state() == Session::Ready) return;
    if (!users_.isEmpty() || !usersError_.isEmpty()) {
      users_.clear();
      usersError_.clear();
      emit usersChanged();
    }
    if (!shares_.isEmpty() || !sharesError_.isEmpty()) {
      shares_.clear();
      sharesError_.clear();
      emit sharesChanged();
    }
    if (settingsKnown_) {
      settingsKnown_ = false;
      shareEnabled_ = false;
      sharePublicUrl_.clear();
      emit settingsChanged();
    }
  });
}

Server* Server::instance() {
  static Server* server = new Server(QCoreApplication::instance());
  return server;
}

Server* Server::create(QQmlEngine*, QJSEngine*) {
  QJSEngine::setObjectOwnership(instance(), QJSEngine::CppOwnership);
  return instance();
}

void Server::run(std::function<std::function<void()>(Api&)> work, std::function<void(const QString&)> failed) {
  auto api = Session::instance()->api();
  if (!api) return;
  Session::async([this, api, work = std::move(work), failed = std::move(failed)] {
    try {
      auto done = work(*api);
      Session::onMain([api, done = std::move(done)] {
        if (done && Session::instance()->api() == api) done();
      });
    } catch (const std::exception& e) {
      const QString text = describe(e);
      Session::onMain([this, api, text, failed] {
        if (Session::instance()->api() != api) return;
        if (failed)
          failed(text);
        else
          emit problem(text);
      });
    }
  });
}

// ---- users ---------------------------------------------------------------------

void Server::refreshUsers() {
  run(
      [this](Api& api) {
        QVariantList list;
        for (const User& u : api.users()) list.append(QVariantMap{{"username", qs(u.username)}, {"admin", u.admin}});
        return [this, list] {
          if (users_ == list && usersError_.isEmpty()) return;
          users_ = list;
          usersError_.clear();
          emit usersChanged();
        };
      },
      [this](const QString& text) {
        usersError_ = text;
        emit usersChanged();
      });
}

void Server::createUser(const QString& username, const QString& password, bool admin) {
  run([this, username, password, admin](Api& api) {
    api.create_user(username.toStdString(), password.toStdString(), admin);
    return [this, username] {
      refreshUsers();
      emit notice(QStringLiteral("Added the user ") + username);
    };
  });
}

void Server::setUserAdmin(const QString& username, bool admin) {
  run(
      [this, username, admin](Api& api) {
        UserUpdate update;
        update.admin = admin;
        api.update_user(username.toStdString(), update);
        return [this, username] {
          refreshUsers();
          // One's own role: what the pages offer follows it.
          if (username == Session::instance()->username()) Session::instance()->refreshUser();
        };
      },
      [this](const QString& text) {
        emit problem(text);
        refreshUsers();  // the switch goes back to what the server has
        emit usersChanged();
      });
}

void Server::setPassword(const QString& username, const QString& password) {
  run([this, username, password](Api& api) {
    api.change_password(username.toStdString(), password.toStdString());
    return [this, username] {
      emit notice(username == Session::instance()->username() ? QStringLiteral("Password changed")
                                                               : QStringLiteral("Password changed for ") + username);
    };
  });
}

void Server::deleteUser(const QString& username) {
  run([this, username](Api& api) {
    api.delete_user(username.toStdString());
    return [this, username] {
      refreshUsers();
      emit notice(QStringLiteral("Deleted the user ") + username);
    };
  });
}

// ---- settings ------------------------------------------------------------------

void Server::applySettings(const ServerSettings& settings) {
  settingsKnown_ = true;
  shareEnabled_ = settings.share_enabled;
  sharePublicUrl_ = settings.share_public_url ? qs(*settings.share_public_url) : QString();
  emit settingsChanged();
}

void Server::refreshSettings() {
  run([this](Api& api) {
    const ServerSettings settings = api.settings();
    return [this, settings] { applySettings(settings); };
  });
}

void Server::setShareEnabled(bool enabled) {
  run(
      [this, enabled](Api& api) {
        SettingsUpdate update;
        update.share_enabled = enabled;
        const ServerSettings settings = api.update_settings(update);
        return [this, settings] {
          applySettings(settings);
          // Whether this account may share follows the setting.
          Session::instance()->refreshUser();
        };
      },
      [this](const QString& text) {
        emit problem(text);
        emit settingsChanged();  // the switch goes back
      });
}

// ---- share links ---------------------------------------------------------------

void Server::refreshShares() {
  run(
      [this](Api& api) {
        QVariantList list;
        for (const Share& s : api.shares()) list.append(shareMap(s));
        return [this, list] {
          if (shares_ == list && sharesError_.isEmpty()) return;
          shares_ = list;
          sharesError_.clear();
          emit sharesChanged();
        };
      },
      [this](const QString& text) {
        sharesError_ = text;
        emit sharesChanged();
      });
}

void Server::createShare(const QStringList& ids, const QString& description) {
  if (ids.isEmpty()) return;
  run([this, ids, description](Api& api) {
    std::vector<std::string> list;
    for (const QString& id : ids) list.push_back(id.toStdString());
    const Share share = api.create_share(list, description.toStdString());
    const QString url = qs(share.url);
    return [this, url] {
      refreshShares();
      emit shareCreated(url);
    };
  });
}

void Server::setShareDescription(const QString& id, const QString& description) {
  run([this, id, description](Api& api) {
    ShareUpdate update;
    update.description = description.toStdString();
    api.update_share(id.toStdString(), update);
    return [this] { refreshShares(); };
  });
}

void Server::setShareExpiry(const QString& id, int days) {
  run([this, id, days](Api& api) {
    ShareUpdate update;
    update.expires_ms = days > 0 ? QDateTime::currentMSecsSinceEpoch() + qint64(days) * 24 * 60 * 60 * 1000 : 0;
    api.update_share(id.toStdString(), update);
    return [this] { refreshShares(); };
  });
}

void Server::deleteShare(const QString& id) {
  run([this, id](Api& api) {
    api.delete_share(id.toStdString());
    return [this] { refreshShares(); };
  });
}
