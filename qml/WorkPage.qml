import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// One work: the albums it appears on, then every song of it.
Item {
    id: root
    property var work              // { id, name } from the list
    property var albums: []
    property var songs: []
    property string detail: ""
    property bool loaded: false
    property string error: ""

    function request() {
        if (work)
            Library.loadWork(work.id)
    }
    onWorkChanged: request()
    Component.onCompleted: request()

    Connections {
        target: Library
        function onWorkLoaded(id, data) {
            if (!root.work || id !== root.work.id)
                return
            root.albums = data.albums || []
            root.songs = data.songs || []
            root.error = data.error || ""
            root.detail = [data.kind || "", data.year > 0 ? data.year : ""].filter(x => x !== "").join(" · ")
            root.loaded = true
        }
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

                ColumnLayout {
                    spacing: 4
                    Kicker {
                        text: "WORK"
                    }
                    CopyText {
                        Layout.fillWidth: true
                        text: root.work ? root.work.name : ""
                        font.pixelSize: Theme.fontHeadline
                        font.weight: Font.Bold
                    }
                    Text {
                        text: !root.loaded ? "Loading…"
                              : root.error.length > 0 ? root.error
                              : [root.detail, root.songs.length + " tracks", root.albums.length + " albums"]
                                    .filter(x => x !== "").join(" · ")
                        color: root.error.length > 0 ? Theme.estimated : Theme.textDim
                        font.pixelSize: Theme.fontBody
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
                        text: "Play next"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        holdToShuffle: true
                        onActivated: shuffled => Player.playNextAll(root.songs, null, shuffled)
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
