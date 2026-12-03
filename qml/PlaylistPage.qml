import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// One playlist: its songs, with rename and delete.
Item {
    id: root
    property var playlist          // starts as the summary from the list
    property bool renaming: false
    property string loadError: ""

    readonly property var tracks: playlist && playlist.tracks ? playlist.tracks : []
    readonly property int totalSeconds: tracks.reduce((s, t) => s + t.duration, 0)

    function request() {
        if (playlist)
            Library.loadPlaylist(playlist.id)
    }
    Component.onCompleted: request()

    Connections {
        target: Library
        function onPlaylistLoaded(id, loaded) {
            if (!root.playlist || id !== root.playlist.id)
                return
            // A failed load leaves what the page shows.
            root.loadError = loaded.error || ""
            if (!loaded.error)
                root.playlist = loaded
        }
        function onPlaylistChanged(id) {
            if (root.playlist && id === root.playlist.id)
                root.request()
        }
        function onPlaylistDeleted(id) {
            if (root.playlist && id === root.playlist.id)
                Nav.openPage("playlists")
        }
    }

    TrackList {
        id: list
        anchors.fill: parent
        anchors.leftMargin: 24
        anchors.rightMargin: 12
        tracks: root.tracks
        showAlbum: true
        playlistId: root.playlist ? root.playlist.id : ""

        // The heading stays put; the songs scroll beneath it.
        headerPositioning: ListView.OverlayHeader

        header: Rectangle {
            z: 3  // above the rows and the section headings
            color: Theme.panel
            width: list.width - list.sideMargin
            height: headerLayout.implicitHeight + 36

            ColumnLayout {
                id: headerLayout
                y: 24
                width: parent.width
                spacing: 6

                Kicker {
                    text: "PLAYLIST"
                }
                CopyText {
                    visible: !root.renaming
                    Layout.fillWidth: true
                    text: root.playlist ? root.playlist.name : ""
                    font.pixelSize: Theme.fontHeadline
                    font.weight: Font.Bold
                }
                TextField {
                    id: nameField
                    visible: root.renaming
                    Layout.preferredWidth: 420
                    implicitHeight: 40
                    leftPadding: 10
                    color: Theme.text
                    font.pixelSize: 20
                    selectByMouse: true
                    onAccepted: {
                        Library.renamePlaylist(root.playlist.id, text)
                        root.renaming = false
                    }
                    Keys.onEscapePressed: root.renaming = false
                    background: Rectangle {
                        color: Theme.raised
                        border.color: Theme.accent
                    }
                }
                Text {
                    text: root.loadError.length > 0 ? root.loadError
                          : root.playlist && root.playlist.tracks
                          ? root.tracks.length + " tracks · " + Theme.time(root.totalSeconds)
                          : "Loading…"
                    color: root.loadError.length > 0 ? Theme.estimated : Theme.textDim
                    font.pixelSize: Theme.fontBody
                }

                // On more rows where the window is narrow.
                Flow {
                    Layout.fillWidth: true
                    spacing: Theme.gap
                    Layout.topMargin: 10

                    // Held down, all three take the tracks in a random order.
                    PlayButton {
                        enabled: root.tracks.length > 0
                        holdToShuffle: true
                        onActivated: shuffled => Player.playAll(root.tracks, null, shuffled)
                    }
                    OutlineButton {
                        glyph: "playNext"
                        text: "Play next"
                        enabled: root.tracks.length > 0
                        holdToShuffle: true
                        onActivated: shuffled => Player.playNextAll(root.tracks, null, shuffled)
                    }
                    OutlineButton {
                        glyph: "add"
                        text: "Add to queue"
                        enabled: root.tracks.length > 0
                        holdToShuffle: true
                        onActivated: shuffled => Player.enqueueAll(root.tracks, null, shuffled)
                    }
                    IconButton {
                        text: root.renaming ? "Cancel" : "Rename"
                        onClicked: {
                            root.renaming = !root.renaming
                            if (root.renaming) {
                                nameField.text = root.playlist.name
                                nameField.forceActiveFocus()
                                nameField.selectAll()
                            }
                        }
                    }
                    IconButton {
                        visible: Session.share
                        text: "Share"
                        tip: "Create a link anyone can play this playlist with"
                        enabled: root.tracks.length > 0
                        onClicked: Server.createShare([root.playlist.id], root.playlist.name)
                    }
                    // Two clicks, so a playlist is not lost to a slip.
                    IconButton {
                        id: deleteButton
                        property bool armed: false
                        text: armed ? "Click again to delete" : "Delete"
                        onClicked: {
                            if (armed)
                                Library.deletePlaylist(root.playlist.id)
                            else
                                armed = true
                        }
                        onHoveredChanged: if (!hovered) armed = false
                    }
                }
            }
        }
    }

    // Tracks dragged here (from the queue) go into this playlist.
    DropArea {
        id: dropHere
        anchors.fill: parent
        enabled: root.playlist !== undefined && root.playlist !== null
        keys: ["kleulir/tracks"]
        onDropped: dropped => {
            Library.addToPlaylist(root.playlist.id, dropped.source.trackIds)
            dropped.accept()
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: dropHere.containsDrag
        color: Qt.rgba(1, 1, 1, 0.04)
        border.color: Theme.accent
        border.width: 2
    }
}
