import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// Everything the user has starred: albums in a row, then songs.
Item {
    id: root

    property var albums: []
    property var songs: []
    property bool loaded: false
    property string error: ""

    Component.onCompleted: Library.loadStarred()

    Connections {
        target: Library
        function onStarredLoaded(result) {
            root.albums = result.albums || []
            root.songs = result.songs || []
            root.error = result.error || ""
            root.loaded = true
        }
        // A star was saved on the server: load the list again (not sooner, or it could
        // still be the old one), once for a burst of clicks.
        function onStarsSaved() { reload.restart() }
    }
    Timer {
        id: reload
        interval: 300
        onTriggered: Library.loadStarred()
    }

    readonly property bool empty: albums.length === 0 && songs.length === 0

    Text {
        anchors.centerIn: parent
        visible: root.empty
        text: root.error.length > 0 ? root.error
              : root.loaded ? "Nothing starred yet. Use the star on a track or an album." : "Loading…"
        color: root.error.length > 0 ? Theme.estimated : Theme.textFaint
        font.pixelSize: 14
    }

    TrackList {
        id: list
        anchors.fill: parent
        anchors.leftMargin: 24
        anchors.rightMargin: 12
        tracks: root.songs
        showAlbum: true

        // The heading stays put; the songs scroll beneath it.
        headerPositioning: ListView.OverlayHeader

        header: Rectangle {
            z: 3  // above the rows and the section headings
            color: Theme.panel
            width: list.width - list.sideMargin
            height: headerLayout.implicitHeight + 28

            ColumnLayout {
                id: headerLayout
                y: 20
                width: parent.width
                spacing: 14

                RowLayout {
                    spacing: 10
                    Text {
                        text: "Starred"
                        color: Theme.text
                        font.pixelSize: Theme.fontTitle
                        font.weight: Font.Bold
                    }
                    Text {
                        visible: !root.empty
                        text: root.songs.length + " tracks · " + root.albums.length + " albums"
                        color: Theme.textFaint
                        font.pixelSize: Theme.fontBody
                        Layout.alignment: Qt.AlignBaseline
                    }
                }

                Heading {
                    visible: root.albums.length > 0
                    text: "Albums"
                }
                AlbumRow {
                    visible: root.albums.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 196
                    albums: root.albums
                }

                RowLayout {
                    visible: root.songs.length > 0
                    spacing: 12
                    Heading {
                        text: "Tracks"
                    }
                    IconButton {
                        text: "Play all"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        holdToShuffle: true
                        onActivated: shuffled => Player.playAll(root.songs, null, shuffled)
                    }
                    IconButton {
                        text: "Add to queue"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        holdToShuffle: true
                        onActivated: shuffled => Player.enqueueAll(root.songs, null, shuffled)
                    }
                }
            }
        }
    }
}
