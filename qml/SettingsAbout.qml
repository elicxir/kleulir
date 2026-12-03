import QtQuick
import QtQuick.Layouts
import Kleulir

// Settings → About: the version, what plays the sound, the licences and the source.
SettingsSection {
    title: "About"

    GridLayout {
        columns: 2
        columnSpacing: 24
        rowSpacing: 6

        SettingLabel { text: "Version" }
        Text {
            text: "kleulir " + App.version
            color: Theme.text
            font.pixelSize: Theme.fontBody
        }

        SettingLabel { text: "Playback" }
        Text {
            text: Audio.backend === "mpv" ? "mpv" : "Windows media player (mpv not found)"
            color: Theme.text
            font.pixelSize: Theme.fontBody
        }

        SettingLabel { text: "Qt" }
        Text {
            text: App.qtVersion
            color: Theme.text
            font.pixelSize: Theme.fontBody
        }
    }

    Hint {
        Layout.topMargin: 4
        text: "Copyright (C) 2026 iselir (elicxir). kleulir is free software under the GNU General Public License, version 3 or later: you may share and change it under its terms. It comes with no warranty."
    }

    RowLayout {
        spacing: Theme.gap
        Layout.topMargin: 4

        OutlineButton {
            implicitHeight: 34
            text: "Licence"
            // The copy next to kleulir.exe, else the GNU site (a build tree has none).
            onClicked: Qt.openUrlExternally(App.licenceUrl.length > 0
                                            ? App.licenceUrl
                                            : "https://www.gnu.org/licenses/gpl-3.0.html")
        }
        OutlineButton {
            visible: App.thirdPartyUrl.length > 0
            implicitHeight: 34
            text: "Third-party licences"
            onClicked: Qt.openUrlExternally(App.thirdPartyUrl)
        }
        OutlineButton {
            implicitHeight: 34
            text: "Source code"
            onClicked: Qt.openUrlExternally("https://github.com/elicxir/kleulir")
        }
    }
}
