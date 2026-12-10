import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Qt.labs.platform as Platform
import Kleulir

// The settings, a section after another. The longer sections are files of their own
// (SettingsDisplay.qml, ...).
Flickable {
    id: root
    contentWidth: width
    contentHeight: body.implicitHeight + 40
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}

    component Divider: Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: Theme.line
    }

    // The users and the server's settings are an administrator's, on an eos server:
    // read when the page opens, and again when the account becomes one.
    readonly property bool manages: Session.state === Session.Ready && Session.admin && Session.eosFeatures
    function readServer() {
        if (manages) {
            Server.refreshUsers()
            Server.refreshSettings()
        }
    }
    onManagesChanged: readServer()
    Component.onCompleted: readServer()

    ColumnLayout {
        id: body
        x: 24
        y: 20
        width: Math.min(root.width - 48, 760)
        spacing: 20

        Text {
            text: "Settings"
            color: Theme.text
            font.pixelSize: Theme.fontTitle
            font.weight: Font.Bold
        }

        SettingsDisplay {}

        Divider {}

        SettingsPlayback {}

        Divider {}

        SettingsSection {
            title: "Player bar"
            spacing: 8

            Hint { text: "Buttons next to Play. Hiding the repeat button turns repeat off as well." }

            Toggle {
                Layout.topMargin: 4
                text: "10 seconds back and forward"
                checked: App.skipButtons
                onToggled: App.skipButtons = checked
            }
            Toggle {
                text: "Repeat"
                checked: App.repeatButton
                onToggled: {
                    App.repeatButton = checked
                    // A repeat that cannot be seen or switched off would only puzzle.
                    if (!checked)
                        Playback.setRepeat("off")
                }
            }
        }

        Divider {}

        SettingsAccent {}

        Divider {}

        SettingsSection {
            title: "Library"
            spacing: 8

            Hint { text: "Albums, artists and playlists are read from the server when kleulir starts. Read them again after something changed there." }

            RowLayout {
                spacing: Theme.gap
                Layout.topMargin: 4
                OutlineButton {
                    implicitHeight: 34
                    text: "Refresh"
                    enabled: !Library.loading
                    onClicked: Library.refreshAll()
                }
                Text {
                    text: Library.loading ? "Reading…"
                          : Library.error.length > 0 ? Library.error
                          : Library.albums.length + " albums"
                    color: Library.error.length > 0 ? Theme.estimated : Theme.textFaint
                    font.pixelSize: Theme.fontSmall
                }
            }

            // eos: links a rule or a language model worked out, not yet confirmed.
            Toggle {
                visible: Session.eosFeatures
                Layout.topMargin: 8
                text: "Show links the server only estimated"
                checked: Library.includeEstimated
                onToggled: Library.includeEstimated = checked
            }
            Hint {
                visible: Session.eosFeatures
                text: "Arrangements, compositions and works that a rule or a language model suggested and nobody has confirmed yet. A track's details mark them in amber, and the related graph draws them dashed. Turned off, kleulir leaves them out everywhere."
            }
        }

        Divider {}

        SettingsSection {
            title: "System tray"
            spacing: 8

            Hint { text: "Keeps kleulir running, and the music playing, without a window on the taskbar." }

            Toggle {
                Layout.topMargin: 4
                text: "Closing the window hides kleulir in the tray"
                checked: App.closeToTray
                onToggled: App.closeToTray = checked
            }
            Toggle {
                text: "Start kleulir with Windows" + (App.closeToTray ? ", hidden in the tray" : "")
                checked: App.startWithWindows
                onToggled: App.startWithWindows = checked
            }
        }

        Divider {}

        SettingsSection {
            title: "Screenshots"
            spacing: 8

            Hint { text: "F12 saves the window as a picture in this folder. When kleulir can't write there (Windows' controlled folder access can keep it out), the picture goes elsewhere and the message says where." }

            RowLayout {
                Layout.topMargin: 4
                Layout.fillWidth: true
                spacing: Theme.gap
                Text {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    text: App.screenshotFolder.length > 0 ? App.screenshotFolder : "Pictures\\kleulir"
                    color: Theme.text
                    font.pixelSize: Theme.fontBody
                    elide: Text.ElideMiddle
                }
                OutlineButton {
                    implicitHeight: 34
                    text: "Choose…"
                    onClicked: {
                        folderDialog.currentFolder = App.screenshotFolder.length > 0
                            ? "file:///" + App.screenshotFolder.replace(/\\/g, "/")
                            : Platform.StandardPaths.writableLocation(Platform.StandardPaths.PicturesLocation)
                        folderDialog.open()
                    }
                }
                OutlineButton {
                    visible: App.screenshotFolder.length > 0
                    implicitHeight: 34
                    text: "Default"
                    onClicked: App.screenshotFolder = ""
                }
            }

            Platform.FolderDialog {
                id: folderDialog
                title: "Folder for screenshots"
                onAccepted: App.screenshotFolder = folder.toString()
            }
        }

        Divider {}

        SettingsAccount {}

        Divider { visible: root.manages }

        SettingsUsers { visible: root.manages }

        Divider { visible: root.manages }

        // For an administrator.
        SettingsSection {
            visible: root.manages
            title: "Server"
            spacing: 8

            Toggle {
                id: shareToggle
                text: "Share links"
                enabled: Server.settingsKnown
                checked: Server.shareEnabled
                onClicked: Server.setShareEnabled(checked)
                // The click took the switch over; the server's answer has the last word.
                Connections {
                    target: Server
                    function onSettingsChanged() { shareToggle.checked = Server.shareEnabled }
                }
            }
            Hint { text: "With share links on, anyone signed in can make a link to tracks, an album or a playlist, and whoever has the link can play them in a browser without an account. Off, the links stop working but are not deleted." }
            Hint {
                visible: Server.settingsKnown && Server.shareEnabled
                text: Server.sharePublicUrl.length > 0
                      ? "Links start with " + Server.sharePublicUrl + "."
                      : "The server has no public address of its own (share.public_url in its config file), so a link starts with the address kleulir reaches it at. That may open only inside your network."
            }
        }

        Divider {}

        SettingsAbout {}
    }
}
