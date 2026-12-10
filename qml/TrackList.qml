import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// A list of songs that behaves like the ones in other players: click selects
// (Ctrl and Shift extend), double click plays from there, right click opens the
// menu for the selection, Ctrl+A selects all and Enter plays.
ListView {
    id: list

    property var tracks: []            // song maps from Library
    property var album: null           // set when the songs are one album's
    property bool groupByWork: false   // section headers per work (album pages)
    property bool showAlbum: false     // show each song's album (search results)
    property string playlistId: ""     // set on a playlist's page
    property bool showVariations: true // mark songs that have other recordings (VAR)
    property string markedId: ""       // the song a page is about, tagged in its row
    property real sideMargin: 12       // room kept for the scroll bar
    // The artist column: as wide as the setting says, but never more than a share of
    // the list, so that a narrow window leaves the room to the titles.
    readonly property real artistWidth: showAlbum ? Math.min(App.artistColumnWidth * 1.75, width * 0.26)
                                                  : Math.min(App.artistColumnWidth, width * 0.15)
    // The VAR column is there when some song has other recordings, the same width on
    // every row, so the columns after it line up whatever the titles are.
    readonly property bool variationsColumn: showVariations && tracks.some(t => (t.variations || 0) > 0)

    clip: true
    bottomMargin: Theme.pad
    focus: true
    ScrollBar.vertical: ScrollBar {}

    // A ListModel rather than the JS array: ListView sections need named roles.
    model: ListModel { id: rows }
    function rowOf(t) {
        return {
            trackId: t.id, title: t.title, artist: t.artist, albumTitle: t.album || "",
            duration: t.duration, work: t.work || "", variations: t.variations || 0, badge: t.badge || ""
        }
    }
    onTracksChanged: {
        clearSelection()
        // Songs only taken away (one unstarred, one removed from a playlist): take those
        // rows out and keep the rest, rather than building every row again.
        if (tracks.length > 0 && tracks.length <= rows.count && keepRows())
            return
        rows.clear()
        tracks.forEach(t => rows.append(rowOf(t)))
        demoTrack()
    }

    // `--demo-track=<what>`: for the first list with tracks, the first track's menu
    // ("menu"), its Rating submenu ("rating") or its details ("details").
    property bool demoDone: false
    function demoTrack() {
        const prefix = "--demo-track="
        const arg = Qt.application.arguments.find(a => a.startsWith(prefix))
        if (!arg || demoDone || tracks.length === 0)
            return
        demoDone = true
        const what = arg.substring(prefix.length)
        if (what === "details") {
            Nav.openSong(tracks[0].id, tracks[0].title)
            return
        }
        Qt.callLater(() => {
            openMenu(0)
            if (what === "rating")
                menu.openRating()
        })
    }
    // False, touching nothing, when `tracks` is not the rows with some taken out.
    function keepRows() {
        const kept = []
        for (let i = 0; i < rows.count && kept.length < tracks.length; ++i) {
            if (rows.get(i).trackId === tracks[kept.length].id)
                kept.push(i)
        }
        if (kept.length < tracks.length)
            return false
        // From the end, a run at a time, so the indexes still to visit stay put.
        let end = rows.count
        for (let k = kept.length - 1; k >= -1; --k) {
            const next = k >= 0 ? kept[k] + 1 : 0
            if (end > next)
                rows.remove(next, end - next)
            end = k >= 0 ? kept[k] : 0
        }
        // The rows kept get the songs' fields as they are now (a heading, a badge).
        for (let i = 0; i < tracks.length; ++i) {
            const now = rowOf(tracks[i])
            const was = rows.get(i)
            if (Object.keys(now).some(key => was[key] !== now[key]))
                rows.set(i, now)
        }
        return true
    }

    // Stay at the very top while the header changes height (search results arriving
    // make it taller). Without this the view keeps its old offset and the new part
    // of the header ends up scrolled out above it.
    property real knownOriginY: 0
    onOriginYChanged: {
        if (Math.abs(contentY - knownOriginY) < 1)
            contentY = originY
        knownOriginY = originY
    }

    // ---- selection ---------------------------------------------------------

    property var selected: ({})        // row index -> true
    property int anchor: -1            // where a Shift range starts
    property int selectionRevision: 0

    function isSelected(index) {
        selectionRevision
        return selected[index] === true
    }
    function selectedTracks() {
        return Object.keys(selected).map(Number).sort((a, b) => a - b).map(i => tracks[i])
    }
    function clearSelection() {
        selected = ({})
        anchor = -1
        ++selectionRevision
    }
    function selectOnly(index) {
        const next = {}
        next[index] = true
        selected = next
        anchor = index
        ++selectionRevision
    }
    function click(index, modifiers) {
        if (modifiers & Qt.ShiftModifier && anchor >= 0) {
            const next = {}
            for (let i = Math.min(anchor, index); i <= Math.max(anchor, index); ++i)
                next[i] = true
            selected = next
        } else if (modifiers & Qt.ControlModifier) {
            const next = Object.assign({}, selected)
            if (next[index])
                delete next[index]
            else
                next[index] = true
            selected = next
            anchor = index
        } else {
            selectOnly(index)
            return
        }
        ++selectionRevision
    }
    function openMenu(index) {
        // Right click on something outside the selection selects it first.
        if (!isSelected(index))
            selectOnly(index)
        menu.tracks = selectedTracks()
        menu.rows = Object.keys(selected).map(Number).sort((a, b) => a - b)
        menu.popup()
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_A && (event.modifiers & Qt.ControlModifier)) {
            const next = {}
            for (let i = 0; i < tracks.length; ++i)
                next[i] = true
            selected = next
            ++selectionRevision
            event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            const picked = Object.keys(selected).map(Number).sort((a, b) => a - b)
            if (picked.length === 1)
                Player.playTracks(tracks, album, picked[0])
            else if (picked.length > 1)
                Player.playTracks(selectedTracks(), album, 0)
            event.accepted = picked.length > 0
        } else if (event.key === Qt.Key_Escape) {
            clearSelection()
            event.accepted = true
        }
    }

    // Held as a property, not as a child: a child of a ListView lands in its
    // scrolling content, which is the wrong parent for a popup.
    property TrackMenu menu: TrackMenu {
        album: list.album
        showGoToAlbum: list.album === null
        playlistId: list.playlistId
    }

    // ---- sections ----------------------------------------------------------

    section.property: groupByWork ? "work" : ""
    section.delegate: Item {
        // `section` comes from the context, not through a required property: this
        // file's root is the ListView, which has a `section` of its own, and Qt then
        // fails to update a required one when it reuses a heading that scrolled out
        // of view (Disc 3 came up headed "Disc 1").
        readonly property string name: section
        width: list.width - list.sideMargin
        height: 44
        Text {
            anchors.left: parent.left
            anchors.leftMargin: Theme.gap
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 8
            text: parent.name.length > 0 ? parent.name : "No work"
            color: parent.name.length > 0 ? Theme.text : Theme.textFaint
            font.pixelSize: Theme.fontSmall
            font.weight: Font.DemiBold
            font.letterSpacing: 0.4
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Qt.rgba(1, 1, 1, 0.06)
        }
    }

    // ---- rows --------------------------------------------------------------

    delegate: Rectangle {
        id: row
        required property int index
        required property string trackId
        required property string title
        required property string artist
        required property string albumTitle
        required property real duration
        required property int variations
        required property string badge    // e.g. the arrangement, on the variations list
        readonly property var track: index < list.tracks.length ? list.tracks[index] : null
        // The album named after the artist: the one the track is shown with everywhere
        // (its main album, by the Track covers setting), its name and link together.
        readonly property var shownAlbum: {
            if (!list.showAlbum || !track)
                return { id: "", title: albumTitle }
            Library.albums   // the virtual albums' names come from the library list
            return Player.albumFor(track, null)
        }
        readonly property bool isCurrent: Player.current !== null && Player.current.trackId === trackId
        readonly property bool isSelected: list.isSelected(index)
        readonly property bool hot: rowArea.containsMouse || starButton.hovered || moreButton.hovered || variationsArea.containsMouse || badgeArea.containsMouse
                                    || artistLink.hovered || albumLink.hovered
        readonly property bool starred: {
            // The revision in the result, not as a statement of its own: compiled, a
            // bare read is dropped and the heart would not change until the row is rebuilt.
            return Library.starRevision >= 0 && Library.isStarred(trackId)
        }

        width: list.width - list.sideMargin
        height: 38
        color: row.isSelected ? Qt.rgba(1, 1, 1, 0.12) : row.hot ? Qt.rgba(1, 1, 1, 0.06) : "transparent"

        MouseArea {
            id: rowArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: mouse => {
                list.forceActiveFocus()
                if (mouse.button === Qt.RightButton)
                    list.openMenu(row.index)
                else
                    list.click(row.index, mouse.modifiers)
            }
            onDoubleClicked: mouse => {
                if (mouse.button === Qt.LeftButton)
                    Player.playTracks(list.tracks, list.album, row.index)
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.gap
            anchors.rightMargin: 12
            spacing: 10

            Item {
                Layout.preferredWidth: 24
                Layout.fillHeight: true
                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !row.isCurrent
                    text: row.index + 1
                    color: Theme.textFaint
                    font.pixelSize: Theme.fontBody
                    font.features: { "tnum": 1 }
                }
                Icon {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: row.isCurrent
                    name: Player.playing ? "play" : "pause"
                    size: 14
                    color: Theme.accent
                }
            }
            // The title and its tags take what the fixed columns leave: a long title
            // elides here rather than pushing the columns to its right.
            RowLayout {
                id: titleCell
                Layout.fillWidth: true
                Layout.preferredWidth: 0
                Layout.minimumWidth: 0
                spacing: 10
                Text {
                    id: titleText
                    Layout.fillWidth: true
                    // As wide as the whole title and no wider, so the tags follow it.
                    // Measured apart: an elided Text reports its shortened width.
                    Layout.maximumWidth: Math.ceil(titleMetrics.advanceWidth) + 1
                    Layout.minimumWidth: Math.min(titleMetrics.advanceWidth, titleCell.width * 0.3)
                    TextMetrics {
                        id: titleMetrics
                        font: titleText.font
                        text: row.title
                    }
                    text: row.title
                    color: row.isCurrent ? Theme.accent : Theme.text
                    font.pixelSize: 14
                    elide: Text.ElideRight
                }
                // The arrangement or work: a long one is cut short (whole on hover), so
                // the title keeps most of the room.
                Rectangle {
                    visible: row.badge.length > 0
                    Layout.preferredWidth: badgeLabel.implicitWidth + 12
                    Layout.maximumWidth: Math.max(48, titleCell.width * 0.4)
                    Layout.minimumWidth: Math.min(48, badgeLabel.implicitWidth + 12)
                    implicitHeight: 18
                    color: Theme.raised
                    Text {
                        id: badgeLabel
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        verticalAlignment: Text.AlignVCenter
                        text: row.badge
                        color: Theme.textDim
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        id: badgeArea
                        anchors.fill: parent
                        enabled: badgeLabel.truncated
                        hoverEnabled: true
                        acceptedButtons: Qt.NoButton
                        ToolTip.visible: containsMouse
                        ToolTip.delay: 400
                        ToolTip.text: row.badge
                    }
                }
                Rectangle {
                    visible: list.markedId.length > 0 && row.trackId === list.markedId
                    Layout.minimumWidth: implicitWidth
                    implicitWidth: markedLabel.implicitWidth + 12
                    implicitHeight: 18
                    color: "transparent"
                    border.color: Qt.rgba(1, 1, 1, 0.25)
                    Text {
                        id: markedLabel
                        anchors.centerIn: parent
                        text: "THIS TRACK"
                        color: Theme.textDim
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                }
                Item { Layout.fillWidth: true }
            }
            // The song has other recordings (arrangements, performances); a click lists them.
            Item {
                visible: list.variationsColumn
                Layout.preferredWidth: 36
                Layout.minimumWidth: 36
                Layout.fillHeight: true
                Rectangle {
                    visible: row.variations > 0
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: variationsLabel.implicitWidth + 12
                    height: 18
                    color: variationsArea.containsMouse ? Theme.hover : "transparent"
                    border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.6)
                    Text {
                        id: variationsLabel
                        anchors.centerIn: parent
                        text: "VAR"
                        color: Theme.accent
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: variationsArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Nav.go({ page: "versions", song: row.track })
                        ToolTip.visible: containsMouse
                        ToolTip.delay: 600
                        ToolTip.text: row.variations === 1 ? "1 other variation" : row.variations + " other variations"
                    }
                }
            }
            // Artist, and on lists across albums the album: each opens its page on a click.
            RowLayout {
                id: byline
                Layout.preferredWidth: list.artistWidth
                Layout.minimumWidth: list.artistWidth
                Layout.maximumWidth: list.artistWidth
                spacing: 0
                readonly property bool withAlbum: list.showAlbum && row.shownAlbum.title.length > 0
                readonly property bool artistLink: !!row.track && !!row.track.artistId
                readonly property bool albumLink: row.shownAlbum.id.length > 0
                LinkText {
                    id: artistLink
                    Layout.maximumWidth: byline.withAlbum ? list.artistWidth * 0.45 : list.artistWidth
                    text: row.artist
                    linked: byline.artistLink
                    font.pixelSize: Theme.fontBody
                    onClicked: Nav.openArtist(row.track.artistId, row.track.artistName)
                }
                Text {
                    visible: byline.withAlbum
                    text: " · "
                    color: Theme.textDim
                    font.pixelSize: Theme.fontBody
                }
                LinkText {
                    id: albumLink
                    visible: byline.withAlbum
                    Layout.fillWidth: true
                    text: row.shownAlbum.title
                    linked: byline.albumLink
                    font.pixelSize: Theme.fontBody
                    onClicked: Nav.openAlbumId(row.shownAlbum.id, row.shownAlbum.title)
                }
                Item { Layout.fillWidth: true; visible: !byline.withAlbum }
            }
            IconButton {
                id: starButton
                opacity: row.hot || row.starred ? 1 : 0
                glyph: row.starred ? "star" : "starOutline"
                glyphSize: 16
                active: row.starred
                tip: row.starred ? "Remove from Starred" : "Add to Starred"
                onClicked: Library.setStarred([row.trackId], !row.starred)
            }
            IconButton {
                id: moreButton
                opacity: row.hot ? 1 : 0
                glyph: "more"
                tip: "More"
                onClicked: list.openMenu(row.index)
            }
            Text {
                Layout.preferredWidth: 40
                Layout.minimumWidth: 40
                text: Theme.time(row.duration)
                color: Theme.textDim
                font.pixelSize: Theme.fontBody
                font.features: { "tnum": 1 }
                horizontalAlignment: Text.AlignRight
            }
        }
    }
}
