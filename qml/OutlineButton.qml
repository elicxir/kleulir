import QtQuick
import QtQuick.Controls.Basic
import Kleulir

// A button with a thin border, for what a page offers beside its main action ("Add to
// queue"). `glyph` (a name from Icon.qml) puts an icon before the label.
AbstractButton {
    id: root
    property string glyph: ""

    implicitHeight: 36
    implicitWidth: row.implicitWidth + 32
    hoverEnabled: true
    Accessible.name: text

    background: Rectangle {
        color: root.hovered && root.enabled ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
        border.color: Qt.rgba(1, 1, 1, root.enabled ? 0.28 : 0.12)
    }
    contentItem: Item {
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 6
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.glyph.length > 0
                name: root.glyph
                size: 16
                color: root.enabled ? Theme.text : Theme.textFaint
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.text
                color: root.enabled ? Theme.text : Theme.textFaint
                font.pixelSize: Theme.fontBody
            }
        }
    }
}
