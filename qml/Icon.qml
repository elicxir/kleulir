import QtQuick
import QtQuick.Shapes

// Monochrome icon drawn from path data on a 24x24 grid, so it takes any
// colour and stays sharp at any scale without image files.
Item {
    id: root
    property string name: ""
    property color color: "white"
    property real size: 18

    implicitWidth: size
    implicitHeight: size

    readonly property var paths: ({
        play: "M8 5v14l11-7z",
        pause: "M6 5h4v14H6zM14 5h4v14h-4z",
        previous: "M6 6h2v12H6zM9.5 12l8.5 6V6z",
        next: "M16 6h2v12h-2zM6 18l8.5-6L6 6z",
        volume: "M3 9v6h4l5 5V4L7 9H3zM14 7.97v8.05c1.48-.73 2.5-2.25 2.5-4.02 0-1.77-1.02-3.29-2.5-4.03zM14 3.23v2.06c2.89.86 5 3.54 5 6.71s-2.11 5.85-5 6.71v2.06c4.01-.91 7-4.49 7-8.77s-2.99-7.86-7-8.77z",
        mute: "M3 9v6h4l5 5V4L7 9H3zM16 9.4L17.4 8l2.1 2.1L21.6 8 23 9.4l-2.1 2.1L23 13.6 21.6 15l-2.1-2.1L17.4 15 16 13.6l2.1-2.1z",
        queue: "M4 6h16v2H4zM4 11h16v2H4zM4 16h10v2H4z",
        search: "M10 4a6 6 0 1 0 3.7 10.7l4.8 4.8 1.4-1.4-4.8-4.8A6 6 0 0 0 10 4zm0 2a4 4 0 1 1 0 8 4 4 0 0 1 0-8z",
        computer: "M2 4h20v13h-8v2h3v2H7v-2h3v-2H2zm2 2v9h16V6z",
        // A screen and a speaker: the devices that can play.
        devices: "M2 3h17v3h-2V5H4v9h8v2H9v2h3v2H5v-2h2v-2H2zM15 8h6a1 1 0 0 1 1 1v11a1 1 0 0 1-1 1h-6a1 1 0 0 1-1-1V9a1 1 0 0 1 1-1zm3 1.8a1 1 0 1 0 0 2 1 1 0 0 0 0-2zm0 4a2.6 2.6 0 1 0 0 5.2 2.6 2.6 0 0 0 0-5.2z",
        bars: "M4 13h3v7H4zM10.5 6h3v14h-3zM17 10h3v10h-3z",
        warning: "M12 2L1 21h22zm-1 7h2v6h-2zm0 8h2v2h-2z",
        device: "M7 3h10a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2zm5 3.5a1.5 1.5 0 1 0 0 3 1.5 1.5 0 0 0 0-3zm0 5.5a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z",
        add: "M11 5h2v6h6v2h-6v6h-2v-6H5v-2h6z",
        close: "M6.4 5L12 10.6 17.6 5 19 6.4 13.4 12 19 17.6 17.6 19 12 13.4 6.4 19 5 17.6 10.6 12 5 6.4z",
        up: "M12 8l6 6-1.4 1.4L12 10.8l-4.6 4.6L6 14z",
        down: "M12 16l-6-6 1.4-1.4L12 13.2l4.6-4.6L18 10z",
        back: "M14.6 6L16 7.4 11.4 12l4.6 4.6L14.6 18l-6-6z",
        open: "M5 5h6v2H7v10h10v-4h2v6H5zM13 5h6v6h-2V8.4l-5.3 5.3-1.4-1.4L15.6 7H13z",
        forward: "M9.4 6L8 7.4l4.6 4.6L8 16.6 9.4 18l6-6z",
        check: "M9 16.2L4.8 12l-1.4 1.4L9 19 21 7l-1.4-1.4z",
        more: "M6 10a2 2 0 1 0 0 4 2 2 0 0 0 0-4zm6 0a2 2 0 1 0 0 4 2 2 0 0 0 0-4zm6 0a2 2 0 1 0 0 4 2 2 0 0 0 0-4z",
        star: "M12 17.27L18.18 21l-1.64-7.03L22 9.24l-7.19-.61L12 2 9.19 8.63 2 9.24l5.46 4.73L5.82 21z",
        starOutline: "M22 9.24l-7.19-.62L12 2 9.19 8.63 2 9.24l5.46 4.73L5.82 21 12 17.27 18.18 21l-1.63-7.03L22 9.24zM12 15.4l-3.76 2.27 1-4.28-3.32-2.88 4.38-.38L12 6.1l1.71 4.04 4.38.38-3.32 2.88 1 4.28L12 15.4z",
        shuffle: "M10.59 9.17L5.41 4 4 5.41l5.17 5.17 1.42-1.41zM14.5 4l2.04 2.04L4 18.59 5.41 20 17.96 7.46 20 9.5V4h-5.5zm.33 9.41l-1.41 1.41 3.13 3.13L14.5 20H20v-5.5l-2.04 2.04-3.13-3.13z",
        repeat: "M7 7h10v3l4-4-4-4v3H5v6h2V7zm10 10H7v-3l-4 4 4 4v-3h12v-6h-2v4z",
        repeatOne: "M7 7h10v3l4-4-4-4v3H5v6h2V7zm10 10H7v-3l-4 4 4 4v-3h12v-6h-2v4zm-4-2V9h-1l-2 1v1h1.5v4H13z",
        playNext: "M4 6h10v2H4zM4 11h10v2H4zM4 16h6v2H4zM16 11v8l6-4z",
        // An arrow round a "10": back and forward in the track by ten seconds.
        back10: "M12 5V1L7 6l5 5V7c3.31 0 6 2.69 6 6s-2.69 6-6 6-6-2.69-6-6H4c0 4.42 3.58 8 8 8s8-3.58 8-8-3.58-8-8-8zM9.9 10.5h.9v5h-.9v-3.9l-.9.3v-.8zM13.5 10.5a1.5 1.5 0 0 1 1.5 1.5v2a1.5 1.5 0 0 1-3 0v-2a1.5 1.5 0 0 1 1.5-1.5zm0 .9a.6.6 0 0 0-.6.6v2a.6.6 0 0 0 1.2 0v-2a.6.6 0 0 0-.6-.6z",
        forward10: "M12 5V1l5 5-5 5V7c-3.31 0-6 2.69-6 6s2.69 6 6 6 6-2.69 6-6h2c0 4.42-3.58 8-8 8s-8-3.58-8-8 3.58-8 8-8zM9.9 10.5h.9v5h-.9v-3.9l-.9.3v-.8zM13.5 10.5a1.5 1.5 0 0 1 1.5 1.5v2a1.5 1.5 0 0 1-3 0v-2a1.5 1.5 0 0 1 1.5-1.5zm0 .9a.6.6 0 0 0-.6.6v2a.6.6 0 0 0 1.2 0v-2a.6.6 0 0 0-.6-.6z"
    })

    Shape {
        anchors.centerIn: parent
        width: 24
        height: 24
        scale: root.size / 24
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: "transparent"
            fillColor: root.color
            fillRule: ShapePath.OddEvenFill
            PathSvg { path: root.paths[root.name] || "" }
        }
    }
}
