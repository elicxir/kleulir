pragma Singleton
import QtQuick
import Kleulir

// Where the content area is, with a back/forward history like a browser's.
// An entry is { page, ... }: `page` names one of `pages` below, and the rest is what that
// page is opened with (its properties): { page: "album", album: {...} }.
QtObject {
    id: root

    property var entries: [{ page: "albums" }]
    property int index: 0
    readonly property var current: entries[index]
    readonly property bool canBack: index > 0
    readonly property bool canForward: index < entries.length - 1

    // The search text. Typing changes this without adding history entries.
    property string query: ""

    // Every page. `file` draws it (the album grid has none: Main keeps it alive, so it
    // keeps its scroll position); `under` is the sidebar entry a page belongs to when it
    // is not one itself. folders, works, compositions, versions and graph need an eos
    // server.
    readonly property var pages: ({
        overview: { file: "OverviewPage.qml" },
        albums: {},
        album: { file: "AlbumPage.qml", under: "albums" },
        artists: { file: "ArtistsPage.qml" },
        artist: { file: "ArtistPage.qml", under: "artists" },
        genres: { file: "GenresPage.qml" },
        genre: { file: "GenrePage.qml", under: "genres" },
        starred: { file: "StarredPage.qml" },
        playlists: { file: "PlaylistsPage.qml" },
        playlist: { file: "PlaylistPage.qml", under: "playlists" },
        shares: { file: "SharesPage.qml" },
        search: { file: "SearchPage.qml" },
        settings: { file: "SettingsPage.qml" },
        song: { file: "SongPage.qml" },
        folders: { file: "FoldersPage.qml" },
        folder: { file: "FoldersPage.qml", under: "folders" },
        works: { file: "WorksPage.qml" },
        work: { file: "WorkPage.qml", under: "works" },
        compositions: { file: "CompositionsPage.qml" },
        composition: { file: "CompositionPage.qml", under: "compositions" },
        versions: { file: "CompositionPage.qml", under: "compositions" },
        graph: { file: "GraphPage.qml" }
    })

    // The same place: the same page of the same thing. Things (an album, a song) are told
    // apart by their id; a label that only names the place does not count.
    function same(a, b) {
        if (a.page !== b.page)
            return false
        for (const key in a) {
            if (key === "page" || key === "seedLabel")
                continue
            const x = a[key], y = b[key]
            if (x !== null && typeof x === "object" ? !y || x.id !== y.id : x !== y)
                return false
        }
        return true
    }

    function go(entry) {
        if (same(entry, current))
            return
        entries = entries.slice(0, index + 1).concat([entry])
        index = entries.length - 1
    }

    function back() {
        if (canBack)
            --index
    }

    function forward() {
        if (canForward)
            ++index
    }

    function openPage(page) {
        go({ page: page })
    }

    function openAlbum(album) {
        go({ page: "album", album: album })
    }

    // From a song: the album is looked up in the library list, which has its cover
    // and artist; failing that the page starts with just the id and title.
    function openAlbumId(id, title) {
        if (!id)
            return
        const found = Library.albums.find(a => a.id === id)
        openAlbum(found || { id: id, title: title || "", artist: "", year: 0, kind: "physical", coverArt: "" })
    }

    function openArtist(id, name) {
        if (id)
            go({ page: "artist", artist: { id: id, name: name || "" } })
    }

    function openSong(id, title) {
        if (id)
            go({ page: "song", song: { id: id, title: title || "" } })
    }

    function search(text) {
        query = text
        if (text.trim().length > 0 && current.page !== "search")
            go({ page: "search" })
    }
}
