import QtQuick
import QtQuick.Layouts
import Kleulir

// A few tracks in a compact grid of cover, title, album and length (an artist's picks).
// Double-click a row or click its cover to play these tracks from that one; right
// click opens the track menu. `menu` is a TrackMenu held outside any ListView.
GridLayout {
    id: root
    property var tracks: []
    property TrackMenu menu: null

    columns: width >= 640 ? 2 : 1
    columnSpacing: 16
    rowSpacing: 2

    Repeater {
        model: root.tracks
        delegate: Rectangle {
            id: cell
            required property var modelData
            required property int index
            readonly property bool isCurrent: Player.current !== null && Player.current.trackId === modelData.id
            readonly property bool hot: area.containsMouse
            // Shown with its main album (or its file's, by the setting).
            readonly property var shownAlbum: Player.albumFor(modelData, null)

            Layout.fillWidth: true
            Layout.preferredWidth: 0
            implicitHeight: 52
            radius: 4
            color: hot ? Qt.rgba(1, 1, 1, 0.06) : "transparent"

            function play() { Player.playTracks(root.tracks, null, index) }

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton && root.menu) {
                        root.menu.tracks = [cell.modelData]
                        root.menu.popup()
                    } else if (mouse.button === Qt.LeftButton && mouse.x < 52) {
                        // The cover: play from here, or pause and resume this one.
                        if (cell.isCurrent)
                            Player.toggle()
                        else
                            cell.play()
                    }
                }
                onDoubleClicked: mouse => {
                    if (mouse.button === Qt.LeftButton)
                        cell.play()
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 12
                spacing: 12

                Item {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    Cover {
                        anchors.fill: parent
                        title: cell.shownAlbum.title || cell.modelData.title
                        art: cell.shownAlbum.coverArt
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: cell.hot || cell.isCurrent
                        color: Qt.rgba(0, 0, 0, 0.5)
                        Icon {
                            anchors.centerIn: parent
                            name: cell.isCurrent && Player.playing ? "pause" : "play"
                            size: 18
                            color: cell.isCurrent ? Theme.accent : Theme.text
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: cell.modelData.title
                        color: cell.isCurrent ? Theme.accent : Theme.text
                        font.pixelSize: 14
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        text: cell.shownAlbum.title
                        color: Theme.textDim
                        font.pixelSize: Theme.fontSmall
                        elide: Text.ElideRight
                    }
                }

                Text {
                    text: Theme.time(cell.modelData.duration)
                    color: Theme.textDim
                    font.pixelSize: Theme.fontBody
                    font.features: { "tnum": 1 }
                }
            }
        }
    }
}
