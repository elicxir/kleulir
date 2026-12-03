import QtQuick
import QtQuick.Layouts
import Kleulir

// One setting on a line: its name, its control (what goes inside), and a note on what
// it does, which wraps where the window is narrow.
RowLayout {
    id: root
    property string label: ""
    property string note: ""
    default property alias content: slot.data

    spacing: Theme.gap

    SettingLabel {
        text: root.label
    }
    RowLayout {
        id: slot
        spacing: Theme.gap
    }
    Text {
        visible: root.note.length > 0
        Layout.fillWidth: true
        text: root.note
        color: Theme.textFaint
        font.pixelSize: Theme.fontSmall
        wrapMode: Text.WordWrap
    }
}
