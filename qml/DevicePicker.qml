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

        Item {
            visible: root.online
            implicitHeight: Theme.gap
        }
        Rectangle {
            visible: !root.online
            Layout.fillWidth: true
            Layout.topMargin: Theme.gap
            implicitHeight: 1
            color: Theme.line
        }

        // Why playback can't move just now (nothing when all is well).
        RowLayout {
            visible: !root.online
            Layout.fillWidth: true
            Layout.margins: 12
            Layout.leftMargin: Theme.pad
            spacing: Theme.gap
            Rectangle {
                implicitWidth: 7
                implicitHeight: 7
                radius: 3.5
                color: Theme.estimated
            }
            Text {
                Layout.fillWidth: true
                text: !root.sync || root.online ? ""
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
        // A device that is gone can be taken off the list (not the one playing).
        readonly property bool forgettable: root.online && !isSelf && !isActive && !modelData.connected

        Layout.fillWidth: true
        implicitHeight: body.implicitHeight + 16
        hoverEnabled: true
        // Not `enabled: pickable`: that would also turn off the volume slider in the row.
        Accessible.name: modelData.name

        onClicked: {
            if (!pickable)
                return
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
                IconButton {
                    visible: row.forgettable && row.hovered
                    glyph: "close"
                    glyphSize: 16
                    tip: "Forget this device"
                    onClicked: root.sync.forget(row.modelData.id)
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
                BarSlider {
                    id: volume
                    Layout.fillWidth: true
                    implicitHeight: 20
                    from: 0
                    to: 100
                    value: row.modelData.volume
                    onMoved: root.sync.setVolume(Math.round(value))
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
