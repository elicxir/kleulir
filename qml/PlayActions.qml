import QtQuick
import QtQuick.Layouts
import Kleulir

// What a heading offers for the tracks under it: play them, play them next, add them to
// the queue. Held down, each takes the tracks in a random order.
RowLayout {
    id: root
    property var tracks: []
    property var album: null            // set when the tracks are one album's
    property string playLabel: "Play all"

    spacing: 12

    IconButton {
        text: root.playLabel
        labelSize: Theme.fontSmall
        implicitHeight: 26
        enabled: root.tracks.length > 0
        holdToShuffle: true
        onActivated: shuffled => Player.playAll(root.tracks, root.album, shuffled)
    }
    IconButton {
        text: "Play next"
        labelSize: Theme.fontSmall
        implicitHeight: 26
        enabled: root.tracks.length > 0
        holdToShuffle: true
        onActivated: shuffled => Player.playNextAll(root.tracks, root.album, shuffled)
    }
    IconButton {
        text: "Add to queue"
        labelSize: Theme.fontSmall
        implicitHeight: 26
        enabled: root.tracks.length > 0
        holdToShuffle: true
        onActivated: shuffled => Player.enqueueAll(root.tracks, root.album, shuffled)
    }
}
