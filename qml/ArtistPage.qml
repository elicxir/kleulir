import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// One artist: the albums that are theirs, a few of their tracks picked at random, then
// the tracks that credit them, headed by what they did ("Artist", "Composer", ...). An
// artist with no album of their own (a composer, a guest) has only the tracks. Servers
// other than eos give the albums alone.
Item {
    id: root
    property var artist            // { id, name } at least; the list adds counts and coverArt
    property var albums: []
    property var songs: []
    // A few of the tracks at random, picked again on request. Shown only when there are
    // more tracks than that, or they would be the whole list again.
    readonly property int pickCount: 8
    property var picks: []
    readonly property var uniqueSongs: {
        const seen = new Set()
        return songs.filter(t => !seen.has(t.id) && seen.add(t.id))
    }
    function repick() {
        const pool = uniqueSongs.slice()
        for (let i = pool.length - 1; i > 0; i--) {
            const j = Math.floor(Math.random() * (i + 1))
            const t = pool[i]; pool[i] = pool[j]; pool[j] = t
        }
        picks = pool.length > pickCount ? pool.slice(0, pickCount) : []
    }
    property bool loaded: false
    property string error: ""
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
            root.error = data.error || ""
            if (data.name)
                root.name = data.name
            if (data.coverArt)
                root.art = data.coverArt
            root.repick()
            root.loaded = true
        }
    }

    // Held here, not in the list's header: a popup inside a ListView lands in its
    // scrolling content.
    property TrackMenu picksMenu: TrackMenu {}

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
                        Kicker {
                            text: "ARTIST"
                        }
                        CopyText {
                            Layout.fillWidth: true
                            text: root.name
                            font.pixelSize: Theme.fontHeadline
                            font.weight: Font.Bold
                        }
                        Text {
                            text: {
                                if (!root.loaded)
                                    return "Loading…"
                                if (root.error.length > 0)
                                    return root.error
                                const parts = []
                                if (root.albums.length > 0 || root.songs.length === 0)
                                    parts.push(root.albums.length + (root.albums.length === 1 ? " album" : " albums"))
                                if (root.songs.length > 0)
                                    parts.push(root.songs.length + (root.songs.length === 1 ? " track" : " tracks"))
                                return parts.join(" · ")
                            }
                            color: root.error.length > 0 ? Theme.estimated : Theme.textDim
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
                    Heading {
                        Layout.fillWidth: true
                        text: "Albums"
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
                    autoScroll: true
                }

                RowLayout {
                    visible: root.picks.length > 0
                    Layout.topMargin: 6
                    spacing: 12
                    Heading {
                        text: "Picks"
                    }
                    IconButton {
                        text: "Play"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        holdToShuffle: true
                        onActivated: shuffled => Player.playAll(root.picks, null, shuffled)
                    }
                    IconButton {
                        text: "Play next"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        holdToShuffle: true
                        onActivated: shuffled => Player.playNextAll(root.picks, null, shuffled)
                    }
                    IconButton {
                        text: "Add to queue"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        holdToShuffle: true
                        onActivated: shuffled => Player.enqueueAll(root.picks, null, shuffled)
                    }
                    IconButton {
                        glyph: "shuffle"
                        tip: "Pick again"
                        implicitHeight: 26
                        onClicked: root.repick()
                    }
                }
                TrackPicks {
                    visible: root.picks.length > 0
                    Layout.fillWidth: true
                    tracks: root.picks
                    menu: root.picksMenu
                }

                RowLayout {
                    Layout.topMargin: root.picks.length > 0 ? 6 : 0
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
                        onActivated: shuffled => Player.playAll(root.uniqueSongs, null, shuffled)
                    }
                    IconButton {
                        text: "Play next"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        holdToShuffle: true
                        onActivated: shuffled => Player.playNextAll(root.uniqueSongs, null, shuffled)
                    }
                    IconButton {
                        text: "Add to queue"
                        labelSize: Theme.fontSmall
                        implicitHeight: 26
                        holdToShuffle: true
                        onActivated: shuffled => Player.enqueueAll(root.uniqueSongs, null, shuffled)
                    }
                }
            }
        }
    }
}
