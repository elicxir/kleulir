import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Window
import Kleulir

// A way into the whole library by chance: a few albums one after another at the top,
// tracks from anywhere that change by themselves, a row of albums, and buttons for a
// random album or a mix of random tracks. Albums are picked here from the library's
// list; tracks come from the server (getRandomSongs).
//
// It is one screen, never scrolled: the carousel and the number of tracks give and take
// with the window's height, and in a very low window the album row steps out.
Item {
    id: root

    readonly property int slideCount: 8
    readonly property int rowCount: 24
    // How many tracks are fetched in one go (the sets to come), and how long a set stays.
    readonly property int poolSize: 96
    readonly property int pickInterval: 10000

    property var slides: []
    property var rowAlbums: []

    readonly property bool onScreen: Window.window ? Window.window.visible && Window.window.visibility !== Window.Minimized : true

    // `n` of `list`, in random order.
    function sample(list, n) {
        const pool = list.slice()
        const count = Math.min(n, pool.length)
        for (let i = 0; i < count; i++) {
            const j = i + Math.floor(Math.random() * (pool.length - i))
            const t = pool[i]; pool[i] = pool[j]; pool[j] = t
        }
        return pool.slice(0, count)
    }

    // The carousel prefers albums with a cover: it is mostly picture.
    function pickSlides() {
        const all = Library.albums
        const withArt = all.filter(a => !!a.coverArt)
        slides = sample(withArt.length >= slideCount ? withArt : all, slideCount)
    }
    function pickRow() { rowAlbums = sample(Library.albums, rowCount) }

    function pickAlbums() {
        pickSlides()
        pickRow()
    }
    // The list may still be on its way (first start, no cache).
    Component.onCompleted: {
        if (Library.albums.length > 0)
            pickAlbums()
        Library.loadRandomSongs(poolSize, "overview")
    }
    Connections {
        target: Library
        function onAlbumsChanged() {
            if (root.slides.length === 0)
                root.pickAlbums()
        }
    }

    // ---- the layout: what fits ----
    // A track row (TrackPicks: 52 and 2 between); the least the carousel may have.
    readonly property int trackPitch: 54
    readonly property int carouselMin: 180
    readonly property int carouselMax: 320
    // Under the carousel: the tracks' heading with the space around it.
    readonly property int tracksHeading: 18 + 26 + 10
    // Rows of tracks that fit beside a carousel at least carouselMin high, 1 to 8.
    readonly property int trackRows: Math.max(1, Math.min(8,
        Math.floor((body.height - tracksHeading - carouselMin + 2) / trackPitch)))
    readonly property int pickCount: trackRows * picksView.columns
    readonly property int carouselHeight: Math.max(0, Math.min(carouselMax,
        body.height - tracksHeading - trackRows * trackPitch + 2))
    // The album row needs this much page; below it the row is left out.
    readonly property bool showAlbums: height >= 600

    // ---- tracks ----
    // A pool from the server, shown pickCount at a time from `offset`; the next pool is
    // asked for while the last set of this one is on show.
    property var pool: []
    property var nextPool: []
    property int offset: 0
    property bool poolAsked: false
    property string tracksError: ""
    readonly property var picks: pool.slice(offset, offset + pickCount)

    function askAhead() {
        if (!poolAsked && offset + 2 * pickCount > pool.length) {
            poolAsked = true
            Library.loadRandomSongs(poolSize, "overview")
        }
    }
    // The next set: the rest of this pool, then the one fetched meanwhile.
    function advance() {
        if (offset + 2 * pickCount <= pool.length) {
            offset += pickCount
        } else if (nextPool.length > 0) {
            pool = nextPool
            nextPool = []
            poolAsked = false
            offset = 0
        } else {
            // The next pool is late (or the library is small): go round this one.
            offset = 0
        }
        askAhead()
    }

    Connections {
        target: Library
        function onRandomSongsLoaded(purpose, result) {
            if (purpose === "mix") {
                const songs = result.songs || []
                if (songs.length > 0)
                    Player.playTracks(songs, null, 0)
                else if (result.error)
                    Library.problem(result.error)
                return
            }
            if (purpose !== "overview")
                return
            root.tracksError = result.error || ""
            const songs = result.songs || []
            if (root.pool.length === 0) {
                root.pool = songs
                root.offset = 0
                root.poolAsked = false
            } else {
                root.nextPool = songs
            }
        }
    }

    // The swap: the old set fades out, the new one in.
    SequentialAnimation {
        id: swap
        NumberAnimation { target: picksView; property: "opacity"; to: 0; duration: 180; easing.type: Easing.InQuad }
        ScriptAction { script: root.advance() }
        NumberAnimation { target: picksView; property: "opacity"; to: 1; duration: 260; easing.type: Easing.OutQuad }
    }
    function nextPicks() {
        if (!swap.running)
            swap.start()
        if (pickTimer.running)
            pickTimer.restart()
    }

    // How long until the next set, 0 to 1 (the small bar by the heading).
    property real pickProgress: 0
    NumberAnimation {
        id: pickTimer
        target: root
        property: "pickProgress"
        from: 0
        to: 1
        duration: root.pickInterval
        running: root.pool.length > 0
        // Not while being looked at: hovered, a menu open on a track.
        paused: running && (picksHover.hovered || picksMenu.opened || !root.onScreen)
        onFinished: root.nextPicks()
    }

    // ---- an album from the carousel (the list has no tracks: load first) ----
    property var pending: null   // { id, mode }
    Connections {
        target: Library
        function onAlbumLoaded(id, album) {
            if (!root.pending || id !== root.pending.id)
                return
            const mode = root.pending.mode
            root.pending = null
            if (mode === "play" || mode === "playShuffled")
                Player.playAll(album.tracks, album, mode === "playShuffled")
            else
                Player.enqueueAll(album.tracks, album, mode === "queueShuffled")
        }
        function onAlbumFailed(id, message) {
            if (!root.pending || id !== root.pending.id)
                return
            root.pending = null
            Library.problem(message)
        }
    }
    function act(album, mode) {
        pending = { id: album.id, mode: mode }
        Library.loadAlbum(album.id)
    }

    function openRandomAlbum() {
        const all = Library.albums
        if (all.length > 0)
            Nav.openAlbum(all[Math.floor(Math.random() * all.length)])
    }

    // Held here, not in a layout.
    property TrackMenu picksMenu: TrackMenu {}

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 24 + Theme.gap
        anchors.rightMargin: 12 + Theme.gap
        anchors.topMargin: 20
        anchors.bottomMargin: 16
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Text {
                text: "Overview"
                color: Theme.text
                font.pixelSize: Theme.fontTitle
                font.weight: Font.Bold
            }
            Text {
                Layout.fillWidth: true
                text: Library.albums.length > 0 ? Library.albums.length + " albums to dip into"
                      : Library.error.length > 0 ? Library.error : "Loading…"
                color: Library.error.length > 0 && Library.albums.length === 0 ? Theme.estimated : Theme.textFaint
                font.pixelSize: Theme.fontBody
                elide: Text.ElideRight
            }
            OutlineButton {
                glyph: "shuffle"
                text: "Random album"
                enabled: Library.albums.length > 0
                onClicked: root.openRandomAlbum()
            }
            PlayButton {
                text: "Random mix"
                Accessible.name: "Play a mix of random tracks"
                onClicked: Library.loadRandomSongs(100, "mix")
            }
        }

        // The carousel and the tracks share what the album row leaves.
        Item {
            id: body
            Layout.fillWidth: true
            Layout.fillHeight: true

            Carousel {
                id: carousel
                visible: root.slides.length > 0
                width: parent.width
                height: root.carouselHeight
                albums: root.slides
                onAct: (album, mode) => root.act(album, mode)
            }

            // Tracks from anywhere, a new set every so often.
            RowLayout {
                id: tracksHeader
                y: carousel.height + 18
                width: parent.width
                height: 26
                spacing: 12
                Heading {
                    text: "Tracks to try"
                }
                IconButton {
                    text: "Play"
                    labelSize: Theme.fontSmall
                    implicitHeight: 26
                    enabled: root.picks.length > 0
                    holdToShuffle: true
                    onActivated: shuffled => Player.playAll(root.picks, null, shuffled)
                }
                IconButton {
                    text: "Play next"
                    labelSize: Theme.fontSmall
                    implicitHeight: 26
                    enabled: root.picks.length > 0
                    holdToShuffle: true
                    onActivated: shuffled => Player.playNextAll(root.picks, null, shuffled)
                }
                IconButton {
                    text: "Add to queue"
                    labelSize: Theme.fontSmall
                    implicitHeight: 26
                    enabled: root.picks.length > 0
                    holdToShuffle: true
                    onActivated: shuffled => Player.enqueueAll(root.picks, null, shuffled)
                }
                IconButton {
                    glyph: "shuffle"
                    tip: "Pick again"
                    implicitHeight: 26
                    enabled: root.pool.length > 0
                    onClicked: root.nextPicks()
                }
                // Time until the next set; still while the pointer is on the tracks.
                Rectangle {
                    visible: pickTimer.running
                    // Shorter where the row is full (a narrow window).
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.maximumWidth: 40
                    Layout.preferredHeight: 3
                    radius: 1.5
                    color: Qt.rgba(1, 1, 1, 0.16)
                    Rectangle {
                        width: parent.width * root.pickProgress
                        height: parent.height
                        radius: 1.5
                        color: pickTimer.paused ? Theme.textFaint : Theme.textDim
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: root.tracksError.length > 0 && root.picks.length === 0
                    text: root.tracksError
                    color: Theme.estimated
                    font.pixelSize: Theme.fontBody
                    elide: Text.ElideRight
                }
                Item {
                    Layout.fillWidth: true
                    visible: !(root.tracksError.length > 0 && root.picks.length === 0)
                }
            }
            TrackPicks {
                id: picksView
                y: tracksHeader.y + tracksHeader.height + 10
                width: parent.width
                tracks: root.picks
                menu: root.picksMenu
                HoverHandler { id: picksHover }
            }
        }

        // Albums at random, in a row that moves on by itself.
        RowLayout {
            visible: root.showAlbums && root.rowAlbums.length > 0
            Layout.fillWidth: true
            spacing: 4
            Heading {
                text: "Albums to explore"
            }
            IconButton {
                glyph: "shuffle"
                tip: "Pick again"
                implicitHeight: 26
                onClicked: root.pickRow()
            }
            Item { Layout.fillWidth: true }
            IconButton {
                visible: albumRow.canLeft || albumRow.canRight
                enabled: albumRow.canLeft
                glyph: "back"
                tip: "Back"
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
            visible: root.showAlbums && root.rowAlbums.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            Layout.topMargin: -4
            cardSize: 120
            albums: root.rowAlbums
            autoScroll: true
        }
    }
}
