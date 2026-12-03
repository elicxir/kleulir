#include "app.h"

#include <algorithm>
#include <QCoreApplication>
#include <QFont>
#include <QFontDatabase>
#include <QClipboard>
#include <QDateTime>
#include <QGuiApplication>
#include <QLocalServer>
#include <QLocalSocket>
#include <QPointer>
#include <QImage>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QStyleHints>
#include <QSettings>
#include <QUrl>

#include <cmath>

#include <windows.h>

namespace {

// What this run started with.
double startedScale = 1.0;
QString startedFont;
// This run put QT_SCALE_FACTOR in its environment itself.
bool scaleSetHere = false;
// What restart() passes the next kleulir: this one's process id.
const char kAfter[] = "--after=";
// The wheel setting of Windows, read before kleulir puts its own in its place.
int systemWheel = 3;

// The QML-side App object, once the engine has created it.
QPointer<App> appInstance;
bool activationPending = false;

// Usable before QCoreApplication exists, so the names are spelled out.
QSettings settings() { return QSettings(QStringLiteral("kleulir"), QStringLiteral("kleulir")); }

double savedScale() {
  const double scale = settings().value("appearance/scale", 1.0).toDouble();
  return scale >= 0.5 && scale <= 3.0 ? scale : 1.0;
}

QString savedFont() { return settings().value("appearance/font").toString(); }

int savedWheelLines() {
  const int lines = settings().value("input/wheelLines", 0).toInt();
  return lines >= 1 && lines <= 30 ? lines : 0;
}

// Flickable reads this hint on every wheel event, so every list follows at once.
void useWheelLines(int lines) { QGuiApplication::styleHints()->setWheelScrollLines(lines > 0 ? lines : systemWheel); }

}  // namespace

App::App(QObject* parent) : QObject(parent) {
  appInstance = this;
  // A launch that arrived before the UI existed.
  if (activationPending) {
    activationPending = false;
    QMetaObject::invokeMethod(this, &App::activationRequested, Qt::QueuedConnection);
  }
}

bool App::handOverToRunningInstance() {
  const QString name = QStringLiteral("kleulir-instance");

  QLocalSocket socket;
  socket.connectToServer(name);
  if (socket.waitForConnected(300)) {
    // Windows only lets the foreground process hand the foreground on.
    AllowSetForegroundWindow(ASFW_ANY);
    socket.write("show");
    socket.waitForBytesWritten(500);
    socket.disconnectFromServer();
    return true;
  }

  auto* server = new QLocalServer(QCoreApplication::instance());
  // Windows: a second server cannot take a name that is in use, so a race between
  // two launches leaves exactly one listener.
  server->setSocketOptions(QLocalServer::UserAccessOption);
  if (!server->listen(name)) return false;  // could not listen: just run
  QObject::connect(server, &QLocalServer::newConnection, server, [server] {
    while (QLocalSocket* client = server->nextPendingConnection()) {
      client->deleteLater();
      if (appInstance)
        emit appInstance->activationRequested();
      else
        activationPending = true;
    }
  });
  return false;
}

void App::applyScale() {
  startedScale = savedScale();
  // On top of the monitor's own scaling. An explicit QT_SCALE_FACTOR from outside wins.
  if (std::abs(startedScale - 1.0) > 0.001 && !qEnvironmentVariableIsSet("QT_SCALE_FACTOR")) {
    qputenv("QT_SCALE_FACTOR", QByteArray::number(startedScale, 'f', 2));
    scaleSetHere = true;
  }
}

void App::waitForPrevious(int argc, char* argv[]) {
  for (int i = 1; i < argc; ++i) {
    const QByteArray arg(argv[i]);
    if (!arg.startsWith(kAfter)) continue;
    const DWORD pid = arg.mid(sizeof(kAfter) - 1).toULong();
    if (pid == 0) return;
    // No such process any more: nothing to wait for. Otherwise until it has ended; a
    // kleulir that hangs on its way out is not waited for longer than this.
    if (const HANDLE process = OpenProcess(SYNCHRONIZE, FALSE, pid)) {
      WaitForSingleObject(process, 15000);
      CloseHandle(process);
    }
    return;
  }
}

void App::applyFont() {
  startedFont = savedFont();
  if (startedFont.isEmpty()) return;
  QFont font = QGuiApplication::font();
  font.setFamily(startedFont);
  QGuiApplication::setFont(font);
}

double App::uiScale() const { return savedScale(); }

void App::setUiScale(double scale) {
  if (std::abs(scale - savedScale()) < 0.001) return;
  settings().setValue("appearance/scale", scale);
  emit changed();
}

QString App::fontFamily() const { return savedFont(); }

void App::setFontFamily(const QString& family) {
  if (family == savedFont()) return;
  settings().setValue("appearance/font", family);
  emit changed();
}

QStringList App::fontFamilies() const {
  QStringList families;
  for (const QString& family : QFontDatabase::families()) {
    // Vertical-writing variants (@...) and private fonts are not for UI text.
    if (!family.startsWith('@') && !QFontDatabase::isPrivateFamily(family)) families << family;
  }
  return families;
}

bool App::restartRequired() const {
  return std::abs(savedScale() - startedScale) > 0.001 || savedFont() != startedFont;
}

void App::applyWheel() {
  systemWheel = QGuiApplication::styleHints()->wheelScrollLines();
  if (savedWheelLines() > 0) useWheelLines(savedWheelLines());
}

int App::wheelLines() const { return savedWheelLines(); }

void App::setWheelLines(int lines) {
  if (lines < 1 || lines > 30) lines = 0;
  if (lines == savedWheelLines()) return;
  settings().setValue("input/wheelLines", lines);
  useWheelLines(lines);
  emit changed();
}

int App::systemWheelLines() const { return systemWheel; }

int App::artistColumnWidth() const {
  return std::clamp(settings().value("lists/artistColumnWidth", 170).toInt(), 80, 400);
}

void App::setArtistColumnWidth(int pixels) {
  pixels = std::clamp(pixels, 80, 400);
  if (pixels == artistColumnWidth()) return;
  settings().setValue("lists/artistColumnWidth", pixels);
  emit changed();
}

double App::albumSize() const {
  return std::clamp(settings().value("lists/albumSize", 1.0).toDouble(), 0.5, 2.0);
}

void App::setAlbumSize(double size) {
  size = std::clamp(size, 0.5, 2.0);
  if (std::abs(size - albumSize()) < 0.001) return;
  settings().setValue("lists/albumSize", size);
  emit changed();
}

QString App::queueCover() const {
  const QString source = settings().value("queue/cover", "played").toString();
  return source == "own" || source == "main" ? source : QStringLiteral("played");
}

void App::setQueueCover(const QString& source) {
  if (source == queueCover() || (source != "own" && source != "main" && source != "played")) return;
  settings().setValue("queue/cover", source);
  emit changed();
}

bool App::skipButtons() const { return settings().value("playerBar/skipButtons", true).toBool(); }

void App::setSkipButtons(bool shown) {
  if (shown == skipButtons()) return;
  settings().setValue("playerBar/skipButtons", shown);
  emit changed();
}

bool App::repeatButton() const { return settings().value("playerBar/repeatButton", true).toBool(); }

void App::setRepeatButton(bool shown) {
  if (shown == repeatButton()) return;
  settings().setValue("playerBar/repeatButton", shown);
  emit changed();
}

QString App::screenshotFolder() const { return settings().value("screenshots/folder").toString(); }

void App::setScreenshotFolder(const QString& folder) {
  QString path = folder.startsWith("file:") ? QUrl(folder).toLocalFile() : folder;
  if (!path.isEmpty()) path = QDir::toNativeSeparators(QDir::cleanPath(path));
  if (path == screenshotFolder()) return;
  if (path.isEmpty())
    settings().remove("screenshots/folder");
  else
    settings().setValue("screenshots/folder", path);
  emit changed();
}

QString App::version() const { return QStringLiteral(KLEULIR_VERSION); }

QString App::qtVersion() const { return QString::fromLatin1(qVersion()); }

namespace {
// A file or folder next to kleulir.exe, as a file: URL; "" when it is not there.
QString besideExe(const QString& name) {
  const QString path = QCoreApplication::applicationDirPath() + "/" + name;
  return QFileInfo::exists(path) ? QUrl::fromLocalFile(path).toString() : QString();
}
}  // namespace

QString App::licenceUrl() const { return besideExe(QStringLiteral("LICENSE")); }

QString App::thirdPartyUrl() const { return besideExe(QStringLiteral("licenses")); }

bool App::closeToTray() const { return settings().value("tray/closeToTray", false).toBool(); }

void App::setCloseToTray(bool on) {
  if (on == closeToTray()) return;
  settings().setValue("tray/closeToTray", on);
  emit changed();
}

namespace {

QSettings runKey() {
  return QSettings(QStringLiteral("HKEY_CURRENT_USER\\Software\\Microsoft\\Windows\\CurrentVersion\\Run"),
                   QSettings::NativeFormat);
}

// What Windows runs at sign-in: this kleulir.exe, staying in the tray.
QString runCommand() {
  return QStringLiteral("\"%1\" --hidden").arg(QDir::toNativeSeparators(QCoreApplication::applicationFilePath()));
}

}  // namespace

// On only when the entry starts this very kleulir.exe: after the folder has been
// moved the old entry is stale, and turning the option on again rewrites it.
bool App::startWithWindows() const {
  return runKey().value(QStringLiteral("kleulir")).toString().compare(runCommand(), Qt::CaseInsensitive) == 0;
}

void App::setStartWithWindows(bool on) {
  if (on == startWithWindows()) return;
  QSettings key = runKey();
  if (on)
    key.setValue(QStringLiteral("kleulir"), runCommand());
  else
    key.remove(QStringLiteral("kleulir"));
  emit changed();
}

void App::copyText(const QString& text) const { QGuiApplication::clipboard()->setText(text); }

QString App::saveScreenshot(QQuickWindow* window) const {
  if (!window) return {};
  const QImage image = window->grabWindow();
  if (image.isNull()) return {};
  const QString name = "kleulir-" + QDateTime::currentDateTime().toString("yyyyMMdd-HHmmss");
  // The chosen folder, else Pictures. Windows' controlled folder access keeps programs
  // it does not know out of Pictures (and others), so failing those, kleulir's own
  // data folder.
  QStringList folders;
  if (!screenshotFolder().isEmpty()) folders << QDir::fromNativeSeparators(screenshotFolder());
  folders << QStandardPaths::writableLocation(QStandardPaths::PicturesLocation) + "/kleulir"
          << QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation) + "/screenshots";
  for (const QString& folder : folders) {
    if (!QDir().mkpath(folder)) continue;
    QString path = folder + "/" + name + ".png";
    for (int n = 2; QFile::exists(path); ++n) path = folder + "/" + name + "-" + QString::number(n) + ".png";
    if (image.save(path)) return QDir::toNativeSeparators(path);
  }
  return {};
}

void App::restart() {
  QProcess next;
  next.setProgram(QCoreApplication::applicationFilePath());
  // The next kleulir waits until this one has gone (waitForPrevious): were it to start
  // while this one still listens for later launches, it would take itself for one of
  // those, ask this one to show its window, and exit. Neither would be left.
  next.setArguments({QString::fromLatin1(kAfter) + QString::number(QCoreApplication::applicationPid())});
  // The scale this run chose is not one "from outside" for the next: left in the
  // environment, it would win over the scale just saved.
  QProcessEnvironment environment = QProcessEnvironment::systemEnvironment();
  if (scaleSetHere) environment.remove(QStringLiteral("QT_SCALE_FACTOR"));
  next.setProcessEnvironment(environment);
  next.startDetached();
  // exit(), not quit(): quit() asks the window to close, and with the tray option
  // on the window answers by hiding instead.
  QCoreApplication::exit(0);
}

namespace {

QString statePath(const QString& name) {
  QString safe = name;
  safe.removeIf([](QChar c) { return !c.isLetterOrNumber() && c != '-' && c != '_'; });
  const QString folder = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation) + "/state";
  QDir().mkpath(folder);
  return folder + "/" + safe + ".json";
}

}  // namespace

bool App::screenshotRun() { return !qEnvironmentVariableIsEmpty("KLEULIR_SCREENSHOT"); }

QString App::loadState(const QString& name) {
  QFile file(statePath(name));
  if (!file.open(QIODevice::ReadOnly)) return {};
  return QString::fromUtf8(file.readAll());
}

void App::saveState(const QString& name, const QString& text) {
  // A screenshot run is a test: it shows the saved state but must not change it
  // (a --demo-play run would otherwise replace the everyday queue).
  if (screenshotRun()) return;
  QSaveFile file(statePath(name));
  if (!file.open(QIODevice::WriteOnly)) return;
  file.write(text.toUtf8());
  file.commit();
}
