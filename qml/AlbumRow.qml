import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Window
import Kleulir

// One horizontal row of album covers (search results, starred albums, an artist's
// albums). It scrolls sideways; page(-1) / page(1) move it by about a screenful, for
// arrow buttons a page puts beside its heading (canLeft / canRight say when).
// With `autoScroll` it also moves on by one album by itself when left alone (no pointer on
// it, no scrolling, no arrow clicked for a while), and goes back to the start at the end.
ListView {
    id: row
    property var albums: []
    // Under the title: the year instead of the artist, where the artist is the page's own.
    property bool showYear: false
    // A star on the covers of starred albums (not where every album is one).
    property bool markStarred: true
    // The side of a cover at the usual size, and at the chosen one (Settings → Display);
    // a card is that wide, and its titles go under it.
    property int cardSize: 140
    readonly property int side: Math.round(cardSize * App.albumSize)
    readonly property int pitch: side + spacing   // a card and the space after it

    readonly property bool canLeft: contentX > originX + 1
    readonly property bool canRight: contentX < originX + contentWidth - width - 1
    property bool autoScroll: false
    property int autoInterval: 3000

    function page(direction) {
        if (idle.running)
            idle.restart()
        const step = Math.max(pitch, Math.floor(width / pitch) * pitch)   // whole cards
        const target = Math.max(originX, Math.min(originX + contentWidth - width, contentX + direction * step))
        slide.to = target
        slide.duration = 220
        slide.restart()
    }
    // One album on, lined up on a card's edge (the arrows may have left it between two).
    function step() {
        const end = originX + contentWidth - width
        const next = originX + (Math.floor((contentX - originX) / pitch + 0.01) + 1) * pitch
        slide.to = Math.min(end, next)
        slide.duration = 450
        slide.restart()
    }
    readonly property bool onScreen: Window.window ? Window.window.visible && Window.window.visibility !== Window.Minimized : true
    HoverHandler { id: hover }
    Timer {
        id: idle
        interval: row.autoInterval
        repeat: true
        // Stopping and starting again counts from zero: being looked at or scrolled puts it off.
        running: row.autoScroll && row.visible && row.onScreen && (row.canLeft || row.canRight)
                 && !hover.hovered && !row.moving
        onTriggered: {
            if (row.canRight) {
                row.step()
            } else {
                slide.to = row.originX
                slide.duration = 600
                slide.restart()
            }
        }
    }
    NumberAnimation {
        id: slide
        target: row
        property: "contentX"
        duration: 220
        easing.type: Easing.OutCubic
    }

    implicitHeight: side + 56
    orientation: ListView.Horizontal
    spacing: 16
    clip: true
    model: albums
    boundsBehavior: Flickable.StopAtBounds

    delegate: Item {
        id: card
        required property var modelData
        width: row.side
        height: row.height

        Column {
            width: parent.width
            spacing: 4
            z: 1    // the artist's name takes its own click, over the card's
            Cover {
                width: row.side
                height: row.side
                title: card.modelData.title
                art: card.modelData.coverArt
                shadow: cardArea.containsMouse || artistLink.hovered

                StarMark {
                    albumId: row.markStarred ? card.modelData.id : ""
                }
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
