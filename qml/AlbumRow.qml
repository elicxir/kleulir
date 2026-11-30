import QtQuick
import QtQuick.Controls.Basic
import Kleulir

// One horizontal row of album covers (search results, starred albums, an artist's
// albums). It scrolls sideways; page(-1) / page(1) move it by about a screenful, for
// arrow buttons a page puts beside its heading (canLeft / canRight say when).
ListView {
    id: row
    property var albums: []
    // Under the title: the year instead of the artist, where the artist is the page's own.
    property bool showYear: false

    readonly property bool canLeft: contentX > originX + 1
    readonly property bool canRight: contentX < originX + contentWidth - width - 1
    function page(direction) {
        const step = Math.max(156, Math.floor(width / 156) * 156)   // whole cards
        const target = Math.max(originX, Math.min(originX + contentWidth - width, contentX + direction * step))
        slide.to = target
        slide.restart()
    }
    NumberAnimation {
        id: slide
        target: row
        property: "contentX"
        duration: 220
        easing.type: Easing.OutCubic
    }

    implicitHeight: 196
    orientation: ListView.Horizontal
    spacing: 16
    clip: true
    model: albums
    boundsBehavior: Flickable.StopAtBounds

    delegate: Item {
        id: card
        required property var modelData
        width: 140
        height: row.height

        Column {
            width: parent.width
            spacing: 4
            z: 1    // the artist's name takes its own click, over the card's
            Cover {
                width: 140
                height: 140
                title: card.modelData.title
                art: card.modelData.coverArt
                shadow: cardArea.containsMouse || artistLink.hovered
            }
            Text {
                width: parent.width
                topPadding: 4
                text: card.modelData.title
                color: Theme.text
                font.pixelSize: Theme.fontBody
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
            LinkText {
                id: artistLink
                width: parent.width
                text: row.showYear ? (card.modelData.year > 0 ? card.modelData.year : "") : card.modelData.artist
                linked: !row.showYear && !!card.modelData.artistId
                font.pixelSize: Theme.fontSmall
                onClicked: Nav.openArtist(card.modelData.artistId, card.modelData.artist)
            }
        }
        MouseArea {
            id: cardArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Nav.openAlbum(card.modelData)
        }
    }
}
