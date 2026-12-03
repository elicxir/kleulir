import QtQuick
import QtQuick.Controls.Basic
import Kleulir

// A labelled on/off box.
AbstractButton {
    id: root
    checkable: true
    implicitHeight: 28
    implicitWidth: row.implicitWidth
    hoverEnabled: true
    contentItem: Row {
        id: row
        spacing: 10
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 18
            height: 18
            color: root.checked ? Theme.text : "transparent"
            border.color: root.checked ? Theme.text : root.hovered ? Theme.text : Theme.textFaint
            opacity: root.enabled ? 1 : 0.4
            Rectangle {
                visible: root.checked
                anchors.centerIn: parent
                width: 8
                height: 8
                color: Theme.bg
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.enabled ? Theme.text : Theme.textFaint
            font.pixelSize: Theme.fontBody
        }
    }
}
