import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// The strip over the player bar that says where the sound is when it isn't here,
// or that the shared state can't be reached. Hidden while this computer plays and is
// connected. `sync` is the remote control (SyncLive.qml, or SyncMock.qml in a demo).
Rectangle {
    id: root
    property var sync: null

    readonly property var active: sync ? sync.active : null
    // Trying to connect for a while, not just the moment it takes at start-up.
    property bool unreachable: false
    Timer {
        running: root.sync !== null && root.sync.status === "connecting"
        interval: 4000
        // A new spell of trying starts the wait again. (A Timer that has fired stops
        // too, so this can't be done on stopping.)
        onRunningChanged: if (running) root.unreachable = false
        onTriggered: root.unreachable = true
    }

    //   remote   another device plays
    //   lost     another device plays, but has lost its connection
    //   offline  this computer can't reach the server
    //   refused  the server refused this device's key; it does not try again
    readonly property string mode: !sync ? ""
                                   : sync.status === "unauthorized" ? "refused"
                                   : sync.status !== "connected" ? (unreachable ? "offline" : "")
                                   : !sync.remote || !active ? ""
                                   : active.connected ? "remote" : "lost"
    readonly property bool warning: mode === "offline" || mode === "refused"
    readonly property color ink: warning ? Theme.text : mode === "lost" ? "#101010" : Theme.onAccent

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
            name: root.mode === "remote" ? "device" : "warning"
            size: 16
            color: root.warning ? Theme.estimated : root.ink
        }
        Text {
            text: root.mode === "remote" ? "Playing on " + root.active.name
                  : root.mode === "lost" ? "Lost contact with " + root.active.name + ". Its place in the queue is kept."
                  : root.mode === "offline"
                    ? (root.sync.remote && root.active ? "Can't reach " + root.sync.server + ", so " + root.active.name + " can't be controlled until it's back."
                                        : "Can't reach " + root.sync.server + ". Playing on here; the queue can't be changed until it's back.")
                  : root.mode === "refused" ? root.sync.server + " refused this computer's key, so playback isn't shared. Log out and sign in again."
                  : ""
            color: root.ink
            font.pixelSize: Theme.fontSmall
            font.bold: !root.warning
        }
        // Take playback over from the device that plays (or has gone quiet).
        AbstractButton {
            id: here
            visible: root.mode === "remote" || root.mode === "lost"
            implicitHeight: 20
            implicitWidth: hereLabel.implicitWidth + 16
            hoverEnabled: true
            Accessible.name: hereLabel.text
            onClicked: root.sync.transfer(root.sync.thisId)
            background: Rectangle {
                color: here.hovered ? Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.14) : "transparent"
                border.color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, 0.5)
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
