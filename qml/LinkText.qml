import QtQuick
import Kleulir

// A name that opens its page: dim until hovered, then lit and underlined, with a hand
// cursor. Only the letters take the click, not the empty width after them. With
// `linked` off it is plain text (nothing known to go to).
Text {
    id: root
    property bool linked: true
    readonly property bool hovered: area.containsMouse
    signal clicked()

    color: hovered ? Theme.text : Theme.textDim
    font.underline: hovered
    elide: Text.ElideRight

    MouseArea {
        id: area
        width: Math.min(root.implicitWidth, root.width)
        height: root.height
        enabled: root.linked && root.text.length > 0
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
