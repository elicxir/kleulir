import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

Item {
    id: root

    // "all" | "physical" | "virtual" — the same filter /ext/albums takes.
    property string kind: "all"
    // "name" (the server's reading order) | "artist" | "year" | "added" | "starred"
    // (the starred albums first; those and the rest each in the server's order)
    property string sort: "name"

    // What the box at the top right holds: only albums with it in their title or
    // their artist's name are shown.
    property string filter: ""

    readonly property var shown: {
        const text = filter.trim().toLowerCase()
        const list = Library.albums.filter(a => (kind === "all" || a.kind === kind)
                                                && (text.length === 0 || a.title.toLowerCase().indexOf(text) >= 0
                                                    || a.artist.toLowerCase().indexOf(text) >= 0))
        if (sort === "artist")
            list.sort((a, b) => a.artist.localeCompare(b.artist) || a.title.localeCompare(b.title))
        else if (sort === "year")
            list.sort((a, b) => b.year - a.year || a.title.localeCompare(b.title))
        else if (sort === "added")
            list.sort((a, b) => (b.created || "").localeCompare(a.created || ""))
        else if (sort === "starred" && Library.starRevision >= 0)
            return list.filter(a => Library.isStarred(a.id)).concat(list.filter(a => !Library.isStarred(a.id)))
        return list
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 20
        anchors.leftMargin: 24
        anchors.rightMargin: 8
        spacing: 16

        // Title, choices and filter on one line where the page is wide enough for them
        // (it is, but for a small window); where it is not, the choices go on a line of
        // their own.
        GridLayout {
            id: header
            readonly property real room: root.width - 24 - 8 - 16
            readonly property bool oneLine: room >= title.implicitWidth + count.implicitWidth + sortBy.implicitWidth
                                                    + (ofKind.visible ? ofKind.implicitWidth + 10 : 0)
                                                    + filterBox.Layout.minimumWidth + 4 * 10
            Layout.fillWidth: true
            Layout.rightMargin: 16
            columns: oneLine ? 3 : 2
            columnSpacing: 10
            rowSpacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    id: title
                    text: "Albums"
                    color: Theme.text
                    font.pixelSize: Theme.fontTitle
                    font.weight: Font.Bold
                }
                Text {
                    id: count
                    text: Library.albums.length === 0 && Library.loading ? "Loading…"
                          : Library.error.length > 0 ? Library.error : root.shown.length + " albums"
                    color: Theme.textFaint
                    font.pixelSize: Theme.fontBody
                    Layout.alignment: Qt.AlignBaseline
                }
                Item { Layout.fillWidth: true }
            }

            Flow {
                Layout.row: header.oneLine ? 0 : 1
                Layout.column: header.oneLine ? 1 : 0
                Layout.columnSpan: header.oneLine ? 1 : 2
                Layout.fillWidth: !header.oneLine
                spacing: 10

                Dropdown {
                    id: sortBy
                    implicitWidth: 156
                    textRole: "label"
                    model: [
                        { key: "name", label: "By name" },
                        { key: "artist", label: "By artist" },
                        { key: "year", label: "By year" },
                        { key: "added", label: "Recently added" },
                        { key: "starred", label: "Starred first" }
                    ]
                    currentIndex: Math.max(0, model.findIndex(o => o.key === root.sort))
                    onActivated: index => root.sort = model[index].key
                }
                Dropdown {
                    id: ofKind
                    visible: Session.eosFeatures
                    implicitWidth: 126
                    textRole: "label"
                    model: [
                        { key: "all", label: "All albums" },
                        { key: "physical", label: "Physical" },
                        { key: "virtual", label: "Virtual" }
                    ]
                    currentIndex: Math.max(0, model.findIndex(o => o.key === root.kind))
                    onActivated: index => root.kind = model[index].key
                }
            }

            Field {
                id: filterBox
                Layout.row: 0
                Layout.column: header.oneLine ? 2 : 1
                // Gives way before the title does.
                Layout.fillWidth: true
                Layout.minimumWidth: 140
                Layout.maximumWidth: implicitWidth
                placeholderText: "Filter albums"
                onTextEdited: root.filter = text
            }
        }

        AlbumGrid {
            Layout.fillWidth: true
            Layout.fillHeight: true
            albums: root.shown
        }
    }
}
