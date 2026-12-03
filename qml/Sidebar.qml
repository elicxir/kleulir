import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

Rectangle {
    id: root
    color: Theme.bg

    // The page that is open; an album belongs under Albums.
    readonly property string currentKey: {
        const page = Nav.pages[Nav.current.page]
        return page && page.under ? page.under : Nav.current.page
    }
    // Tracks are being dragged somewhere in the window (Main says so).
    property bool dragging: false
    // The playlists are listed under Playlists while that is where the user is, and
    // while tracks are dragged, as places to drop them.
    readonly property bool playlistsOpen: currentKey === "playlists" || dragging
    // The playlist whose page is open, or "".
    readonly property string openPlaylistId: {
        return Nav.current.page === "playlist" && Nav.current.playlist ? Nav.current.playlist.id : ""
    }

    // Only pages that exist; Genres and Suggestions come as they are built.
    // Folders, works and compositions are what an eos server adds.
    readonly property var entries: [
        { section: "LIBRARY" },
        { key: "overview", label: "Overview" },
        { key: "albums", label: "Albums" },
        { key: "artists", label: "Artists" }
    ].concat(Session.eosFeatures ? [
        { key: "folders", label: "Folders" },
        { key: "works", label: "Works" },
        { key: "compositions", label: "Compositions" }
    ] : []).concat([
        // Headed by the account they belong to, as written (not upper-cased).
        { section: Session.username.length > 0 ? Session.username : "YOU" },
        { key: "starred", label: "Starred" },
        { key: "playlists", label: "Playlists" }
    ]).concat(Session.share ? [
        // While the server has share links on.
        { key: "shares", label: "Share links" }
    ] : [])

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.gap
        spacing: 2

        // History, like a browser's back and forward.
        RowLayout {
            spacing: 2
            Layout.bottomMargin: 4
            IconButton {
                glyph: "back"
                tip: "Back  (Alt+Left)"
                enabled: Nav.canBack
                onClicked: Nav.back()
            }
            IconButton {
                glyph: "forward"
                tip: "Forward  (Alt+Right)"
                enabled: Nav.canForward
                onClicked: Nav.forward()
            }
        }

        // Search as you type.
        TextField {
            id: search
            Layout.fillWidth: true
            Layout.bottomMargin: 6
            implicitHeight: 34
            leftPadding: 34
            rightPadding: clear.visible ? 30 : 8
            placeholderText: "Search"
            placeholderTextColor: Theme.textFaint
            color: Theme.text
            font.pixelSize: Theme.fontBody
            selectByMouse: true
            text: Nav.query
            onTextEdited: Nav.search(text)
            onAccepted: Nav.search(text)
            Keys.onEscapePressed: {
                Nav.search("")
                focus = false
            }
            background: Rectangle {
                color: Theme.raised
                border.color: search.activeFocus ? Theme.accent : Theme.line
            }

            Icon {
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
                size: 16
                color: Theme.textDim
            }
            IconButton {
                id: clear
                visible: search.text.length > 0
                anchors.right: parent.right
                anchors.rightMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: 26
                implicitHeight: 26
                glyph: "close"
                glyphSize: 14
                onClicked: {
                    Nav.search("")
                    search.forceActiveFocus()
                }
            }
        }
        Shortcut {
            sequences: ["Ctrl+K", "Ctrl+F"]
            onActivated: {
                search.forceActiveFocus()
                search.selectAll()
            }
        }

        Repeater {
            model: root.entries

            delegate: Loader {
                id: slot
                required property var modelData
                Layout.fillWidth: true
                sourceComponent: modelData.section ? sectionHeader : navItem

                Component {
                    id: sectionHeader
                    Text {
                        text: slot.modelData.section
                        width: slot.width
                        elide: Text.ElideRight
                        rightPadding: 12
                        color: Theme.textFaint
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.6
                        topPadding: 14
                        leftPadding: 12
                        bottomPadding: 6
                    }
                }

                Component {
                    id: navItem
                    ItemDelegate {
                        id: item
                        // An open playlist is marked in the list below instead.
                        readonly property bool selected: root.currentKey === slot.modelData.key
                                                         && !(slot.modelData.key === "playlists" && root.openPlaylistId.length > 0)
                        implicitHeight: 34
                        hoverEnabled: true
                        onClicked: Nav.openPage(slot.modelData.key)
                        background: Rectangle {
                            color: item.selected || newPlaylist.containsDrag ? Theme.raised
                                   : item.hovered ? Theme.panel : "transparent"
                            border.color: newPlaylist.containsDrag ? Theme.accent : "transparent"
                            Rectangle {
                                visible: item.selected
                                width: 3
                                height: parent.height
                                color: Theme.accent
                            }
                        }
                        contentItem: Text {
                            text: newPlaylist.containsDrag ? "New playlist" : slot.modelData.label
                            color: item.selected || item.hovered || newPlaylist.containsDrag ? Theme.text : Theme.textDim
                            font.pixelSize: Theme.fontBody
                            font.weight: item.selected ? Font.DemiBold : Font.Normal
                            leftPadding: 14
                            verticalAlignment: Text.AlignVCenter
                        }
                        // Tracks dropped on Playlists start a new one, named after its first
                        // song as the track menu's New playlist does.
                        DropArea {
                            id: newPlaylist
                            anchors.fill: parent
                            enabled: slot.modelData.key === "playlists"
                            keys: ["kleulir/tracks"]
                            onDropped: dropped => {
                                Library.createPlaylist(dropped.source.title, dropped.source.trackIds)
                                dropped.accept()
                            }
                        }
                    }
                }
            }
        }

        // The playlists themselves, under Playlists while it is open (playlistsOpen): click
        // one to open it, drop tracks on one to add them. Takes the room that is left,
        // listing anything or not, and scrolls in it.
        ListView {
            id: playlists
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: root.playlistsOpen ? Library.playlists : []
            ScrollBar.vertical: ScrollBar {}

            delegate: ItemDelegate {
                id: entry
                required property var modelData
                readonly property bool selected: root.openPlaylistId === modelData.id
                width: playlists.width
                implicitHeight: 30
                hoverEnabled: true
                onClicked: Nav.go({ page: "playlist", playlist: modelData })
                background: Rectangle {
                    color: entry.selected || target.containsDrag ? Theme.raised
                           : entry.hovered ? Theme.panel : "transparent"
                    border.color: target.containsDrag ? Theme.accent : "transparent"
                    Rectangle {
                        visible: entry.selected
                        width: 3
                        height: parent.height
                        color: Theme.accent
                    }
                }
                contentItem: Text {
                    text: entry.modelData.name
                    color: entry.selected || entry.hovered || target.containsDrag ? Theme.text : Theme.textDim
                    font.pixelSize: Theme.fontSmall
                    font.weight: entry.selected ? Font.DemiBold : Font.Normal
                    leftPadding: 26
                    rightPadding: 8
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
                DropArea {
                    id: target
                    anchors.fill: parent
                    keys: ["kleulir/tracks"]
                    onDropped: dropped => {
                        Library.addToPlaylist(entry.modelData.id, dropped.source.trackIds)
                        dropped.accept()
                    }
                }
            }
        }

        IconButton {
            Layout.fillWidth: true
            text: "Settings"
            active: root.currentKey === "settings"
            onClicked: Nav.openPage("settings")
        }
    }
}
