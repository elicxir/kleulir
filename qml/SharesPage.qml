import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// The user's share links: what each is of, how often it was opened and until when it
// works, with its description, its expiry and the link itself to change, copy or delete.
Item {
    id: root

    // Asked when the page opens, and once the session is there if it was not yet.
    readonly property bool ready: Session.state === Session.Ready
    onReadyChanged: if (ready) Server.refreshShares()
    Component.onCompleted: if (ready) Server.refreshShares()

    // An ISO 8601 time as a date, "" for none.
    function day(iso) {
        return iso.length > 0 ? new Date(iso).toLocaleDateString(Qt.locale(), Locale.ShortFormat) : ""
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.topMargin: 20
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: "Share links"
                color: Theme.text
                font.pixelSize: Theme.fontTitle
                font.weight: Font.Bold
            }
            Text {
                text: Server.shares.length + " links"
                color: Theme.textFaint
                font.pixelSize: Theme.fontBody
                Layout.alignment: Qt.AlignBaseline
            }
            Item { Layout.fillWidth: true }
        }

        Text {
            visible: Server.shares.length === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            text: Server.sharesError.length > 0 ? Server.sharesError
                  : "No share links yet. Right-click tracks or an album, or open a playlist, and choose Create share link: whoever has the link can play them in a browser, without an account."
            color: Server.sharesError.length > 0 ? Theme.estimated : Theme.textFaint
            font.pixelSize: 14
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            wrapMode: Text.Wrap
        }

        // How long a link works, counted from now.
        PopupMenu {
            id: expiryMenu
            property string shareId: ""
            PopupMenuItem { text: "Expires in a day"; onTriggered: Server.setShareExpiry(expiryMenu.shareId, 1) }
            PopupMenuItem { text: "Expires in a week"; onTriggered: Server.setShareExpiry(expiryMenu.shareId, 7) }
            PopupMenuItem { text: "Expires in a month"; onTriggered: Server.setShareExpiry(expiryMenu.shareId, 30) }
            PopupMenuItem { text: "Never expires"; onTriggered: Server.setShareExpiry(expiryMenu.shareId, 0) }
        }

        ListView {
            id: list
            visible: Server.shares.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            model: Server.shares
            ScrollBar.vertical: ScrollBar {}

            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool expired: modelData.expires.length > 0 && new Date(modelData.expires) < new Date()
                // What it is of, where it was given no description.
                readonly property string contents: modelData.songCount > 1
                        ? modelData.firstTitle + " and " + (modelData.songCount - 1) + " more"
                        : modelData.firstTitle

                width: list.width - 12
                height: column.implicitHeight + 16
                color: Qt.rgba(1, 1, 1, 0.03)

                ColumnLayout {
                    id: column
                    x: Theme.gap
                    y: 8
                    width: parent.width - 2 * Theme.gap
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.gap

                        TextField {
                            id: description
                            Layout.fillWidth: true
                            implicitHeight: 30
                            leftPadding: 8
                            text: row.modelData.description
                            placeholderText: row.contents
                            placeholderTextColor: Theme.textDim
                            color: Theme.text
                            font.pixelSize: 14
                            maximumLength: 200
                            selectByMouse: true
                            onEditingFinished: {
                                if (text.trim() !== row.modelData.description)
                                    Server.setShareDescription(row.modelData.id, text.trim())
                            }
                            background: Rectangle {
                                color: description.activeFocus ? Theme.raised : "transparent"
                                border.color: description.activeFocus ? Theme.accent : description.hovered ? Theme.line : "transparent"
                            }
                        }
                        IconButton {
                            text: "Copy link"
                            labelSize: Theme.fontSmall
                            implicitHeight: 28
                            onClicked: {
                                App.copyText(row.modelData.url)
                                Server.notice("Share link copied")
                            }
                        }
                        IconButton {
                            text: "Expiry"
                            labelSize: Theme.fontSmall
                            implicitHeight: 28
                            onClicked: {
                                expiryMenu.shareId = row.modelData.id
                                expiryMenu.popup()
                            }
                        }
                        // Two clicks, so a link in use is not lost to a slip.
                        IconButton {
                            id: deleteButton
                            property bool armed: false
                            text: armed ? "Click again to delete" : "Delete"
                            labelSize: Theme.fontSmall
                            implicitHeight: 28
                            onClicked: {
                                if (armed)
                                    Server.deleteShare(row.modelData.id)
                                else
                                    armed = true
                            }
                            onHoveredChanged: if (!hovered) armed = false
                        }
                    }
                    CopyText {
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        text: row.modelData.url
                        color: Theme.textDim
                        font.pixelSize: Theme.fontSmall
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        text: [modelData.songCount + (modelData.songCount === 1 ? " track" : " tracks"),
                               "made " + root.day(row.modelData.created),
                               row.modelData.visitCount > 0
                               ? "opened " + row.modelData.visitCount + (row.modelData.visitCount === 1 ? " time" : " times")
                                 + (row.modelData.lastVisited.length > 0 ? ", last " + root.day(row.modelData.lastVisited) : "")
                               : "not opened yet",
                               row.expired ? "expired " + root.day(row.modelData.expires)
                               : row.modelData.expires.length > 0 ? "works until " + root.day(row.modelData.expires)
                               : "never expires"].join(" · ")
                        color: row.expired ? Theme.estimated : Theme.textFaint
                        font.pixelSize: Theme.fontSmall
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
