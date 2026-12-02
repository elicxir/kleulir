import QtQuick
import Kleulir

// Made-up devices for the device picker and the banner, in the shape of SyncLive.qml
// (the real one): made only by `--demo-sync=<scene>[,open]` (Demo.qml), so every
// case can be looked at and clicked through without other devices at hand.
//
//   here     this computer plays; a Pi and a laptop are known
//   remote   the Pi plays; this computer is its remote control
//   lost     the Pi plays but has lost its connection
//   offline  this computer plays but can't reach the server
//   open     (added with a comma) opens the device picker at start
QtObject {
    id: root
    required property string scene
    readonly property bool openAtStart: scene.split(",").indexOf("open") >= 0
    readonly property string base: scene.split(",")[0]

    // connected, connecting (also: waiting to try again), unauthorized, unsupported
    property string status: base === "offline" ? "connecting" : "connected"
    property string server: "nas:4540"
    readonly property string thisId: "pc-desktop"
    property string activeId: base === "remote" || base === "lost" ? "pi-living" : thisId

    property var devices: [
        { id: "pc-desktop", name: "Desktop", client: "kleulir", connected: true, volume: 72, muted: false },
        { id: "pi-living", name: "Living room", client: "eos-pi", connected: base !== "lost", volume: 45, muted: false },
        { id: "pc-laptop", name: "Laptop", client: "kleulir", connected: false, volume: 100, muted: false }
    ]

    readonly property var active: devices.find(d => d.id === activeId) || null
    // Another device makes the sound; this one sends commands.
    readonly property bool remote: active !== null && active.id !== thisId
    readonly property bool shared: devices.some(d => d.id !== thisId && d.connected)
    property bool playing: true

    function transfer(id) {
        if (status === "connected")
            activeId = id
    }
    function forget(id) {
        devices = devices.filter(d => d.id !== id || d.connected || d.id === activeId)
    }
    function setVolume(volume) {
        devices = devices.map(d => d.id === activeId ? Object.assign({}, d, { volume: volume, muted: false }) : d)
    }
}
