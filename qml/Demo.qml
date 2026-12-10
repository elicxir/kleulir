import QtQuick
import Kleulir

// Development aids: `--demo-*` options that open a page or start something by
// themselves, so a change can be checked in a screenshot run (main.cpp,
// KLEULIR_SCREENSHOT) without a person clicking. Nothing here runs without such an
// option. Three more are read where they act: `--demo-first` (IndexPage),
// `--demo-song-end` (SongPage) and `--demo-track=menu|rating|details` (TrackList: the
// first track's menu, its Rating submenu, or its details).
//
//   --demo-settings              the settings page
//   --demo-page=<name>           that page (starred, artists, playlists, ...)
//   --demo-graph=<seed>[,mode]   the graph around that node, e.g. song:<id>
//   --demo-artist=<artist id>    that artist's page
//   --demo-song=<song id>        that song's details
//   --demo-variations=<song id>  every variation of that song
//   --demo-search=<text>         the search page with that text
//   --demo-album                 the library's first album, once it has loaded
//   --demo-play                  with --demo-album: also plays it
//   --demo-gapless               jumps close to the end of the first track
//   --demo-hide-show             hides to the tray and comes back, as a tray click would
//   --demo-restart               restarts, as "Restart now" in the settings would
//   --demo-size=<w>x<h>          the window at that size (the layout at another height)
//   --demo-sync=<scene>[,open]   made-up devices for the remote control (SyncMock.qml)
//   --demo-picker                the device picker with the server's devices (SyncLive.qml;
//                                a screenshot run shares only with KLEULIR_SHARED=1)
Item {
    id: root
    required property var window   // the main window: hide() and bringToFront()

    // The remote control's state for `--demo-sync`; null otherwise.
    readonly property var sync: value("sync") ? syncMock.createObject(root, { scene: value("sync") }) : null
    Component {
        id: syncMock
        SyncMock {}
    }

    function has(name) {
        return Qt.application.arguments.indexOf("--demo-" + name) >= 0
    }
    // What follows `--demo-<name>=`, or "" without that option.
    function value(name) {
        const prefix = "--demo-" + name + "="
        const found = Qt.application.arguments.find(a => a.startsWith(prefix))
        return found ? found.substring(prefix.length) : ""
    }

    Component.onCompleted: {
        if (value("size")) {
            const wh = value("size").split("x").map(Number)
            if (wh.length === 2 && wh[0] > 0 && wh[1] > 0) {
                window.width = wh[0]
                window.height = wh[1]
            }
        }
        if (has("settings"))
            Nav.openPage("settings")
        if (value("page"))
            Nav.openPage(value("page"))
        if (value("graph")) {
            const parts = value("graph").split(",")
            Nav.go({ page: "graph", seed: parts[0], seedLabel: "", mode: parts[1] || "related" })
        }
        if (value("artist"))
            Nav.openArtist(value("artist"), "")
        if (value("song"))
            Nav.openSong(value("song"), "")
        if (value("variations"))
            Nav.go({ page: "versions", song: { id: value("variations"), title: "" } })
        if (value("search"))
            Nav.search(value("search"))
        if (has("hide-show"))
            hideShow.start()
        // The album list may already be there from the cache.
        openFirstAlbum()
    }

    property bool albumOpened: false
    property bool albumPlayed: false
    function openFirstAlbum() {
        if (albumOpened || Library.albums.length === 0 || !has("album"))
            return
        albumOpened = true
        Nav.openAlbum(Library.albums[0])
        if (has("play"))
            Library.loadAlbum(Library.albums[0].id)
    }
    Connections {
        target: Library
        function onAlbumsChanged() { root.openFirstAlbum() }
        function onAlbumLoaded(id, album) {
            if (root.has("play") && !root.albumPlayed) {
                root.albumPlayed = true
                Player.playAlbum(album, 0)
            }
        }
    }

    Timer {
        interval: 2500
        running: root.has("gapless") && Player.playing && Player.currentIndex === 0
        onTriggered: Player.seek(Player.duration - 5)
    }

    Timer {
        interval: 2000
        running: root.has("restart")
        onTriggered: App.restart()
    }

    Timer {
        id: hideShow
        property int step: 0
        interval: 800
        repeat: true
        onTriggered: {
            ++step
            if (step === 1) {
                root.window.hide()
            } else if (step === 2) {
                root.window.bringToFront()
                stop()
            }
        }
    }
}
