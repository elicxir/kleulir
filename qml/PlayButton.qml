import QtQuick
import QtQuick.Controls.Basic
import Kleulir

// The one filled button of a page: plays what the page is about (an album, a playlist).
AbstractButton {
    id: root
    text: "Play"
    implicitHeight: 36
    implicitWidth: row.implicitWidth + 32
    hoverEnabled: true
    Accessible.name: text

    // With `holdToShuffle`, holding it down instead of clicking asks for the same in a
    // random order: `activated` says which (use it instead of clicked).
    property bool holdToShuffle: false
    signal activated(bool shuffled)
    onClicked: {
        if (holdToShuffle && !hold.fired)
            activated(false)
    }

    background: Rectangle {
        color: !root.enabled ? Theme.raised
               : root.down ? Theme.textDim
               : root.hovered ? "#ffffff" : Theme.text
        HoldFill {
            id: hold
            button: root
            active: root.holdToShuffle
            onHeld: root.activated(true)
        }
    }
    contentItem: Item {
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 6
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: hold.holding ? "shuffle" : "play"
                size: 18
                color: root.enabled ? Theme.bg : Theme.textFaint
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.text
                color: root.enabled ? Theme.bg : Theme.textFaint
                font.pixelSize: Theme.fontBody
                font.weight: Font.Bold
            }
        }
    }

    ToolTip.visible: hovered && !pressed && holdToShuffle
    ToolTip.delay: 800
    ToolTip.text: "Hold to shuffle"
}
