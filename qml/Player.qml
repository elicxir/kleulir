pragma Singleton
import QtQuick
import Kleulir

// The queue and the transport, as the pages use them. The queue itself and the
// playing are Playback's (libeos' Player): on an eos server they are shared with the
// user's other devices, one of which makes the sound. This adds what the pages show
// for each entry (title, artist, the album it is shown with, cover, length).
//
// Shuffle is not a mode: enqueueShuffled() puts tracks in in a random order.
// Repeat is the user's, shared like the queue on an eos server (any device sets it;
// the playing one plays by it); elsewhere it is this device's own.
QtObject {
    id: root

    readonly property bool playing: Playback.playing
    readonly property real position: Playback.position   // seconds
    readonly property real volume: Playback.volume / 100   // 0..1
    readonly property bool muted: Playback.muted
    readonly property int currentIndex: Playback.currentIndex
    readonly property string repeat: Playback.repeat
    property int revision: 0           // bumped when the queue model changes

    property ListModel queue: ListModel {}

    readonly property var current: {
        revision
        return currentIndex >= 0 && currentIndex < queue.count ? queue.get(currentIndex) : null
    }
    readonly property real duration: current ? current.duration : 0

    // The album each track was last queued from here (for App.queueCover "played"), by
    // id. Queued from somewhere that is no album (picks, a playlist, a search), it has none.
    property var playedFrom: ({})

    // ---- entries -----------------------------------------------------------

    // The album a track is shown with, as { id, title, coverArt }: its name, link and
    // cover agree. `album` is where it was played from, or null. By App.queueCover:
    //   "played"  that album, else the main album
    //   "main"    the main album: the one chosen for it (on its page), else the first
    //             virtual album it is on (eos says which) that has a cover, else the
    //             album its file is in
    //   "own"     the album its file is in
    function albumFor(track, album) {
        const own = {
            id: track.albumId || (album ? album.id : "") || "",
            title: track.album || (album ? album.title : "") || "",
            coverArt: track.coverArt || (album ? album.coverArt : "") || ""
        }
        if (App.queueCover === "own")
            return own
        if (App.queueCover === "played" && album && album.coverArt)
            return { id: album.id, title: album.title, coverArt: album.coverArt }
        Library.mainAlbumRevision   // a choice made here since the track was loaded
        const chosen = Library.mainAlbumOf(track.id || "", track.mainAlbumId || "")
        if (chosen.length > 0) {
            const m = Library.albumById(chosen)
            if (m.id)
                return { id: m.id, title: m.title, coverArt: m.coverArt || own.coverArt }
        }
        for (const id of (track.virtualAlbumIds || [])) {
            const v = Library.albumById(id)
            if (v.coverArt)
                return { id: v.id, title: v.title, coverArt: v.coverArt }
        }
        return own
    }

    // One queue entry as the queue panel and the player bar show it. A track not
    // known yet (another device added it) shows empty until the server has told.
    function entryFor(entry) {
        const track = Playback.track(entry.trackId)
        const known = track.id !== undefined
        const shown = known ? albumFor(track, root.playedFrom[entry.trackId] || null) : { id: "", title: "", coverArt: "" }
        return {
            uid: entry.entryId, entryId: entry.entryId, trackId: entry.trackId,
            title: known ? track.title : "", artist: known ? track.artist : "",
            artistId: known ? (track.artistId || "") : "",
            artistName: known ? (track.artistName || track.artist || "") : "",
            duration: known ? track.duration : 0,
            album: shown.title, albumId: shown.id, coverArt: shown.coverArt,
            gain: known ? (track.gain || 0) : 0
        }
    }

    // The model from Playback's queue: changed in place while the entries are the
    // same ones in the same order (the view keeps its place), built again otherwise.
    function rebuild() {
        const q = Playback.queue
        let same = q.length === queue.count
        for (let i = 0; same && i < q.length; ++i)
            same = queue.get(i).entryId === q[i].entryId
        if (same) {
            for (let i = 0; i < q.length; ++i)
                queue.set(i, entryFor(q[i]))
        } else {
            queue.clear()
            for (const e of q)
                queue.append(entryFor(e))
        }
        ++revision
    }

    // What the pages pass in is kept, so the queue can show it.
    function remember(tracks, album) {
        Playback.remember(tracks)
        for (const t of tracks) {
            if (album)
                root.playedFrom[t.id] = album
            else
                delete root.playedFrom[t.id]   // not the album it was played from before
        }
    }

    function idsOf(tracks) { return tracks.map(t => t.id) }

    // A copy of `list` in a random order.
    function shuffled(list) {
        const out = list.slice()
        for (let i = out.length - 1; i > 0; --i) {
            const j = Math.floor(Math.random() * (i + 1))
            const swap = out[i]
            out[i] = out[j]
            out[j] = swap
        }
        return out
    }

    // ---- playback ----------------------------------------------------------

    function toggle() { Playback.toggle() }
    function next() { Playback.next() }
    function previous() { Playback.previous() }
    function seek(seconds) { Playback.seek(Math.max(0, Math.min(seconds, duration > 0 ? duration : seconds))) }
    // Moves by `seconds` within the track (negative: back). Past its end is the next track.
    function skip(seconds) {
        const to = position + seconds
        if (seconds > 0 && duration > 0 && to >= duration)
            next()
        else
            seek(to)
    }
    function setVolume(v) { Playback.setVolume(Math.round(v * 100)) }
    function setMuted(m) { Playback.setMuted(m) }
    function cycleRepeat() {
        Playback.setRepeat(repeat === "off" ? "all" : repeat === "all" ? "one" : "off")
    }
    function jump(index) {
        if (index >= 0 && index < queue.count)
            Playback.jump(queue.get(index).entryId)
    }

    // ---- queue edits -------------------------------------------------------

    function playTracks(tracks, album, startIndex) {
        if (tracks.length === 0)
            return
        remember(tracks, album)
        Playback.playTracks(idsOf(tracks), startIndex || 0)
    }

    function playAlbum(album, startIndex) {
        playTracks(album.tracks, album, startIndex)
    }

    // Appends.
    function enqueueMany(tracks, album) {
        if (tracks.length === 0)
            return
        remember(tracks, album)
        Playback.append(idsOf(tracks))
    }

    // What a Play, a Play next or an Add to queue button does: clicked, in order; held
    // down, in a random order.
    function playAll(tracks, album, inRandomOrder) {
        playTracks(inRandomOrder ? shuffled(tracks) : tracks, album, 0)
    }
    function playNextAll(tracks, album, inRandomOrder) {
        playNextMany(inRandomOrder ? shuffled(tracks) : tracks, album)
    }
    function enqueueAll(tracks, album, inRandomOrder) {
        enqueueMany(inRandomOrder ? shuffled(tracks) : tracks, album)
    }

    // Appends the tracks in a random order.
    function enqueueShuffled(tracks, album) {
        enqueueMany(shuffled(tracks), album)
    }

    // Inserts right after the current track, in the given order.
    function playNextMany(tracks, album) {
        if (tracks.length === 0)
            return
        remember(tracks, album)
        Playback.playNext(idsOf(tracks))
    }

    function enqueue(track, album) { enqueueMany([track], album) }
    function playNext(track, album) { playNextMany([track], album) }

    function removeAt(index) {
        if (index >= 0 && index < queue.count)
            Playback.remove(queue.get(index).entryId)
    }

    function move(from, to) {
        if (from === to || from < 0 || to < 0 || from >= queue.count || to >= queue.count)
            return
        const id = queue.get(from).entryId
        queue.move(from, to, 1)   // shown at once; the server's order follows
        Playback.move(id, to)
    }

    // Moves an entry to right after the current one.
    function moveNext(index) {
        if (index === currentIndex)
            return
        move(index, index < currentIndex ? currentIndex : currentIndex + 1)
    }

    function clear() { Playback.clear() }

    // ---- following Playback ------------------------------------------------

    property Connections playbackEvents: Connections {
        target: Playback
        function onQueueChanged() { root.rebuild() }
        function onTracksChanged() { root.rebuild() }
    }
    // The album shown for each entry depends on these.
    property Connections albumEvents: Connections {
        target: Library
        function onMainAlbumsChanged() { root.rebuild() }
    }
    property Connections appEvents: Connections {
        target: App
        function onChanged() { root.rebuild() }
    }

    Component.onCompleted: rebuild()
}
