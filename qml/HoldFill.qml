import QtQuick
import QtQuick.Controls.Basic
import Kleulir

// Holding a button down instead of clicking it: after a moment this fills across the
// button from the left, and once it is full `fired` is emitted. The click that comes on
// release is then not one: `fired` stays true until the next press, for the button to
// tell. Goes in the button's background, under its label.
Rectangle {
    id: root
    required property AbstractButton button
    property bool active: true
    property bool fired: false
    property real progress: 0
    // Showing, or about to: the button may change its icon.
    readonly property bool holding: progress > 0
    signal held()

    anchors.left: parent.left
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    width: parent.width * progress
    color: Qt.alpha(Theme.accent, 0.55)

    Connections {
        target: root.button
        function onPressedChanged() {
            if (!root.active)
                return
            if (root.button.pressed) {
                root.fired = false
                fill.restart()
            } else {
                fill.stop()
                root.progress = 0
            }
        }
    }
    SequentialAnimation {
        id: fill
        // A click is over before this: nothing shows for it.
        PauseAnimation { duration: 160 }
        NumberAnimation { target: root; property: "progress"; from: 0; to: 1; duration: 520; easing.type: Easing.InOutQuad }
        ScriptAction {
            script: {
                root.fired = true
                root.held()
            }
        }
    }
}
