import QtQuick
import QtQuick.Layouts
import Kleulir

// What follows the pointer while a track is dragged: a copy of its row, over everything
// else in the window. Keep one outside any list, with the window's content item as its
// parent, so its x and y are the window's.
//
// Where the row belongs (its list) it is the whole row, held where it was picked up.
// Away from there, with `compact`, it is a small tag beside the pointer, so what it is
// dropped on stays in sight.
//
// pickUp() starts a drag, moveTo() follows the pointer and letGo() ends it. What takes
// the track is a DropArea with the key "kleulir/tracks" (a playlist in the sidebar): it
// reads `trackIds` and `title` from the drop's source, which is this.
Rectangle {
    id: root
    property var trackIds: []
    property string title: ""
    property string artist: ""
    property string album: ""
    property string coverArt: ""
    property bool compact: false
    // Where in the row the pointer holds it, and the pointer.
    property real grabX: 0
    property real grabY: 0
    property real pointerX: 0
    property real pointerY: 0
    property real rowWidth: 0

    // `entry` has title, artist, album and coverArt; `x` and `y` are the pointer's.
    function pickUp(ids, entry, width, holdX, holdY, x, y) {
        trackIds = ids
        title = entry.title
        artist = entry.artist
        album = entry.album
        coverArt = entry.coverArt
        rowWidth = width
        grabX = holdX
        grabY = holdY
        moveTo(x, y)
        root.Drag.active = true
    }
    function moveTo(x, y) {
        pointerX = x
        pointerY = y
    }
    // True when something took the track. Without `commit` the drag is called off.
    function letGo(commit) {
        if (!root.Drag.active)
            return false
        if (commit)
            return root.Drag.drop() !== Qt.IgnoreAction
        root.Drag.cancel()
        return false
    }

    Drag.keys: ["kleulir/tracks"]
    Drag.hotSpot.x: compact ? -14 : grabX
    Drag.hotSpot.y: compact ? -16 : grabY

    visible: Drag.active
    z: 1000
    x: pointerX - Drag.hotSpot.x
    y: pointerY - Drag.hotSpot.y
    width: compact ? Math.min(240, Math.ceil(titleSize.advanceWidth) + 22 + 2 * Theme.gap + 12) : rowWidth
    height: compact ? 34 : 52
    radius: 4
    color: Theme.raised
    border.color: Theme.hover
    opacity: 0.94

    // Asked apart from the text below: once that one is cut short, it says it is short.
    TextMetrics {
        id: titleSize
        text: root.title
        font.pixelSize: Theme.fontBody
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.gap
        anchors.rightMargin: Theme.gap
        spacing: 10

        Cover {
            Layout.preferredWidth: root.compact ? 22 : 36
            Layout.preferredHeight: root.compact ? 22 : 36
            title: root.album
            art: root.coverArt
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Text {
                Layout.fillWidth: true
                text: root.title
                color: Theme.text
                font.pixelSize: Theme.fontBody
                elide: Text.ElideRight
            }
            Text {
                visible: !root.compact
                Layout.fillWidth: true
                text: root.artist
                color: Theme.textDim
                font.pixelSize: Theme.fontSmall
                elide: Text.ElideRight
            }
        }
    }
}
