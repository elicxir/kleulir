import QtQuick
import Kleulir

// A song's rating as five stars: pointing previews, a click sets it, and a click on the
// rating it already has takes it away.
Row {
    id: root
    property string songId: ""
    property int known: 0           // the song's `rating`, as its data had it
    property real size: 16
    property real cellHeight: size + 4

    readonly property int rating: {
        return Library.ratingRevision >= 0 && songId.length > 0 ? Library.ratingOf(songId, known) : 0
    }
    property int hovered: 0         // the star under the pointer, 1..5

    spacing: 0

    Repeater {
        model: 5
        delegate: Item {
            id: cell
            required property int index
            readonly property int value: index + 1
            readonly property bool lit: root.hovered > 0 ? value <= root.hovered : value <= root.rating
            width: root.size + 4
            height: root.cellHeight

            Icon {
                anchors.centerIn: parent
                name: cell.lit ? "star" : "starOutline"
                size: root.size
                color: cell.lit ? (root.hovered > 0 ? Theme.text : Theme.textDim) : Theme.textFaint
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.hovered = cell.value
                onExited: if (root.hovered === cell.value) root.hovered = 0
                onClicked: Library.setRating([root.songId], cell.value === root.rating ? 0 : cell.value)
            }
        }
    }
}
