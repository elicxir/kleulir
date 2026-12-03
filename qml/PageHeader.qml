import QtQuick
import QtQuick.Layouts
import Kleulir

// The top of a page that is one TrackList: what goes inside is laid out in a column,
// above the songs. Use it as the list's `header`; with the list's headerPositioning at
// ListView.OverlayHeader it stays put while the songs scroll beneath it.
Rectangle {
    id: root
    default property alias content: layout.data
    property alias spacing: layout.spacing
    property real topPadding: 20
    property real bottomPadding: 8

    // The list it heads: as wide as its rows.
    readonly property TrackList list: ListView.view as TrackList
    width: list ? list.width - list.sideMargin : 0
    height: layout.implicitHeight + topPadding + bottomPadding
    z: 3  // above the rows and the section headings
    color: Theme.panel

    ColumnLayout {
        id: layout
        y: root.topPadding
        width: parent.width
        spacing: 14
    }
}
