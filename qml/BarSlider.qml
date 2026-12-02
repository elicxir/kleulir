import QtQuick
import QtQuick.Controls.Basic
import Kleulir

// A thin bar with a round handle: the seek bar, the volume and the like. The handle
// shows while the pointer is on the bar, or always with `alwaysShowHandle`.
Slider {
    id: root
    property color fillColor: !enabled ? Theme.textFaint : hovered || pressed ? Theme.text : Theme.textDim
    // Filled from the middle, for a value whose neutral point is there (dB).
    property bool fromMiddle: false
    property bool alwaysShowHandle: false
    property int handleSize: 12

    implicitHeight: 20
    hoverEnabled: true

    background: Rectangle {
        x: root.leftPadding
        y: root.topPadding + root.availableHeight / 2 - height / 2
        width: root.availableWidth
        height: 4
        radius: 2
        color: Theme.hover
        Rectangle {
            readonly property real zero: root.fromMiddle ? parent.width / 2 : 0
            readonly property real at: root.visualPosition * parent.width
            x: Math.min(zero, at)
            width: Math.abs(at - zero)
            height: parent.height
            radius: 2
            color: root.fillColor
        }
    }
    handle: Rectangle {
        x: root.leftPadding + root.visualPosition * (root.availableWidth - width)
        y: root.topPadding + root.availableHeight / 2 - height / 2
        width: root.handleSize
        height: root.handleSize
        radius: width / 2
        color: Theme.text
        visible: root.enabled && (root.alwaysShowHandle || root.hovered || root.pressed)
    }
}
