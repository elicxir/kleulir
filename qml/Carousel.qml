import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Window
import Kleulir

// Albums one at a time, large, moving on to the next by themselves (the Overview's top).
// Each slide is the cover over a blurred copy of itself, with the title, the artist and
// Play / Add to queue / Open (held down, Play and Add to queue shuffle). It waits while the pointer is on it or the window is out of sight; the
// marks at the bottom right show which slide this is and how long until the next, and
// take a click. It goes round: after the last comes the first again.
Item {
    id: root
    property var albums: []
    property int interval: 5000
    // Play or Add to queue on a slide: mode "play" | "playShuffled" | "queue" |
    // "queueShuffled". The album is as listed: it has no tracks yet.
    signal act(var album, string mode)
    // Low: one line of title and closer margins, so it still reads at a small height.
    readonly property bool compact: height < 250
    readonly property int margin: compact ? 20 : 28
    // Narrow (a small window with the queue open): a smaller cover, Add to queue as its
    // icon alone and no Open (the cover and the title open the album too).
    readonly property bool narrow: width < 640

    readonly property bool onScreen: Window.window ? Window.window.visible && Window.window.visibility !== Window.Minimized : true
    readonly property bool paused: hover.hovered || view.moving || !onScreen || albums.length < 2

    function next() { view.incrementCurrentIndex() }
    function previous() { view.decrementCurrentIndex() }

    // Time until the next slide, 0 to 1; the current mark fills with it.
    property real progress: 0
    NumberAnimation {
        id: cycle
        target: root
        property: "progress"
        from: 0
        to: 1
        duration: root.interval
        running: root.albums.length > 1
        paused: running && root.paused
        onFinished: root.next()
    }
    // A new slide (by itself or by hand) gets the whole interval.
    function restart() {
        if (albums.length > 1)
            cycle.restart()
        else
            progress = 0
    }

    HoverHandler { id: hover }

    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }

    PathView {
        id: view
        anchors.fill: parent
        clip: true
        model: root.albums
        // The slide on show sits in the middle; its neighbours wait just outside.
        pathItemCount: 3
        snapMode: PathView.SnapOneItem
        highlightRangeMode: PathView.StrictlyEnforceRange
        preferredHighlightBegin: 0.5
        preferredHighlightEnd: 0.5
        highlightMoveDuration: 650
        interactive: root.albums.length > 1
        path: Path {
            startX: -view.width
            startY: view.height / 2
            PathLine { x: 2 * view.width; y: view.height / 2 }
        }
        onCurrentIndexChanged: root.restart()

        delegate: Item {
            id: slide
            required property var modelData
            required property int index
            readonly property var album: modelData
            readonly property bool hasArt: !!album.coverArt
            width: view.width
            height: view.height

            // The cover again, small and blurred, as the slide's colour.
            Rectangle {
                anchors.fill: parent
                readonly property real hue: Theme.coverHue(slide.album.title || "")
                color: Qt.hsla(hue, 0.3, 0.22, 1)
            }
            Image {
                id: backdrop
                anchors.fill: parent
                visible: false
                source: slide.hasArt ? "image://cover/" + slide.album.coverArt : ""
                sourceSize: Qt.size(96, 96)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            MultiEffect {
                anchors.fill: parent
                visible: slide.hasArt && backdrop.status === Image.Ready
                source: backdrop
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1.0
                blurMax: 64
                saturation: 0.1
                brightness: -0.38
            }
            // Darker towards the words, so they read on any cover.
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.30) }
                    GradientStop { position: 0.6; color: Qt.rgba(0, 0, 0, 0.45) }
                    GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.15) }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: root.margin
                anchors.rightMargin: 40
                spacing: root.margin

                Cover {
                    readonly property real side: Math.min(slide.height - 2 * root.margin, slide.width * 0.3)
                    Layout.preferredWidth: side
                    Layout.preferredHeight: side
                    title: slide.album.title || ""
                    art: slide.album.coverArt || ""
                    shadow: true
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Nav.openAlbum(slide.album)
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 0
                    Layout.alignment: Qt.AlignVCenter
                    spacing: root.compact ? 3 : 6

                    Kicker {
                        text: "PICKED AT RANDOM"
                    }
                    Text {
                        Layout.fillWidth: true
                        text: slide.album.title || ""
                        color: Theme.text
                        font.pixelSize: root.compact ? 24 : Theme.fontHeadline
                        font.weight: Font.Bold
                        wrapMode: Text.Wrap
                        maximumLineCount: root.compact ? 1 : 2
                        elide: Text.ElideRight
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Nav.openAlbum(slide.album)
                        }
                    }
                    LinkText {
                        Layout.fillWidth: true
                        text: slide.album.artist || ""
                        linked: !!slide.album.artistId
                        color: hovered ? Theme.text : Qt.rgba(1, 1, 1, 0.82)
                        font.pixelSize: root.compact ? 14 : 15
                        onClicked: Nav.openArtist(slide.album.artistId, slide.album.artist)
                    }
                    Text {
                        Layout.fillWidth: true
                        text: [slide.album.year > 0 ? slide.album.year : "",
                               slide.album.songCount > 0 ? slide.album.songCount + (slide.album.songCount === 1 ? " track" : " tracks") : "",
                               slide.album.duration > 0 ? Math.round(slide.album.duration / 60) + " min" : ""]
                              .filter(part => String(part).length > 0).join(" · ")
                        color: Qt.rgba(1, 1, 1, 0.62)
                        font.pixelSize: Theme.fontBody
                        elide: Text.ElideRight
                    }
                    RowLayout {
                        Layout.topMargin: root.compact ? 6 : 12
                        // Never wider than the column: what does not fit is cut, not spilled.
                        Layout.minimumWidth: 0
                        spacing: Theme.gap
                        PlayButton {
                            holdToShuffle: true
                            onActivated: shuffled => root.act(slide.album, shuffled ? "playShuffled" : "play")
                        }
                        OutlineButton {
                            glyph: "add"
                            text: root.narrow ? "" : "Add to queue"
                            Accessible.name: "Add to queue"
                            holdToShuffle: true
                            onActivated: shuffled => root.act(slide.album, shuffled ? "queueShuffled" : "queue")
                        }
                        OutlineButton {
                            visible: !root.narrow
                            text: "Open"
                            onClicked: Nav.openAlbum(slide.album)
                        }
                    }
                }
            }
        }
    }

    // Which slide, and how long until the next. A click goes to that slide.
    Row {
        visible: root.albums.length > 1
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 16
        anchors.bottomMargin: 14
        spacing: 6

        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: 26
            implicitHeight: 26
            glyph: "back"
            glyphSize: 16
            tip: "Previous"
            onClicked: root.previous()
        }
        Repeater {
            model: root.albums.length
            delegate: Item {
                id: mark
                required property int index
                readonly property bool current: view.currentIndex === index
                anchors.verticalCenter: parent.verticalCenter
                width: current ? 28 : 8
                height: 14
                Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 4
                    radius: 2
                    color: markArea.containsMouse && !mark.current ? Qt.rgba(1, 1, 1, 0.6) : Qt.rgba(1, 1, 1, 0.28)
                    Rectangle {
                        visible: mark.current
                        width: parent.width * root.progress
                        height: parent.height
                        radius: 2
                        color: Theme.text
                    }
                }
                MouseArea {
                    id: markArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.currentIndex = mark.index
                }
            }
        }
        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: 26
            implicitHeight: 26
            glyph: "forward"
            glyphSize: 16
            tip: "Next"
            onClicked: root.next()
        }
    }
}
