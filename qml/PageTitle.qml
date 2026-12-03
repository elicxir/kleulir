import QtQuick
import QtQuick.Layouts
import Kleulir

// The title of a page about one thing (a work, an artist): what it is, its name, and a
// line about it. Until the page has loaded that line says so, and when the load failed
// it is the error.
ColumnLayout {
    id: root
    property string kicker: ""          // "WORK", "ARTIST"
    property string title: ""
    property string detail: ""          // "12 tracks · 3 albums"
    property bool loaded: true
    property string error: ""

    spacing: 4

    Kicker {
        text: root.kicker
    }
    CopyText {
        Layout.fillWidth: true
        text: root.title
        font.pixelSize: Theme.fontHeadline
        font.weight: Font.Bold
    }
    Text {
        Layout.fillWidth: true
        text: !root.loaded ? "Loading…" : root.error.length > 0 ? root.error : root.detail
        color: root.error.length > 0 ? Theme.estimated : Theme.textDim
        font.pixelSize: Theme.fontBody
        elide: Text.ElideRight
    }
}
