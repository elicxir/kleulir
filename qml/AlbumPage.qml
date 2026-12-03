import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// Album detail, in the album's track order. In a virtual album a run of tracks from one
// work (作品) gets a heading, and tracks without a work fall under an untitled one. A
// physical album is never cut into works: one of several discs is headed by disc
// ("Disc 1"), one of a single disc is a plain list.
Item {
    id: root
    // Starts as the summary from the list (no tracks) and is replaced by the
    // full album once it has loaded.
    property var album
    property string loadError: ""

    readonly property var tracks: album && album.tracks ? album.tracks : []
    readonly property int totalSeconds: tracks.reduce((s, t) => s + t.duration, 0)
    readonly property real hue: Theme.coverHue(album ? album.title : "")
    readonly property bool starred: {
        return Library.starRevision >= 0 && !!album && Library.isStarred(album.id)
    }

    property string requested: ""
    function request() {
        if (album && !album.tracks && requested !== album.id) {
            requested = album.id
            Library.loadAlbum(album.id)
        }
    }
    onAlbumChanged: request()
    Component.onCompleted: request()

    Connections {
        target: Library
        function onAlbumLoaded(id, loaded) {
            if (root.album && id === root.album.id && !root.album.tracks)
                root.album = loaded
        }
        function onAlbumFailed(id, message) {
            if (root.album && id === root.album.id)
                root.loadError = message
        }
    }

    TrackList {
        id: list
        anchors.fill: parent
        anchors.leftMargin: 24
        anchors.rightMargin: 12
        tracks: root.tracks
        album: root.album
        // Library.loadAlbum decides the headings (works, discs, or none).
        groupByWork: !!root.album && !!root.album.sections

        // The heading stays put; the songs scroll beneath it.
        headerPositioning: ListView.OverlayHeader

        header: Rectangle {
            width: list.width - list.sideMargin
            height: headerColumn.height
            z: 3  // above the rows and the section headings
            color: Theme.panel
            clip: true

            // Wash of the cover's colour, fading into the panel.
            Rectangle {
                x: -24
                width: parent.width + 48
                height: parent.height
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.hsla(root.hue, 0.30, 0.30, 0.55) }
                    GradientStop { position: 1; color: Qt.hsla(root.hue, 0.30, 0.30, 0) }
                }
            }

            Column {
            id: headerColumn
            width: parent.width
            topPadding: 28
            bottomPadding: 12

            RowLayout {
                width: parent.width
                spacing: 24

                Cover {
                    Layout.preferredWidth: 184
                    Layout.preferredHeight: 184
                    title: root.album ? root.album.title : ""
                    art: root.album ? root.album.coverArt : ""
                    shadow: true
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignBottom
                    spacing: 6

                    Kicker {
                        text: root.album && root.album.kind === "virtual" ? "VIRTUAL ALBUM" : "ALBUM"
                    }
                    CopyText {
                        Layout.fillWidth: true
                        text: root.album ? root.album.title : ""
                        font.pixelSize: Theme.fontHeadline
                        font.weight: Font.Bold
                    }
                    // The artist opens their page; the rest can be copied.
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        LinkText {
                            id: albumArtist
                            Layout.alignment: Qt.AlignTop
                            Layout.maximumWidth: parent.width * 0.6
                            visible: text.length > 0
                            text: root.album ? root.album.artist || "" : ""
                            linked: !!root.album && !!root.album.artistId
                            font.pixelSize: Theme.fontBody
                            onClicked: Nav.openArtist(root.album.artistId, root.album.artist)
                        }
                        CopyText {
                            readonly property string rest: root.album
                                  ? [root.album.year > 0 ? root.album.year : "",
                                     root.loadError.length > 0 ? root.loadError
                                     : root.album.tracks ? root.tracks.length + " tracks" : "Loading…",
                                     root.album.tracks ? Theme.time(root.totalSeconds) : ""]
                                    .filter(part => String(part).length > 0).join(" · ")
                                  : ""
                            // The space left over, not its own width: it wraps, so asking
                            // its width would make the row lay itself out again and again.
                            Layout.fillWidth: true
                            Layout.preferredWidth: 0
                            Layout.alignment: Qt.AlignTop
                            text: (albumArtist.visible && rest.length > 0 ? " · " : "") + rest
                            color: Theme.textDim
                            font.pixelSize: Theme.fontBody
                        }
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
                            onActivated: shuffled => Player.playAll(root.tracks, root.album, shuffled)
                        }
                        OutlineButton {
                            glyph: "playNext"
                            text: "Play next"
                            enabled: root.tracks.length > 0
                            holdToShuffle: true
                            onActivated: shuffled => Player.playNextAll(root.tracks, root.album, shuffled)
                        }
                        OutlineButton {
                            glyph: "add"
                            text: "Add to queue"
                            enabled: root.tracks.length > 0
                            holdToShuffle: true
                            onActivated: shuffled => Player.enqueueAll(root.tracks, root.album, shuffled)
                        }
                        IconButton {
                            implicitWidth: 36
                            implicitHeight: 36
                            glyph: root.starred ? "star" : "starOutline"
                            glyphSize: 20
                            active: root.starred
                            tip: root.starred ? "Remove from Starred" : "Add to Starred"
                            onClicked: Library.setStarred([root.album.id], !root.starred)
                        }
                        IconButton {
                            visible: Session.share
                            implicitHeight: 36
                            text: "Share"
                            tip: "Create a link anyone can play this album with"
                            enabled: root.tracks.length > 0
                            onClicked: Server.createShare([root.album.id], root.album.title)
                        }
                    }
                }
            }
            }
        }
    }
}
