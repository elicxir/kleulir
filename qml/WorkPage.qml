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

        header: PageHeader {
            PageTitle {
                Layout.fillWidth: true
                kicker: "WORK"
                title: root.work ? root.work.name : ""
                loaded: root.loaded
                error: root.error
                detail: [root.detail, root.songs.length + " tracks", root.albums.length + " albums"]
                            .filter(x => x !== "").join(" · ")
            }

            Heading {
                visible: root.albums.length > 0
                text: "Albums"
            }
            AlbumRow {
                visible: root.albums.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                albums: root.albums
            }

            RowLayout {
                visible: root.songs.length > 0
                spacing: 12
                Heading {
                    text: "Tracks"
                }
                PlayActions {
                    tracks: root.songs
                }
            }
        }
    }
}
