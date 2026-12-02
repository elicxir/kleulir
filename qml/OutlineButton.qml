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

    // With `holdToShuffle`, holding it down instead of clicking asks for the same in a
    // random order: `activated` says which (use it instead of clicked).
    property bool holdToShuffle: false
    signal activated(bool shuffled)
    onClicked: {
        if (holdToShuffle && !hold.fired)
            activated(false)
    }

    background: Rectangle {
        color: root.hovered && root.enabled ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
        border.color: Qt.rgba(1, 1, 1, root.enabled ? 0.28 : 0.12)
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
                visible: root.glyph.length > 0 || hold.holding
                name: hold.holding ? "shuffle" : root.glyph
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

    ToolTip.visible: hovered && !pressed && holdToShuffle
    ToolTip.delay: 800
    ToolTip.text: "Hold to shuffle"
}
