import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// The devices of the shared remote control, opened from the player bar: which one
// makes the sound, and a click moves playback to another. `sync` is the remote
// control (SyncLive.qml, or SyncMock.qml in a demo run).
Popup {
    id: root
    required property var sync

    padding: 0
    width: 320
    background: Rectangle {
        color: Theme.raised
        border.color: Theme.line
    }

    // This computer first, then the one playing, then the others; offline ones last.
    readonly property var ordered: {
        if (!sync)
            return []
        const rank = d => d.id === sync.thisId ? 0 : d.id === sync.activeId ? 1 : d.connected ? 2 : 3
        return sync.devices.slice().sort((a, b) => rank(a) - rank(b))
    }
    readonly property bool online: sync !== null && sync.status === "connected"

    contentItem: ColumnLayout {
        spacing: 0

        Text {
            Layout.fillWidth: true
            Layout.margins: Theme.pad
            Layout.bottomMargin: Theme.gap
            text: "Play on"
            color: Theme.text
            font.pixelSize: Theme.fontHeading
            font.bold: true
        }

        Repeater {
            model: root.ordered
            delegate: DeviceRow {}
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: Theme.gap
            implicitHeight: 1
            color: Theme.line
        }

        // Where the shared state comes from, and whether it can be reached.
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 12
            Layout.leftMargin: Theme.pad
            spacing: Theme.gap
            Rectangle {
                implicitWidth: 7
                implicitHeight: 7
                radius: 3.5
                color: root.online ? Theme.accent : Theme.estimated
            }
            Text {
                Layout.fillWidth: true
                text: !root.sync ? ""
                      : root.online ? "Connected to " + root.sync.server
                      : root.sync.status === "unauthorized" ? root.sync.server + " refused this computer's key. Log out and sign in again to share playback."
                      : root.sync.status === "unsupported" ? "This build of kleulir can't share playback."
                      : "Can't reach " + root.sync.server + ". Trying again. Playback can't move until then."
                color: Theme.textDim
                font.pixelSize: Theme.fontSmall
                wrapMode: Text.Wrap
            }
        }
    }

    component DeviceRow: AbstractButton {
        id: row
        required property var modelData
        readonly property bool isSelf: modelData.id === root.sync.thisId
        readonly property bool isActive: modelData.id === root.sync.activeId
        // A transfer needs the server, and a target that is connected to it.
        readonly property bool pickable: root.online && !isActive && modelData.connected
        readonly property bool lost: isActive && !modelData.connected
        // Offline, the other devices' state is not known: all of them look offline.
        readonly property bool reachable: modelData.connected && (root.online || isSelf)

        Layout.fillWidth: true
        implicitHeight: body.implicitHeight + 16
        hoverEnabled: true
        enabled: pickable
        Accessible.name: modelData.name

        onClicked: {
            root.sync.transfer(modelData.id)
            root.close()
        }

        background: Rectangle {
            color: row.hovered && row.pickable ? Theme.hover : "transparent"
        }

        contentItem: ColumnLayout {
            id: body
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Theme.pad
                Layout.rightMargin: Theme.pad
                spacing: 12

                Icon {
                    name: (row.modelData.client || "").startsWith("kleulir") ? "computer" : "device"
                    size: 24
                    color: row.lost ? Theme.estimated
                           : row.isActive ? Theme.accent
                           : row.reachable ? Theme.text : Theme.textFaint
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        text: row.isSelf ? "This computer" : row.modelData.name
                        color: row.lost ? Theme.estimated
                               : row.isActive ? Theme.accent
                               : row.reachable ? Theme.text : Theme.textFaint
                        font.pixelSize: Theme.fontBody
                        font.bold: row.isActive
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: row.lost ? "Lost contact. Playback stays here until it's back."
                              : row.isActive ? (root.sync.playing ? "Playing" : "Paused")
                              : row.isSelf ? row.modelData.name
                              : !root.online && !row.isSelf ? "Unknown while offline"
                              : !row.modelData.connected ? "Offline"
                              : row.modelData.client
                        color: row.lost ? Theme.estimated : Theme.textDim
                        font.pixelSize: Theme.fontSmall
                        wrapMode: Text.Wrap
                    }
                }
                Icon {
                    visible: row.isActive && !row.lost && root.sync.playing
                    name: "bars"
                    size: 16
                    color: Theme.accent
                }
            }

            // The playing device's volume, from whichever device this is.
            RowLayout {
                visible: row.isActive && !row.lost
                Layout.fillWidth: true
                Layout.leftMargin: Theme.pad + 36
                Layout.rightMargin: Theme.pad
                spacing: Theme.gap
                Icon {
                    name: row.modelData.volume === 0 ? "mute" : "volume"
                    size: 16
                    color: Theme.textDim
                }
                Slider {
                    id: volume
                    Layout.fillWidth: true
                    implicitHeight: 20
                    from: 0
                    to: 100
                    value: row.modelData.volume
                    onMoved: root.sync.setVolume(Math.round(value))
                    background: Rectangle {
                        x: volume.leftPadding
                        y: volume.topPadding + volume.availableHeight / 2 - height / 2
                        width: volume.availableWidth
                        height: 3
                        color: Theme.hover
                        Rectangle {
                            width: volume.visualPosition * parent.width
                            height: parent.height
                            color: volume.hovered || volume.pressed ? Theme.text : Theme.textDim
                        }
                    }
                    handle: Rectangle {
                        x: volume.leftPadding + volume.visualPosition * (volume.availableWidth - width)
                        y: volume.topPadding + volume.availableHeight / 2 - height / 2
                        width: 3
                        height: 13
                        color: Theme.text
                        visible: volume.hovered || volume.pressed
                    }
                }
                Text {
                    text: row.modelData.volume
                    color: Theme.textDim
                    font.pixelSize: Theme.fontSmall
                    font.features: { "tnum": 1 }
                    Layout.preferredWidth: 22
                    horizontalAlignment: Text.AlignRight
                }
            }
        }
    }
}
