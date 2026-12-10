import QtQuick
import QtQuick.Layouts
import Kleulir

// One genre: its albums.
Item {
    id: root
    property var genre              // { id, name } from the list; id is the name
    property var albums: []
    property bool loaded: false
    property string error: ""

    function request() {
        loaded = false
        albums = []
        if (genre)
            Library.loadGenre(genre.name)
    }
    onGenreChanged: request()
    Component.onCompleted: request()

    Connections {
        target: Library
        function onGenreLoaded(name, data) {
            if (!root.genre || name !== root.genre.name)
                return
            root.albums = data.albums || []
            root.error = data.error || ""
            root.loaded = true
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 20
        anchors.leftMargin: 24
        anchors.rightMargin: 8
        spacing: 14

        PageTitle {
            Layout.fillWidth: true
            Layout.rightMargin: 16
            kicker: "GENRE"
            title: root.genre ? root.genre.name : ""
            loaded: root.loaded
            error: root.error
            detail: root.albums.length + (root.albums.length === 1 ? " album" : " albums")
        }

        AlbumGrid {
            visible: root.albums.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            albums: root.albums
        }
        Item {
            visible: root.albums.length === 0
            Layout.fillHeight: true
        }
    }
}
