import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// The recordings of one piece of music. Opened in one of two ways:
//   composition: { id, name }  every recording of it, grouped by arrangement
//   song: a track              every variation of that song, itself included, and what is
//                              related: grouped by work (or album), each row naming its
//                              arrangement, the song's own row marked
Item {
    id: root
    property var composition: null
    property var song: null

    property var songs: []
    property var related: []          // compositions: { id, name, relation }
    property string name: ""
    property string composers: ""
    property string compositionId: ""
    property bool loaded: false
    property string error: ""

    function request() {
        if (song)
            Library.loadVersions(song.id)
        else if (composition)
            Library.loadComposition(composition.id)
    }
    onCompositionChanged: request()
    onSongChanged: request()
    Component.onCompleted: request()

    Connections {
        target: Library
        function onCompositionLoaded(id, data) {
            if (root.song || !root.composition || id !== root.composition.id)
                return
            root.name = data.name || root.composition.name
            root.composers = data.composers || ""
            root.songs = data.songs || []
            root.error = data.error || ""
            root.loaded = true
        }
        function onVersionsLoaded(songId, data) {
            if (!root.song || songId !== root.song.id)
                return
            root.name = data.compositionName || ""
            root.compositionId = data.compositionId || ""
            root.composers = data.composers || ""
            root.songs = data.songs || []
            root.related = data.compositions || []
            root.error = data.error || ""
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
        groupByWork: true
        showVariations: false   // every song here is a variation
        markedId: root.song ? root.song.id : ""
        // The heading stays put; the songs scroll beneath it.
        headerPositioning: ListView.OverlayHeader

        header: Rectangle {
            width: list.width - list.sideMargin
            height: headerLayout.implicitHeight + 28
            z: 3  // above the rows and the section headings
            color: Theme.panel

            ColumnLayout {
                id: headerLayout
                y: 20
                width: parent.width
                spacing: 12

                ColumnLayout {
                    spacing: 4
                    Kicker {
                        text: root.song ? "ALL VARIATIONS OF" : "COMPOSITION"
                    }
                    CopyText {
                        Layout.fillWidth: true
                        // A link that knew only the id: the title from the loaded list.
                        text: root.song ? root.song.title || (root.songs.find(t => t.id === root.song.id) || {}).title || ""
                                        : root.composition ? root.composition.name : ""
                        font.pixelSize: Theme.fontHeadline
                        font.weight: Font.Bold
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: {
                            if (!root.loaded)
                                return "Loading…"
                            if (root.error.length > 0)
                                return root.error
                            const parts = []
                            if (root.composers.length > 0)
                                parts.push("Composed by " + root.composers)
                            parts.push(root.songs.length + (root.songs.length === 1 ? " recording" : " recordings"))
                            return parts.join(" · ")
                        }
                        color: root.error.length > 0 ? Theme.estimated : Theme.textDim
                        font.pixelSize: Theme.fontBody
                    }
                }

                RowLayout {
                    spacing: 8
                    visible: root.loaded
                    IconButton {
                        visible: root.songs.length > 0
                        text: "Play all"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        holdToShuffle: true
                        onActivated: shuffled => Player.playAll(root.songs, null, shuffled)
                    }
                    IconButton {
                        visible: root.songs.length > 0
                        text: "Play next"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        holdToShuffle: true
                        onActivated: shuffled => Player.playNextAll(root.songs, null, shuffled)
                    }
                    IconButton {
                        visible: root.songs.length > 0
                        text: "Add to queue"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        holdToShuffle: true
                        onActivated: shuffled => Player.enqueueAll(root.songs, null, shuffled)
                    }
                    // From a song to everything recorded of its composition.
                    IconButton {
                        visible: root.song !== null && root.compositionId.length > 0
                        text: "All recordings of “" + root.name + "”"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        onClicked: Nav.go({ page: "composition",
                                            composition: { id: root.compositionId, name: root.name } })
                    }
                }

                // Other compositions this one is tied to (medleys, quotes, covers).
                Repeater {
                    model: root.related
                    delegate: RowLayout {
                        id: relatedRow
                        required property var modelData
                        spacing: 8
                        Text {
                            text: relatedRow.modelData.relation
                            color: Theme.textDim
                            font.pixelSize: Theme.fontBody
                        }
                        IconButton {
                            text: relatedRow.modelData.name
                            implicitHeight: 26
                            onClicked: Nav.go({ page: "composition", composition: relatedRow.modelData })
                        }
                    }
                }

                Text {
                    visible: root.loaded && root.error.length === 0 && root.songs.length <= (root.song ? 1 : 0)
                    Layout.topMargin: 24
                    text: root.song && root.compositionId.length === 0
                          ? "This track is not linked to a composition yet, so no other variations are known."
                          : root.song ? "No other variations of this track in the library."
                                      : "No recordings."
                    color: Theme.textFaint
                    font.pixelSize: 14
                }
            }
        }
    }
}
