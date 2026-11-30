import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// One artist: the albums that are theirs, then the songs that credit them, headed by
// what they did ("Artist", "Composer", ...). An artist with no album of their own (a
// composer, a guest) has only the songs. Servers other than eos give the albums alone.
Item {
    id: root
    property var artist            // { id, name } at least; the list adds counts and coverArt
    property var albums: []
    property var songs: []
    property bool loaded: false
    // The name as the page was opened with, or once loaded the server's (a link may
    // know only the id).
    property string name: artist && artist.name ? artist.name : ""
    // Their picture: known at once when opened from the list, else once loaded.
    property string art: artist && artist.coverArt ? artist.coverArt : ""

    function request() {
        if (artist)
            Library.loadArtist(artist.id)
    }
    onArtistChanged: request()
    Component.onCompleted: request()

    Connections {
        target: Library
        function onArtistLoaded(id, data) {
            if (!root.artist || id !== root.artist.id)
                return
            root.albums = data.albums || []
            root.songs = data.songs || []
            if (data.name)
                root.name = data.name
            if (data.coverArt)
                root.art = data.coverArt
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
        groupByWork: true   // the headings are the roles

        header: Item {
            width: list.width - list.sideMargin
            height: headerLayout.implicitHeight + 28

            // Set in by the same step as the list's headings and rows below, so the name,
            // the albums and the songs share one left edge.
            ColumnLayout {
                id: headerLayout
                x: Theme.gap
                y: 20
                width: parent.width - 2 * Theme.gap
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 20

                    Image {
                        visible: root.art.length > 0
                        Layout.preferredWidth: 120
                        Layout.preferredHeight: 120
                        source: visible ? "image://cover/" + root.art : ""
                        sourceSize: Qt.size(320, 320)
                        fillMode: Image.PreserveAspectCrop
                        verticalAlignment: Image.AlignTop
                        asynchronous: true
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Text {
                            text: "ARTIST"
                            color: Theme.textDim
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            font.letterSpacing: 0.6
                        }
                        CopyText {
                            Layout.fillWidth: true
                            text: root.name
                            font.pixelSize: 32
                            font.weight: Font.Bold
                        }
                        Text {
                            text: {
                                if (!root.loaded)
                                    return "Loading…"
                                const parts = []
                                if (root.albums.length > 0 || root.songs.length === 0)
                                    parts.push(root.albums.length + (root.albums.length === 1 ? " album" : " albums"))
                                if (root.songs.length > 0)
                                    parts.push(root.songs.length + (root.songs.length === 1 ? " track" : " tracks"))
                                return parts.join(" · ")
                            }
                            color: Theme.textDim
                            font.pixelSize: Theme.fontBody
                        }
                    }
                }

                // The albums in one row that moves sideways, so the songs stay within reach
                // however many albums there are. The arrows show when there is more to see.
                RowLayout {
                    visible: root.albums.length > 0
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        Layout.fillWidth: true
                        text: "Albums"
                        color: Theme.text
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }
                    IconButton {
                        visible: albumRow.canLeft || albumRow.canRight
                        enabled: albumRow.canLeft
                        glyph: "back"
                        tip: "Earlier albums"
                        implicitHeight: 26
                        onClicked: albumRow.page(-1)
                    }
                    IconButton {
                        visible: albumRow.canLeft || albumRow.canRight
                        enabled: albumRow.canRight
                        glyph: "forward"
                        tip: "More albums"
                        implicitHeight: 26
                        onClicked: albumRow.page(1)
                    }
                }
                AlbumRow {
                    id: albumRow
                    visible: root.albums.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 196
                    showYear: true
                    albums: root.albums
                }

                RowLayout {
                    visible: root.songs.length > 0
                    spacing: 12
                    Text {
                        text: "Tracks"
                        color: Theme.text
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }
                    IconButton {
                        text: "Play all"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        onClicked: Player.playTracks(root.songs, null, 0)
                    }
                }
            }
        }
    }
}
