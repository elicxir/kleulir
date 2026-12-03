// App: application-wide preferences that are not about one server — display scale,
// font, and whether kleulir stays in the system tray.
//
// Scale and font are applied once at start-up (the scale has to be set before Qt
// creates its first window), so changing them asks for a restart.
#pragma once

#include <QObject>
#include <QQuickWindow>
#include <QString>
#include <QStringList>
#include <QtQml/qqmlregistration.h>

class App : public QObject {
  Q_OBJECT
  QML_ELEMENT
  QML_SINGLETON
  Q_PROPERTY(double uiScale READ uiScale WRITE setUiScale NOTIFY changed)        // 1.0 = 100%
  Q_PROPERTY(QString fontFamily READ fontFamily WRITE setFontFamily NOTIFY changed)  // "" = system default
  Q_PROPERTY(QStringList fontFamilies READ fontFamilies CONSTANT)
  // The saved scale or font differs from what this run started with.
  Q_PROPERTY(bool restartRequired READ restartRequired NOTIFY changed)
  // How far one notch of the mouse wheel moves a list, in lines (a line is 24 pixels).
  // 0 follows the Windows setting, which is systemWheelLines. Applies at once.
  Q_PROPERTY(int wheelLines READ wheelLines WRITE setWheelLines NOTIFY changed)
  Q_PROPERTY(int systemWheelLines READ systemWheelLines CONSTANT)
  // Song lists: the most room the artist column takes, in pixels (the artist-and-album
  // column of search results takes 1.75 times that). The title gets the rest.
  Q_PROPERTY(int artistColumnWidth READ artistColumnWidth WRITE setArtistColumnWidth NOTIFY changed)
  // Album covers in grids and rows, against their usual size: 1.0 = 100%. Applies at
  // once (unlike uiScale, it is only a number the pages read).
  Q_PROPERTY(double albumSize READ albumSize WRITE setAlbumSize NOTIFY changed)
  // The cover a track shows (queue, player bar, Windows media overlay, an artist's
  // picks): "played", the album it was played from (a virtual album's own cover), else
  // its main album; "main", its main album (the first virtual album it is on, else its
  // file's); "own", the album its file belongs to.
  Q_PROPERTY(QString queueCover READ queueCover WRITE setQueueCover NOTIFY changed)
  // The player bar's optional buttons: the pair that moves 10 seconds back and forward
  // in the track, and repeat.
  Q_PROPERTY(bool skipButtons READ skipButtons WRITE setSkipButtons NOTIFY changed)
  Q_PROPERTY(bool repeatButton READ repeatButton WRITE setRepeatButton NOTIFY changed)
  // Where F12 saves its pictures, as a native path; "" is Pictures\kleulir. Takes a
  // path or a file: URL (what a folder dialog gives).
  Q_PROPERTY(QString screenshotFolder READ screenshotFolder WRITE setScreenshotFolder NOTIFY changed)
  // Closing the window hides it to the tray instead of quitting.
  Q_PROPERTY(bool closeToTray READ closeToTray WRITE setCloseToTray NOTIFY changed)
  // Start with Windows, hidden in the tray (an entry under the user's Run key that
  // launches kleulir with --hidden). Launched any other way, the window opens.
  Q_PROPERTY(bool startWithWindows READ startWithWindows WRITE setStartWithWindows NOTIFY changed)
  // For Settings → About: kleulir's version (CMake's project version) and the Qt it runs on.
  Q_PROPERTY(QString version READ version CONSTANT)
  Q_PROPERTY(QString qtVersion READ qtVersion CONSTANT)
  // What a package puts next to kleulir.exe, as file: URLs: the GPL text (LICENSE) and
  // the folder of third-party licences (licenses). "" when it is not there, as in a
  // build tree.
  Q_PROPERTY(QString licenceUrl READ licenceUrl CONSTANT)
  Q_PROPERTY(QString thirdPartyUrl READ thirdPartyUrl CONSTANT)

 public:
  explicit App(QObject* parent = nullptr);

  // Call first of all: kleulir restarting itself (restart()) starts the next one while
  // it is still running, and the next one waits here until it has gone.
  static void waitForPrevious(int argc, char* argv[]);
  // Call before QGuiApplication is created.
  static void applyScale();
  // Call right after QGuiApplication is created.
  static void applyFont();
  // Call right after QGuiApplication is created.
  static void applyWheel();

  // Only one kleulir runs per user. Returns true when another one is already
  // running: it has been asked to show its window, and this process should exit.
  // Otherwise this process becomes the one that listens for later launches.
  static bool handOverToRunningInstance();

  double uiScale() const;
  void setUiScale(double scale);
  QString fontFamily() const;
  void setFontFamily(const QString& family);
  QStringList fontFamilies() const;
  bool restartRequired() const;
  int wheelLines() const;
  void setWheelLines(int lines);
  int systemWheelLines() const;
  int artistColumnWidth() const;
  void setArtistColumnWidth(int pixels);
  double albumSize() const;
  void setAlbumSize(double size);
  QString queueCover() const;
  void setQueueCover(const QString& source);
  bool skipButtons() const;
  void setSkipButtons(bool shown);
  bool repeatButton() const;
  void setRepeatButton(bool shown);
  QString screenshotFolder() const;
  void setScreenshotFolder(const QString& folder);
  bool closeToTray() const;
  void setCloseToTray(bool on);
  bool startWithWindows() const;
  void setStartWithWindows(bool on);
  QString version() const;
  QString qtVersion() const;
  QString licenceUrl() const;
  QString thirdPartyUrl() const;

  Q_INVOKABLE void restart();
  // Puts `text` on the clipboard.
  Q_INVOKABLE void copyText(const QString& text) const;
  // Saves what `window` shows (no frame) as a PNG named by the date and time, in
  // screenshotFolder. When that cannot be written (Windows' controlled folder access
  // keeps unknown programs out of Pictures), in Pictures\kleulir, and failing that in
  // kleulir's data folder. Returns the file's path, or "" when it could not be saved.
  Q_INVOKABLE QString saveScreenshot(QQuickWindow* window) const;

  // Small state files under %LOCALAPPDATA% (the play queue). `name` is a plain
  // word; the text is whatever the caller wants back. From any thread.
  static QString loadState(const QString& name);
  static void saveState(const QString& name, const QString& text);

  // This run only takes a picture of the window and exits (KLEULIR_SCREENSHOT, see
  // main.cpp): a test, which must leave the everyday state as it was.
  static bool screenshotRun();

 signals:
  void changed();
  // kleulir was launched again: show the window that is already there.
  void activationRequested();
};
