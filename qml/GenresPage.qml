import QtQuick
import Kleulir

// Genres: every genre the server knows, as its files' tags name them.
IndexPage {
    id: root
    title: "Genres"
    unit: "genres"
    emptyText: "The server has no genres."
    onOpened: item => Nav.go({ page: "genre", genre: item })

    Component.onCompleted: Library.loadGenres()
    Connections {
        target: Library
        function onGenresLoaded(genres, error) {
            root.error = error
            root.items = genres.map(g => ({
                id: g.name, name: g.name,
                detail: g.albumCount + (g.albumCount === 1 ? " album" : " albums")
                        + " · " + g.songCount + (g.songCount === 1 ? " track" : " tracks")
            }))
            root.loaded = true
        }
    }
}
