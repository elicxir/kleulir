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
        Library.starRevision
        return album ? Library.isStarred(album.id) : false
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

                    Text {
                        text: root.album && root.album.kind === "virtual" ? "VIRTUAL ALBUM" : "ALBUM"
                        color: Theme.textDim
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.6
                    }
                    CopyText {
                        Layout.fillWidth: true
                        text: root.album ? root.album.title : ""
                        font.pixelSize: 32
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
                    RowLayout {
                        spacing: Theme.gap
                        Layout.topMargin: 10

                        AbstractButton {
                            id: playButton
                            implicitHeight: 36
                            implicitWidth: playRow.implicitWidth + 32
                            hoverEnabled: true
                            enabled: root.tracks.length > 0
                            Accessible.name: "Play"
                            onClicked: Player.playAlbum(root.album, 0)
                            background: Rectangle {
                                color: playButton.down ? Theme.textDim
                                       : playButton.hovered ? "#ffffff" : Theme.text
                            }
                            contentItem: Item {
                                Row {
                                    id: playRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "play"
                                        size: 18
                                        color: Theme.bg
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Play"
                                        color: Theme.bg
                                        font.pixelSize: Theme.fontBody
                                        font.weight: Font.Bold
                                    }
                                }
                            }
                        }
                        AbstractButton {
                            id: enqueueButton
                            implicitHeight: 36
                            implicitWidth: enqueueLabel.implicitWidth + 32
                            hoverEnabled: true
                            enabled: root.tracks.length > 0
                            onClicked: Player.enqueueMany(root.tracks, root.album)
                            background: Rectangle {
                                color: enqueueButton.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                                border.color: Qt.rgba(1, 1, 1, 0.28)
                            }
                            contentItem: Text {
                                id: enqueueLabel
                                text: "Add to queue"
                                color: Theme.text
                                font.pixelSize: Theme.fontBody
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                        AbstractButton {
                            id: shuffledButton
                            implicitHeight: 36
                            implicitWidth: shuffledRow.implicitWidth + 32
                            hoverEnabled: true
                            enabled: root.tracks.length > 1
                            Accessible.name: "Add shuffled to queue"
                            onClicked: Player.enqueueShuffled(root.tracks, root.album)
                            background: Rectangle {
                                color: shuffledButton.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                                border.color: Qt.rgba(1, 1, 1, 0.28)
                            }
                            contentItem: Item {
                                Row {
                                    id: shuffledRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: "shuffle"
                                        size: 16
                                        color: Theme.text
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Add shuffled"
                                        color: Theme.text
                                        font.pixelSize: Theme.fontBody
                                    }
                                }
                            }
                        }
                        IconButton {
                            implicitWidth: 36
                            implicitHeight: 36
                            glyph: root.starred ? "heart" : "heartOutline"
                            glyphSize: 20
                            active: root.starred
                            tip: root.starred ? "Remove from Starred" : "Add to Starred"
                            onClicked: Library.setStarred([root.album.id], !root.starred)
                        }
                    }
                }
            }
            }
        }
    }
}
