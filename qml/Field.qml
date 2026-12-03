import QtQuick
import QtQuick.Controls.Basic
import Kleulir

// A one-line box to type in: a filter, a name, a password.
TextField {
    id: root
    implicitWidth: 220
    implicitHeight: 32
    leftPadding: 10
    placeholderTextColor: Theme.textFaint
    color: Theme.text
    font.pixelSize: Theme.fontBody
    selectByMouse: true
    background: Rectangle {
        color: Theme.raised
        border.color: root.activeFocus ? Theme.accent : Theme.line
    }
}
