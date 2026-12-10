import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// Everything known about one song: who made it, what it is a recording of, how often it
// was played, the file, and on an eos server the tags as they are in the file.
// Library.loadSong() hands over ready-made sections of rows; this page only draws them.
Item {
    id: root
    property var song              // { id, title } from wherever it was opened
    property var info: ({})
    property bool loaded: false

    readonly property var track: info.track || null
    readonly property var sections: info.sections || []
    readonly property string error: info.error || ""
    readonly property bool starred: {
        return Library.starRevision >= 0 && !!root.song && Library.isStarred(root.song.id)
    }
    // The albums that may stand for the track (its own, then its virtual albums), and
    // the one chosen: "" is automatic.
    readonly property var albumChoices: info.albumChoices || []
    readonly property string mainAlbumId: {
        Library.mainAlbumRevision
        return root.song ? Library.mainAlbumOf(root.song.id, info.mainAlbumId || "") : ""
    }
    // What automatic gives: the first virtual album with a cover, else its own.
    readonly property var automaticAlbum: albumChoices.find(a => a.kind === "virtual" && a.coverArt)
                                          || albumChoices[0] || null

    function request() {
        loaded = false
        info = {}
        if (song)
            Library.loadSong(song.id)
    }
    onSongChanged: request()
    Component.onCompleted: request()

    Connections {
        target: Library
        function onSongLoaded(id, data) {
            if (!root.song || id !== root.song.id)
                return
            root.info = data
            root.loaded = true
            // A new song starts at the top. Development aid: `--demo-song-end` shows the
            // end of the page instead (file and tags).
            const end = Qt.application.arguments.indexOf("--demo-song-end") >= 0
            Qt.callLater(() => flick.contentY = end ? Math.max(0, flick.contentHeight - flick.height) : 0)
        }
    }

    // Right-click on a link: its name (or address) to the clipboard.
    PopupMenu {
        id: linkMenu
        property string text: ""
        PopupMenuItem {
            text: "Copy"
            onTriggered: App.copyText(linkMenu.text)
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.leftMargin: 24
        contentWidth: width
        contentHeight: content.implicitHeight + 48
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        ColumnLayout {
            id: content
            y: 20
            width: flick.width - 36
            spacing: 22

            // ---- what it is, and what can be done with it ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 20

                Cover {
                    Layout.preferredWidth: 148
                    Layout.preferredHeight: 148
                    Layout.alignment: Qt.AlignTop
                    // The album the track is shown with elsewhere (its main album).
                    readonly property var shown: {
                        root.mainAlbumId
                        return root.track ? Player.albumFor(root.track, null) : null
                    }
                    title: (shown ? shown.title : root.info.album) || (root.song ? root.song.title : "")
                    art: (shown ? shown.coverArt : root.info.coverArt) || ""
                    shadow: true
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 4
                    Kicker {
                        text: "TRACK"
                    }
                    CopyText {
                        Layout.fillWidth: true
                        text: root.info.title || (root.song ? root.song.title : "")
                        font.pixelSize: Theme.fontHeadline
                        font.weight: Font.Bold
                    }
                    // Artist · album · length; the artist and the album open their pages.
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            visible: !root.loaded
                            text: "Loading…"
                            color: Theme.textDim
                            font.pixelSize: Theme.fontBody
                        }
                        LinkText {
                            id: songArtist
                            Layout.maximumWidth: parent.width * 0.45
                            visible: root.loaded && text.length > 0
                            text: root.info.artist || ""
                            linked: !!root.track && !!root.track.artistId
                            font.pixelSize: Theme.fontBody
                            onClicked: Nav.openArtist(root.track.artistId, root.track.artistName)
                        }
                        Text {
                            visible: songArtist.visible && songAlbum.visible
                            text: " · "
                            color: Theme.textDim
                            font.pixelSize: Theme.fontBody
                        }
                        LinkText {
                            id: songAlbum
                            Layout.maximumWidth: parent.width * 0.45
                            visible: root.loaded && text.length > 0
                            text: root.info.album || ""
                            linked: !!root.info.albumId
                            font.pixelSize: Theme.fontBody
                            onClicked: Nav.openAlbumId(root.info.albumId, root.info.album)
                        }
                        Text {
                            visible: root.loaded && root.info.duration > 0
                            text: (songArtist.visible || songAlbum.visible ? " · " : "") + Theme.time(root.info.duration || 0)
                            color: Theme.textDim
                            font.pixelSize: Theme.fontBody
                        }
                        Item { Layout.fillWidth: true }
                    }

                    Flow {
                        Layout.fillWidth: true
                        Layout.topMargin: 10
                        spacing: 8
                        visible: root.track !== null
                        IconButton {
                            text: "Play"
                            labelSize: Theme.fontSmall
                            implicitHeight: 26
                            onClicked: Player.playTracks([root.track], null, 0)
                        }
                        IconButton {
                            text: "Play next"
                            labelSize: Theme.fontSmall
                            implicitHeight: 26
                            onClicked: Player.playNext(root.track, null)
                        }
                        IconButton {
                            text: "Add to queue"
                            labelSize: Theme.fontSmall
                            implicitHeight: 26
                            onClicked: Player.enqueue(root.track, null)
                        }
                        IconButton {
                            text: root.starred ? "Starred" : "Star"
                            active: root.starred
                            labelSize: Theme.fontSmall
                            implicitHeight: 26
                            onClicked: Library.setStarred([root.song.id], !root.starred)
                        }
                        RatingStars {
                            songId: root.song ? root.song.id : ""
                            known: root.track ? root.track.rating || 0 : 0
                            cellHeight: 26
                            size: 16
                        }
                        // Other recordings of the same music; only an eos server knows them.
                        IconButton {
                            visible: Session.eosFeatures
                            text: "All variations"
                            labelSize: Theme.fontSmall
                            implicitHeight: 26
                            onClicked: Nav.go({ page: "versions", song: root.track })
                        }
                        IconButton {
                            visible: Session.serverFeatures.indexOf("graph") >= 0
                            text: "Related graph"
                            labelSize: Theme.fontSmall
                            implicitHeight: 26
                            onClicked: Nav.go({ page: "graph", seed: "song:" + root.song.id,
                                                seedLabel: root.info.title || "", mode: "related" })
                        }
                    }
                }
            }

            // ---- the album that stands for it (eos) ----
            ColumnLayout {
                visible: root.loaded && root.albumChoices.length > 1
                         && Session.serverFeatures.indexOf("mainAlbum") >= 0
                Layout.fillWidth: true
                spacing: 8

                Heading {
                    text: "Main album"
                }
                Text {
                    Layout.fillWidth: true
                    text: "The album this track is shown with in the queue, the player, picks and track lists, on every device. Automatic takes its first virtual album."
                          + (Session.admin ? "" : " Only an administrator can change it.")
                    color: Theme.textDim
                    font.pixelSize: Theme.fontBody
                    wrapMode: Text.Wrap
                }
                Flow {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 8
                    Repeater {
                        model: root.automaticAlbum
                               ? [{ id: "", title: "Automatic", note: root.automaticAlbum.title,
                                    coverArt: root.automaticAlbum.coverArt }]
                                 .concat(root.albumChoices.map(a => ({
                                     id: a.id, title: a.title, coverArt: a.coverArt,
                                     note: a.kind === "virtual" ? "Virtual album" : "Album of the file" })))
                               : []
                        delegate: AbstractButton {
                            id: choice
                            required property var modelData
                            readonly property bool selected: root.mainAlbumId === modelData.id
                            width: 280
                            height: 60
                            hoverEnabled: true
                            enabled: Session.admin || selected
                            onClicked: if (!selected) Library.setMainAlbum(root.song.id, modelData.id)
                            background: Rectangle {
                                color: choice.selected ? Theme.hover : choice.hovered && Session.admin ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
                                border.color: choice.selected ? Theme.accent : Theme.line
                            }
                            contentItem: RowLayout {
                                spacing: 10
                                Item { Layout.preferredWidth: 0 }
                                Cover {
                                    Layout.preferredWidth: 44
                                    Layout.preferredHeight: 44
                                    title: choice.modelData.note || choice.modelData.title
                                    art: choice.modelData.coverArt || ""
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        Layout.fillWidth: true
                                        text: choice.modelData.title
                                        color: choice.selected ? Theme.text : Theme.textDim
                                        font.pixelSize: Theme.fontBody
                                        font.weight: choice.selected ? Font.DemiBold : Font.Normal
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: choice.modelData.note
                                        color: Theme.textFaint
                                        font.pixelSize: Theme.fontSmall
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: root.error.length > 0
                text: root.error
                color: Theme.estimated
                font.pixelSize: 14
            }

            // ---- sections of label / value rows ----
            Repeater {
                model: root.sections
                delegate: ColumnLayout {
                    id: section
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 0

                    Heading {
                        Layout.bottomMargin: 8
                        text: section.modelData.title
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.06)
                    }

                    Repeater {
                        model: section.modelData.rows
                        delegate: Item {
                            id: row
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: Math.max(30, values.implicitHeight + 12)

                            Text {
                                x: Theme.gap
                                y: 7
                                width: 172
                                text: row.modelData.label
                                color: Theme.textDim
                                font.pixelSize: Theme.fontBody
                                elide: Text.ElideRight
                            }
                            Flow {
                                id: values
                                x: 196
                                y: 6
                                width: row.width - x - Theme.gap
                                spacing: 6

                                Repeater {
                                    model: row.modelData.items
                                    delegate: Loader {
                                        id: value
                                        required property var modelData
                                        required property int index
                                        readonly property bool last: index === row.modelData.items.length - 1
                                        sourceComponent: modelData.nav || modelData.url ? linkValue : plainValue

                                        // Something to go to: an artist, an album, a work, a web page.
                                        Component {
                                            id: linkValue
                                            Text {
                                                width: Math.min(implicitWidth, values.width)
                                                text: value.modelData.text + (value.last ? "" : ",")
                                                color: linkHover.hovered ? Theme.accentStrong : Theme.accent
                                                font.pixelSize: Theme.fontBody
                                                font.underline: linkHover.hovered
                                                elide: Text.ElideRight
                                                HoverHandler {
                                                    id: linkHover
                                                    cursorShape: Qt.PointingHandCursor
                                                }
                                                TapHandler {
                                                    onTapped: {
                                                        if (value.modelData.nav)
                                                            Nav.go(value.modelData.nav)
                                                        else
                                                            Qt.openUrlExternally(value.modelData.url)
                                                    }
                                                }
                                                TapHandler {
                                                    acceptedButtons: Qt.RightButton
                                                    onTapped: {
                                                        linkMenu.text = value.modelData.url || value.modelData.text
                                                        linkMenu.popup()
                                                    }
                                                }
                                            }
                                        }
                                        // Plain text, selectable so a path or an id can be copied.
                                        Component {
                                            id: plainValue
                                            TextEdit {
                                                width: Math.min(implicitWidth, values.width)
                                                text: value.modelData.text + (value.last ? "" : ",")
                                                readOnly: true
                                                selectByMouse: true
                                                wrapMode: TextEdit.Wrap
                                                color: Theme.text
                                                selectionColor: Theme.accentDim
                                                selectedTextColor: Theme.text
                                                font.pixelSize: Theme.fontBody
                                            }
                                        }
                                    }
                                }
                                // Where the value came from; estimates stand out.
                                Text {
                                    visible: row.modelData.note.length > 0
                                    leftPadding: 6
                                    text: row.modelData.note
                                    color: row.modelData.estimated ? Theme.estimated : Theme.textFaint
                                    font.pixelSize: Theme.fontSmall
                                    height: 17
                                    verticalAlignment: Text.AlignBottom
                                }
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 1
                                color: Qt.rgba(1, 1, 1, 0.03)
                            }
                        }
                    }
                }
            }
        }
    }
}
