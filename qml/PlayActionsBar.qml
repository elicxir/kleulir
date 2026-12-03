import QtQuick
import Kleulir

// The buttons under the title of an album or a playlist: Play, Play next, Add to queue.
// Held down, each takes the tracks in a random order. What a page adds (a star, Share,
// Rename) goes inside and follows them; on more rows where the window is narrow.
Flow {
    id: root
    property var tracks: []
    property var album: null            // set when the tracks are one album's

    spacing: Theme.gap

    PlayButton {
        enabled: root.tracks.length > 0
        holdToShuffle: true
        onActivated: shuffled => Player.playAll(root.tracks, root.album, shuffled)
    }
    OutlineButton {
        glyph: "playNext"
        text: "Play next"
        enabled: root.tracks.length > 0
        holdToShuffle: true
        onActivated: shuffled => Player.playNextAll(root.tracks, root.album, shuffled)
    }
    OutlineButton {
        glyph: "add"
        text: "Add to queue"
        enabled: root.tracks.length > 0
        holdToShuffle: true
        onActivated: shuffled => Player.enqueueAll(root.tracks, root.album, shuffled)
    }
}
