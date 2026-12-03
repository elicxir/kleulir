import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// Results for Nav.query, refreshed shortly after each keystroke.
Item {
    id: root

    property var albums: []
    property var songs: []
    property string shownFor: ""       // the query the lists belong to
    property bool waiting: false
    property string error: ""          // why the search could not be made

    readonly property string query: Nav.query.trim()
    onQueryChanged: {
        if (query.length === 0) {
            albums = []
            songs = []
            shownFor = ""
            error = ""
            waiting = false
        } else {
            waiting = true
            debounce.restart()
        }
    }
    Component.onCompleted: if (query.length > 0) { waiting = true; debounce.restart() }

    // Wait for a pause in typing before asking the server.
    Timer {
        id: debounce
        interval: 220
        onTriggered: Library.search(root.query)
    }
    Connections {
        target: Library
        function onSearchLoaded(query, result) {
            // Answers can arrive out of order; keep only the one for what is typed now.
            if (query !== root.query)
                return
            root.albums = result.albums || []
            root.songs = result.songs || []
            root.shownFor = query
            root.error = result.error || ""
            root.waiting = false
        }
    }

    readonly property bool empty: albums.length === 0 && songs.length === 0

    Text {
        anchors.centerIn: parent
        visible: root.empty
        text: root.query.length === 0 ? "Type to search your library"
              : root.waiting ? "Searching…"
              : root.error.length > 0 ? root.error
              : "No results for “" + root.shownFor + "”"
        color: root.error.length > 0 && !root.waiting ? Theme.estimated : Theme.textFaint
        font.pixelSize: 14
    }

    TrackList {
        id: list
        anchors.fill: parent
        anchors.leftMargin: 24
        anchors.rightMargin: 12
        // Always visible, even when empty: hiding the list and showing it again
        // left the header's Column with stale positions.
        tracks: root.songs
        showAlbum: true

        // A layout, not a Column positioner: as a ListView header the positioner
        // did not re-stack its children when the album row became visible.
        header: Item {
            width: list.width - list.sideMargin
            height: headerLayout.implicitHeight + 28

            ColumnLayout {
                id: headerLayout
                y: 20
                width: parent.width
                spacing: 14

            Text {
                text: "Search"
                color: Theme.text
                font.pixelSize: Theme.fontTitle
                font.weight: Font.Bold
            }

            Heading {
                visible: root.albums.length > 0
                text: "Albums"
            }
            // One row of albums; the wheel scrolls it sideways when there are many.
            AlbumRow {
                visible: root.albums.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: implicitHeight
                albums: root.albums
            }

            Heading {
                visible: root.songs.length > 0
                topPadding: 4
                text: "Tracks"
            }
            }
        }
    }
}
