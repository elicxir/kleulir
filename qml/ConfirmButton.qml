import QtQuick
import Kleulir

// A button for what cannot be taken back (Delete): the first click only asks, by
// changing its label to `confirmText`; the second one is `confirmed`. Moving the pointer
// away takes the first click back.
IconButton {
    id: root
    property string label: ""
    property string confirmText: "Click again"
    property bool armed: false
    signal confirmed()

    text: armed ? confirmText : label
    onClicked: {
        if (armed)
            confirmed()
        else
            armed = true
    }
    onHoveredChanged: if (!hovered) armed = false
}
