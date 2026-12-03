import QtQuick
import Kleulir

// What a cover carries when its album is starred: a star in its top right corner. Goes
// inside the cover, with the album's id.
Rectangle {
    property string albumId: ""

    visible: Library.starRevision >= 0 && albumId.length > 0 && Library.isStarred(albumId)
    anchors.right: parent.right
    anchors.top: parent.top
    width: 22
    height: 22
    color: Qt.rgba(0, 0, 0, 0.6)

    Icon {
        anchors.centerIn: parent
        name: "star"
        size: 14
        color: Theme.text
    }
}
