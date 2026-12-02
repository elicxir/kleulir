import QtQuick
import Kleulir

// The shared remote control as the device picker and the banner read it, from
// Playback (libeos' Player). SyncMock.qml has the same shape with made-up devices.
QtObject {
    id: root

    // Nothing is shared on a plain OpenSubsonic server or in a screenshot run.
    readonly property bool available: Playback.ready && Playback.connection !== "local"
                                      && Playback.connection !== "stopped"
    // connected, connecting (also: waiting to try again), unauthorized, unsupported
    readonly property string status: Playback.connection
    // Where the shared state lives, as people know the server: its host and port.
    readonly property string server: Session.serverUrl.replace(/^[a-z]+:\/\//, "").replace(/\/+$/, "")
    // `--demo-picker`: the device picker opens at start, for a screenshot.
    readonly property bool openAtStart: Qt.application.arguments.indexOf("--demo-picker") >= 0

    // Each {id, name, client, connected, active, self, volume, muted}.
    readonly property var devices: Playback.devices
    readonly property string thisId: (devices.find(d => d.self) || { id: "" }).id
    readonly property var active: devices.find(d => d.active) || null
    readonly property string activeId: active ? active.id : ""
    // Another device makes the sound; this one sends commands.
    readonly property bool remote: active !== null && !active.self
    readonly property bool shared: Playback.shared
    // The playing device is playing, not paused.
    readonly property bool playing: Playback.playing

    function transfer(id) { Playback.transferTo(id) }
    // The playing device's volume, wherever that is.
    function setVolume(volume) { Playback.setVolume(volume) }
}
