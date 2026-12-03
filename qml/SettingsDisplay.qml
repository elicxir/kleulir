import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// Settings → Display: the size of everything, album covers, the columns and covers of
// track lists, the font and the mouse wheel.
SettingsSection {
    title: "Display"

    Hint { text: "Size of everything in the window, on top of Windows' own display scaling." }

    Segmented {
        segmentWidth: 64
        options: [0.8, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75].map(s => ({ key: String(s), label: Math.round(s * 100) + "%" }))
        current: String(Math.round(App.uiScale * 100) / 100)
        onPicked: key => App.uiScale = Number(key)
    }

    SettingRow {
        Layout.topMargin: 6
        label: "Album covers"
        note: "In grids and rows of albums. Applies at once, without a restart."
        Segmented {
            options: [{ key: "0.75", label: "Small" }, { key: "1", label: "Normal" },
                      { key: "1.25", label: "Large" }, { key: "1.5", label: "Larger" }]
            current: String(Math.round(App.albumSize * 100) / 100)
            onPicked: key => App.albumSize = Number(key)
        }
    }

    SettingRow {
        Layout.topMargin: 6
        label: "Artist column"
        note: "In track lists; the title takes the rest. Narrow windows give it less."
        Segmented {
            options: [{ key: "110", label: "Narrow" }, { key: "170", label: "Normal" },
                      { key: "240", label: "Wide" }, { key: "320", label: "Wider" }]
            current: String(App.artistColumnWidth)
            onPicked: key => App.artistColumnWidth = Number(key)
        }
    }

    SettingRow {
        Layout.topMargin: 6
        label: "Track covers"
        note: "The album a track shows with in the queue, the player, picks and track lists. Main album: the first virtual album it is on, else its file's. Applies to tracks queued from now on."
        Segmented {
            options: [{ key: "played", label: "Album played from" }, { key: "main", label: "Main album" },
                      { key: "own", label: "File's album" }]
            current: App.queueCover
            onPicked: key => App.queueCover = key
        }
    }

    RowLayout {
        spacing: Theme.gap
        Layout.topMargin: 6

        SettingLabel {
            text: "Font"
            Layout.rightMargin: 8
        }
        Dropdown {
            model: ["System default"].concat(App.fontFamilies)
            currentIndex: Math.max(0, model.indexOf(App.fontFamily))
            onActivated: index => App.fontFamily = index === 0 ? "" : model[index]
            // Each font's name in that font.
            familyOf: index => index > 0 ? model[index] : Qt.application.font.family
        }
    }

    SettingRow {
        Layout.topMargin: 6
        label: "Mouse wheel"
        note: "Lines a list moves for each notch of the wheel."
        Segmented {
            options: [{ key: "0", label: "Windows (" + App.systemWheelLines + ")" },
                      { key: "1", label: "1" }, { key: "2", label: "2" }, { key: "3", label: "3" },
                      { key: "5", label: "5" }, { key: "8", label: "8" }, { key: "12", label: "12" },
                      { key: "20", label: "20" }]
            current: String(App.wheelLines)
            onPicked: key => App.wheelLines = Number(key)
        }
    }

    // Scale and font are read when the app starts.
    RowLayout {
        visible: App.restartRequired
        spacing: 12
        Layout.topMargin: 4
        Text {
            text: "Restart kleulir to apply the new size or font."
            color: Theme.estimated
            font.pixelSize: Theme.fontBody
        }
        OutlineButton {
            implicitHeight: 34
            text: "Restart now"
            onClicked: App.restart()
        }
    }
}
