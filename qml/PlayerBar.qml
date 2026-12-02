import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

Rectangle {
    id: root
    property bool queueOpen: true
    signal toggleQueue()
    // The shared remote control's state; null without one (SyncMock.qml for now).
    property var sync: null
    // Another device makes the sound: the controls act on it.
    readonly property bool remote: sync !== null && sync.remote
    readonly property string remoteName: remote ? sync.active.name : ""

    color: Theme.panel
    implicitHeight: 84

    readonly property bool starred: {
        Library.starRevision
        return Player.current ? Library.isStarred(Player.current.trackId) : false
    }
    readonly property int sideWidth: 300   // equal sides keep the transport centred

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.pad
        anchors.rightMargin: Theme.pad
        spacing: Theme.pad

        // Now playing
        RowLayout {
            Layout.preferredWidth: root.sideWidth
            Layout.maximumWidth: root.sideWidth
            spacing: 12

            Cover {
                Layout.preferredWidth: 52
                Layout.preferredHeight: 52
                title: Player.current ? Player.current.album : ""
                art: Player.current ? Player.current.coverArt : ""
                visible: Player.current !== null
                shadow: true
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Text {
                    Layout.fillWidth: true
                    text: Player.current ? Player.current.title
                          : !Audio.available ? Audio.problem : "Nothing playing"
                    color: Player.current ? Theme.text : !Audio.available ? Theme.estimated : Theme.textFaint
                    wrapMode: Player.current ? Text.NoWrap : Text.Wrap
                    maximumLineCount: 2
                    font.pixelSize: 14
                    font.underline: titleHover.hovered && Player.current !== null
                    elide: Text.ElideRight
                    // Click: the playing track's details.
                    HoverHandler {
                        id: titleHover
                        enabled: Player.current !== null
                        cursorShape: Qt.PointingHandCursor
                    }
                    TapHandler {
                        enabled: Player.current !== null
                        onTapped: Nav.openSong(Player.current.trackId, Player.current.title)
                    }
                }
                RowLayout {
                    id: byline
                    Layout.fillWidth: true
                    visible: Player.current !== null
                    spacing: 0
                    // Click: the playing track's artist.
                    LinkText {
                        Layout.maximumWidth: 200
                        text: Player.current ? Player.current.artist : ""
                        linked: Player.current !== null && !!Player.current.artistId
                        font.pixelSize: Theme.fontSmall
                        onClicked: Nav.openArtist(Player.current.artistId, Player.current.artistName)
                    }
                    Text {
                        visible: Player.current !== null && Player.current.album.length > 0
                        text: " · "
                        color: Theme.textDim
                        font.pixelSize: Theme.fontSmall
                    }
                    // Click: the playing track's album.
                    LinkText {
                        Layout.fillWidth: true
                        text: Player.current ? Player.current.album : ""
                        linked: Player.current !== null && !!Player.current.albumId
                        font.pixelSize: Theme.fontSmall
                        onClicked: Nav.openAlbumId(Player.current.albumId, Player.current.album)
                    }
                }
                // Another of the user's devices makes the sound; this one is its remote.
                // Click: play here instead.
                LinkText {
                    Layout.fillWidth: true
                    visible: Playback.activeDeviceName.length > 0
                    text: "Playing on " + Playback.activeDeviceName + " · play here"
                    linked: true
                    font.pixelSize: Theme.fontSmall
                    onClicked: Playback.playHere()
                }
            }
            IconButton {
                visible: Player.current !== null
                glyph: root.starred ? "heart" : "heartOutline"
                glyphSize: 18
                active: root.starred
                tip: root.starred ? "Remove from Starred" : "Add to Starred"
                onClicked: Library.setStarred([Player.current.trackId], !root.starred)
            }
        }

        // Transport and seek
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12

                IconButton {
                    glyph: "previous"
                    tip: "Previous"
                    enabled: Player.current !== null
                    onClicked: Player.previous()
                }
                AbstractButton {
                    id: playButton
                    implicitWidth: 38
                    implicitHeight: 38
                    hoverEnabled: true
                    enabled: Player.current !== null
                    Accessible.name: Player.playing ? "Pause" : "Play"
                    onClicked: Player.toggle()
                    background: Rectangle {
                        radius: width / 2   // the one round control in the UI
                        color: !playButton.enabled ? Theme.raised
                               : playButton.down ? Theme.textDim
                               : playButton.hovered ? "#ffffff" : Theme.text
                    }
                    contentItem: Item {
                        Icon {
                            anchors.centerIn: parent
                            // The play triangle looks off-centre unless nudged right.
                            anchors.horizontalCenterOffset: Player.playing ? 0 : 1
                            name: Player.playing ? "pause" : "play"
                            size: 20
                            color: playButton.enabled ? Theme.bg : Theme.textFaint
                        }
                    }
                }
                IconButton {
                    glyph: "next"
                    tip: "Next"
                    enabled: Player.current !== null
                    onClicked: Player.next()
                }
                IconButton {
                    glyph: Player.repeat === "one" ? "repeatOne" : "repeat"
                    glyphSize: 16
                    // Repeat is the playing device's own setting; the server keeps none.
                    enabled: !root.remote
                    tip: root.remote ? "Repeat is set on " + root.remoteName
                         : Player.repeat === "all" ? "Repeat: queue" : Player.repeat === "one" ? "Repeat: track" : "Repeat: off"
                    active: Player.repeat !== "off"
                    marked: Player.repeat !== "off"
                    onClicked: Player.cycleRepeat()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.maximumWidth: 640
                Layout.alignment: Qt.AlignHCenter
                spacing: Theme.gap

                Text {
                    Layout.preferredWidth: 40
                    text: Theme.time(seek.pressed ? seek.value : Player.position)
                    color: Theme.textDim
                    font.pixelSize: Theme.fontSmall
                    font.features: { "tnum": 1 }
                    horizontalAlignment: Text.AlignRight
                }
                Slider {
                    id: seek
                    Layout.fillWidth: true
                    implicitHeight: 20
                    enabled: Player.current !== null
                    from: 0
                    to: Math.max(1, Player.duration)
                    // While dragging, the handle follows the pointer, not the clock.
                    Binding on value {
                        value: Player.position
                        when: !seek.pressed
                    }
                    onPressedChanged: if (!pressed) Player.seek(value)

                    background: Rectangle {
                        x: seek.leftPadding
                        y: seek.topPadding + seek.availableHeight / 2 - height / 2
                        width: seek.availableWidth
                        height: 3
                        color: Theme.hover
                        Rectangle {
                            width: seek.visualPosition * parent.width
                            height: parent.height
                            color: seek.enabled ? Theme.text : Theme.textFaint
                        }
                    }
                    handle: Rectangle {
                        x: seek.leftPadding + seek.visualPosition * (seek.availableWidth - width)
                        y: seek.topPadding + seek.availableHeight / 2 - height / 2
                        width: 3
                        height: 13
                        color: Theme.text
                        visible: seek.enabled && (seek.hovered || seek.pressed)
                    }
                }
                Text {
                    Layout.preferredWidth: 40
                    text: Theme.time(Player.duration)
                    color: Theme.textDim
                    font.pixelSize: Theme.fontSmall
                    font.features: { "tnum": 1 }
                }
            }
        }

        // Volume, device, queue
        RowLayout {
            Layout.preferredWidth: root.sideWidth
            Layout.maximumWidth: root.sideWidth
            spacing: 4

            Item { Layout.fillWidth: true }

            IconButton {
                glyph: Player.muted || Player.volume === 0 ? "mute" : "volume"
                tip: root.remote ? "Volume on " + root.remoteName : Player.muted ? "Unmute" : "Mute"
                onClicked: Player.setMuted(!Player.muted)
            }
            Slider {
                id: volume
                Layout.preferredWidth: 96
                implicitHeight: 20
                from: 0
                to: 1
                // While remote, the playing device's volume.
                value: root.remote ? root.sync.active.volume / 100 : Player.volume
                onMoved: {
                    if (root.remote) {
                        root.sync.setVolume(Math.round(value * 100))
                        return
                    }
                    Player.setVolume(value)
                    if (Player.muted)
                        Player.setMuted(false)
                }
                ToolTip.visible: root.remote && hovered
                ToolTip.delay: 600
                ToolTip.text: "Volume on " + root.remoteName
                background: Rectangle {
                    x: volume.leftPadding
                    y: volume.topPadding + volume.availableHeight / 2 - height / 2
                    width: volume.availableWidth
                    height: 3
                    color: Theme.hover
                    Rectangle {
                        width: volume.visualPosition * parent.width
                        height: parent.height
                        color: Player.muted ? Theme.textFaint
                               : volume.hovered || volume.pressed ? Theme.text : Theme.textDim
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
            IconButton {
                id: devicesButton
                Layout.leftMargin: 4
                visible: root.sync !== null
                glyph: "devices"
                tip: root.remote ? "Playing on " + root.remoteName : "Play on another device"
                active: picker.opened
                marked: root.remote
                onClicked: picker.opened ? picker.close() : picker.open()

                DevicePicker {
                    id: picker
                    sync: root.sync
                    // Above the button, its right edge on the button's.
                    x: devicesButton.width - width
                    y: -height - 8
                }
                // `--demo-sync=<scene>,open`: shown at start, for a screenshot.
                Timer {
                    interval: 600
                    running: root.sync !== null && root.sync.openAtStart
                    onTriggered: picker.open()
                }
            }
            IconButton {
                Layout.leftMargin: devicesButton.visible ? 0 : 4
                glyph: "queue"
                tip: root.queueOpen ? "Hide queue" : "Show queue"
                active: root.queueOpen
                onClicked: root.toggleQueue()
            }
        }
    }
}
