import QtQuick
import QtQuick.Controls.Basic
import Kleulir

// A box that opens a list to choose one entry from. The model is a list of texts, or of
// objects with `textRole` naming the field to show.
ComboBox {
    id: root
    // The typeface an entry is written in, by its position: `index => family`. Without
    // one, every entry is in the app's own.
    property var familyOf: null

    function family(index) {
        return familyOf ? familyOf(index) : Qt.application.font.family
    }

    implicitWidth: 280
    implicitHeight: 32
    font.pixelSize: Theme.fontBody

    background: Rectangle {
        color: Theme.raised
        border.color: root.activeFocus || root.popup.visible ? Theme.accent : Theme.line
    }
    contentItem: Text {
        leftPadding: 10
        rightPadding: 28
        text: root.displayText
        color: Theme.text
        font.pixelSize: Theme.fontBody
        font.family: root.family(root.currentIndex)
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }
    indicator: Icon {
        x: root.width - width - 8
        y: (root.height - height) / 2
        name: "down"
        size: 16
        color: Theme.textDim
    }
    delegate: ItemDelegate {
        id: item
        required property var modelData
        required property int index
        width: root.width
        implicitHeight: 30
        highlighted: root.highlightedIndex === index
        background: Rectangle { color: item.highlighted ? Theme.hover : "transparent" }
        contentItem: Text {
            leftPadding: 4
            text: root.textRole.length > 0 ? item.modelData[root.textRole] : item.modelData
            color: item.index === root.currentIndex ? Theme.accent : Theme.text
            font.pixelSize: Theme.fontBody
            font.family: root.family(item.index)
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
    }
    popup: Popup {
        y: root.height
        width: root.width
        implicitHeight: Math.min(contentItem.implicitHeight + 2, 320)
        padding: 1
        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: root.popup.visible ? root.delegateModel : null
            currentIndex: root.highlightedIndex
            ScrollBar.vertical: ScrollBar {}
        }
        background: Rectangle {
            color: Theme.raised
            border.color: Theme.line
        }
    }
}
