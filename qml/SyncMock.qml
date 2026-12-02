import QtQuick
import Kleulir

// Stand-in for the shared remote control (libeos' SyncClient / Player) until it is
// wired up: made only by `--demo-sync=<scene>[,open]` (Demo.qml), so the device
// picker and the banner can be looked at and clicked through. Its shape is the one
// the real object is meant to have, so the UI should carry over.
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

    function transfer(id) {
        if (status === "connected")
            activeId = id
    }
    function setVolume(volume) {
        devices = devices.map(d => d.id === activeId ? Object.assign({}, d, { volume: volume, muted: false }) : d)
    }
}
