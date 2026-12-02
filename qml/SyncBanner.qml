import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// The strip under the player bar that says where the sound is when it isn't here,
// or that the shared state can't be reached. Hidden while this computer plays and is
// connected. `sync` is the remote control's state (SyncMock.qml for now).
Rectangle {
    id: root
    property var sync: null

    readonly property var active: sync ? sync.active : null
    //   remote   another device plays
    //   lost     another device plays, but has lost its connection
    //   offline  this computer can't reach the server
    readonly property string mode: !sync ? ""
                                   : sync.status !== "connected" ? "offline"
                                   : !sync.remote ? ""
                                   : active.connected ? "remote" : "lost"
    readonly property color ink: mode === "offline" ? Theme.text : mode === "lost" ? "#101010" : Theme.onAccent

    visible: mode !== ""
    implicitHeight: 28
    color: mode === "remote" ? Theme.accent : mode === "lost" ? Theme.estimated : Theme.raised

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.pad
        anchors.rightMargin: Theme.pad
        spacing: Theme.gap

        Item { Layout.fillWidth: true }

        Icon {
            name: root.mode === "offline" ? "warning"
                  : root.mode === "lost" ? "warning" : "device"
            size: 16
            color: root.mode === "offline" ? Theme.estimated : root.ink
        }
        Text {
            text: root.mode === "remote" ? "Playing on " + root.active.name
                  : root.mode === "lost" ? "Lost contact with " + root.active.name + ". Its place in the queue is kept."
                  : root.mode === "offline" ? "Can't reach the server. Playing on here; the queue can't be changed until it's back."
                  : ""
            color: root.ink
            font.pixelSize: Theme.fontSmall
            font.bold: root.mode !== "offline"
        }
        // Take playback over from a device that has gone quiet.
        AbstractButton {
            id: here
            visible: root.mode === "lost"
            implicitHeight: 20
            implicitWidth: hereLabel.implicitWidth + 16
            hoverEnabled: true
            Accessible.name: hereLabel.text
            onClicked: root.sync.transfer(root.sync.thisId)
            background: Rectangle {
                color: here.hovered ? Qt.rgba(0, 0, 0, 0.12) : "transparent"
                border.color: Qt.rgba(0, 0, 0, 0.45)
            }
            contentItem: Text {
                id: hereLabel
                text: "Play here"
                color: root.ink
                font.pixelSize: Theme.fontSmall
                font.bold: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
