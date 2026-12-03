import QtQuick
import QtQml.Models
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

Rectangle {
    id: root
    color: Theme.panel

    // What has been played stays in the queue (Previous and repeating the whole queue
    // need it) but is tucked away until asked for.
    property bool showPlayed: false
    // An entry is being dragged: other panels open what it can be dropped on.
    readonly property bool dragging: list.dragFrom >= 0
    readonly property int playedCount: {
        return Math.max(0, Math.min(Player.currentIndex, Player.queue.count))
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.gap
        anchors.topMargin: 14
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Theme.gap
            spacing: Theme.gap

            Text {
                text: "Queue"
                color: Theme.text
                font.pixelSize: 16
                font.weight: Font.Bold
            }
            // What is listed below: without the played ones while they are tucked away.
            Text {
                text: (Player.queue.count - (root.showPlayed ? 0 : root.playedCount)) + " tracks"
                color: Theme.textFaint
                font.pixelSize: Theme.fontSmall
                Layout.alignment: Qt.AlignBaseline
            }
            // The rest of the count is the way to them.
            LinkText {
                visible: root.playedCount > 0
                text: root.showPlayed ? "hide played" : "+" + root.playedCount + " played"
                font.pixelSize: Theme.fontSmall
                Layout.alignment: Qt.AlignBaseline
                onClicked: root.showPlayed = !root.showPlayed
            }
            Item { Layout.fillWidth: true }
            IconButton {
                text: "Clear"
                labelSize: Theme.fontSmall
                implicitHeight: 28
                visible: Player.queue.count > 0
                onClicked: Player.clear()
            }
        }

        Item {
            visible: Player.queue.count === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            Column {
                anchors.centerIn: parent
                spacing: 8
                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "queue"
                    size: 32
                    color: Theme.hover
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Queue is empty"
                    color: Theme.textFaint
                    font.pixelSize: Theme.fontBody
                }
            }
        }

        // Right-click menu for one queue entry.
        PopupMenu {
            id: menu
            property int row: -1
            readonly property var entry: row >= 0 && row < Player.queue.count ? Player.queue.get(row) : null
            readonly property bool starred: {
                return Library.starRevision >= 0 && !!entry && Library.isStarred(entry.trackId)
            }
            PopupMenuItem {
                text: "Play"
                onTriggered: Player.jump(menu.row)
            }
            PopupMenuItem {
                // Already in the queue: it moves up to follow the current track.
                visible: menu.row !== Player.currentIndex
                text: "Play next"
                onTriggered: Player.moveNext(menu.row)
            }
            PopupMenuItem {
                text: "Remove from queue"
                onTriggered: Player.removeAt(menu.row)
            }
            MenuDivider {}
            PopupMenuItem {
                text: menu.starred ? "Remove from Starred" : "Add to Starred"
                onTriggered: Library.setStarred([menu.entry.trackId], !menu.starred)
            }
            PopupMenuItem {
                visible: menu.entry !== null && menu.entry.albumId.length > 0
                text: "Go to album"
                onTriggered: Nav.openAlbumId(menu.entry.albumId, menu.entry.album)
            }
            PopupMenuItem {
                text: "Copy title"
                onTriggered: App.copyText(menu.entry.title)
            }
            PopupMenuItem {
                visible: menu.entry !== null && menu.entry.album.length > 0
                text: "Copy album title"
                onTriggered: App.copyText(menu.entry.album)
            }
            PopupMenuItem {
                text: "Show details"
                onTriggered: Nav.openSong(menu.entry.trackId, menu.entry.title)
            }
        }

        ListView {
            id: list
            visible: Player.queue.count > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 0
            ScrollBar.vertical: ScrollBar {}

            // Dragging an entry: a copy of it follows the pointer and the other entries
            // step aside where it would land, but the queue itself changes only when it
            // is dropped. Off to the side nothing steps aside: dropped on a playlist (in
            // the sidebar, or its page) the track goes into it, dropped anywhere else
            // nothing happens.
            readonly property int rowHeight: 52
            property int dragFrom: -1       // the entry being dragged, by position
            property int dragTo: -1         // where it would land; -1 off to the side
            property var dragEntry: null    // its entryId
            property Item heldRow: null     // its row
            property bool settling: false   // the entries slide as they step aside
            property real grabY: 0          // where in its row the pointer holds it
            property point pointer          // in the list's own coordinates

            // The entries at the front that are tucked away: the list holds the rest, so
            // its first row is entry `tucked`.
            readonly property int tucked: root.showPlayed ? 0 : root.playedCount
            function refilter() {
                if (dragFrom >= 0)
                    return
                const all = entries.items.count
                const hide = Math.min(tucked, all)
                if (hide > 0)
                    entries.items.removeGroups(0, hide, "shown")
                if (all > hide)
                    entries.items.addGroups(hide, all - hide, "shown")
            }
            onTuckedChanged: {
                refilter()
                // Brought back, they are above what was in sight: show the last of them,
                // with the current track in the middle.
                if (root.showPlayed)
                    positionViewAtIndex(root.playedCount, ListView.Center)
            }
            Component.onCompleted: refilter()
            Connections {
                target: Player
                function onRevisionChanged() { list.refilter() }
            }

            function startDrag(row, grabX, grabY) {
                const entry = Player.queue.get(row.index)
                // Kept alive when the list scrolls away from it: its MouseArea is what
                // follows the pointer.
                row.DelegateModel.inPersistedItems = true
                heldRow = row
                dragEntry = entry.entryId
                list.grabY = grabY
                dragFrom = row.index
                dragTo = row.index
                settling = true
                const at = row.mapToItem(null, grabX, grabY)
                ghost.pickUp([entry.trackId], entry, row.width, grabX, grabY, at.x, at.y)
            }
            function trackDrag(x, y) {
                pointer = Qt.point(x, y)
                const at = list.mapToItem(null, x, y)
                ghost.moveTo(at.x, at.y)
                if (x < -16 || x > width + 16) {
                    dragTo = -1
                    return
                }
                // It lands in the row its middle is over.
                const middle = y - grabY + rowHeight / 2 + contentY - originY
                dragTo = tucked + Math.max(0, Math.min(count - 1, Math.floor(middle / rowHeight)))
            }
            function endDrag(commit) {
                if (dragFrom < 0)
                    return
                const from = dragFrom
                const to = dragTo
                // Not when the queue changed under the drag (another device's edit).
                const same = from < Player.queue.count && Player.queue.get(from).entryId === dragEntry
                const taken = ghost.letGo(commit && same)
                const row = heldRow
                heldRow = null
                settling = false
                dragFrom = -1
                dragTo = -1
                dragEntry = null
                // After this handler: the row may be the one running it.
                Qt.callLater(() => {
                    if (row)
                        row.DelegateModel.inPersistedItems = false
                })
                if (commit && same && !taken && to >= 0 && to !== from)
                    Player.move(from, to)
                refilter()   // put off while the drag went on
            }

            // The queue was built again under the drag.
            Connections {
                target: Player
                enabled: list.dragFrom >= 0
                function onRevisionChanged() {
                    if (list.dragFrom >= Player.queue.count || Player.queue.get(list.dragFrom).entryId !== list.dragEntry)
                        list.endDrag(false)
                }
            }

            // Scrolls while the pointer is held near the top or bottom edge.
            Timer {
                interval: 16
                repeat: true
                running: list.dragFrom >= 0 && list.dragTo >= 0
                onTriggered: {
                    const edge = 36
                    const y = list.pointer.y
                    let step = 0
                    if (y < edge)
                        step = -Math.ceil((edge - y) / 3)
                    else if (y > list.height - edge)
                        step = Math.ceil((y - (list.height - edge)) / 3)
                    if (step === 0)
                        return
                    const top = list.originY
                    const bottom = Math.max(top, top + list.contentHeight - list.height)
                    list.contentY = Math.max(top, Math.min(bottom, list.contentY + Math.max(-16, Math.min(16, step))))
                    list.trackDrag(list.pointer.x, y)
                }
            }

            model: DelegateModel {
                id: entries
                model: Player.queue
                // The list shows the entries in "shown": all but the tucked ones.
                groups: DelegateModelGroup { name: "shown"; includeByDefault: true }
                filterOnGroup: "shown"

                delegate: Rectangle {
                    id: row
                    required property int index
                    required property string title
                    required property string artist
                    required property string artistId
                    required property string artistName
                    required property string album
                    required property string coverArt
                    required property real duration
                    readonly property bool isCurrent: index === Player.currentIndex
                    readonly property bool played: index < Player.currentIndex
                    readonly property bool dragged: list.dragFrom === index
                    readonly property bool hot: list.dragFrom < 0 && (rowArea.containsMouse || removeButton.hovered || queueArtist.hovered)

                    // While an entry is dragged, the ones between where it was and where
                    // it would land are drawn one row aside, and the dragged one, dimmed,
                    // in the gap they leave.
                    readonly property real shift: {
                        const from = list.dragFrom
                        const to = list.dragTo
                        if (from < 0 || to < 0)
                            return 0
                        if (index === from)
                            return (to - from) * list.rowHeight
                        if (from < index && index <= to)
                            return -list.rowHeight
                        if (to <= index && index < from)
                            return list.rowHeight
                        return 0
                    }
                    property real slide: shift
                    Behavior on slide {
                        enabled: list.settling && !row.dragged
                        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                    }
                    transform: Translate { y: row.slide }

                    // The queue was built again and this row is gone: nothing is left to
                    // see the button come up.
                    Component.onDestruction: {
                        if (list.heldRow === row)
                            list.endDrag(false)
                    }

                    width: list.width
                    height: list.rowHeight
                    opacity: dragged ? 0.3 : 1
                    color: row.isCurrent ? Theme.raised : row.hot ? Qt.rgba(1, 1, 1, 0.05) : "transparent"

                    MouseArea {
                        id: rowArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        // Otherwise the list takes the press over as a scroll.
                        preventStealing: true
                        cursorShape: list.dragFrom >= 0 ? Qt.ClosedHandCursor : Qt.ArrowCursor
                        property real pressX: 0
                        property real pressY: 0
                        onPressed: mouse => {
                            pressX = mouse.x
                            pressY = mouse.y
                            if (mouse.button === Qt.RightButton) {
                                menu.row = row.index
                                menu.popup()
                            }
                        }
                        onPositionChanged: mouse => {
                            if (!(mouse.buttons & Qt.LeftButton))
                                return
                            if (list.dragFrom < 0) {
                                if (Math.hypot(mouse.x - pressX, mouse.y - pressY) < 6)
                                    return
                                list.startDrag(row, pressX, pressY)
                            }
                            const at = mapToItem(list, mouse.x, mouse.y)
                            list.trackDrag(at.x, at.y)
                        }
                        onReleased: list.endDrag(true)
                        onCanceled: list.endDrag(false)
                        onDoubleClicked: mouse => {
                            if (mouse.button === Qt.LeftButton)
                                Player.jump(row.index)
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.gap
                        anchors.rightMargin: 4
                        spacing: 10

                        Cover {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            title: row.album
                            art: row.coverArt
                            opacity: row.played ? 0.45 : 1
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            opacity: row.played ? 0.5 : 1
                            Text {
                                Layout.fillWidth: true
                                text: row.title
                                color: row.isCurrent ? Theme.accent : Theme.text
                                font.pixelSize: Theme.fontBody
                                font.weight: row.isCurrent ? Font.DemiBold : Font.Normal
                                elide: Text.ElideRight
                            }
                            LinkText {
                                id: queueArtist
                                Layout.fillWidth: true
                                text: row.artist
                                linked: row.artistId.length > 0 && list.dragFrom < 0
                                font.pixelSize: Theme.fontSmall
                                onClicked: Nav.openArtist(row.artistId, row.artistName)
                            }
                        }
                        Text {
                            visible: !row.hot
                            Layout.rightMargin: 8
                            text: Theme.time(row.duration)
                            color: Theme.textFaint
                            font.pixelSize: Theme.fontSmall
                            font.features: { "tnum": 1 }
                        }
                        Row {
                            visible: row.hot
                            IconButton {
                                id: removeButton
                                implicitWidth: 28
                                glyph: "close"
                                glyphSize: 16
                                tip: "Remove from queue"
                                onClicked: Player.removeAt(row.index)
                            }
                        }
                    }
                }
            }
        }
    }

    // What follows the pointer while an entry is dragged, over the whole window.
    TrackDragGhost {
        id: ghost
        parent: root.Window.contentItem
        compact: list.dragTo < 0
    }
}
