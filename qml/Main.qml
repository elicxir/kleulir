import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Qt.labs.platform as Platform
import Kleulir

ApplicationWindow {
    id: window
    width: 1280
    height: 800
    minimumWidth: 960
    minimumHeight: 600
    // Starting kleulir opens its window. Only `--hidden` (how it is started with
    // Windows) keeps it in the tray, and only when the tray is in use at all.
    // The screenshot hook always wants the window.
    visible: !(App.closeToTray && Qt.application.arguments.indexOf("--hidden") >= 0)
             || Qt.application.arguments.some(a => a.startsWith("--demo-"))
    title: Player.current ? Player.current.title + " — kleulir" : "kleulir"
    color: Theme.line

    // Colours for the stock controls (tooltips, scroll bars, menus).
    palette.window: Theme.panel
    palette.windowText: Theme.text
    palette.base: Theme.raised
    palette.text: Theme.text
    palette.button: Theme.raised
    palette.buttonText: Theme.text
    palette.mid: Theme.hover
    palette.dark: Theme.textFaint
    palette.highlight: Theme.accent
    palette.highlightedText: Theme.bg
    palette.toolTipBase: Theme.raised
    palette.toolTipText: Theme.text

    // Closing quits, unless kleulir is set to live in the tray.
    //
    // Qt asks every window to close when the app is told to quit, and a window that
    // refuses cancels the quit. So "hide instead of close" must not apply once a
    // real quit is under way, or Quit would do nothing.
    property bool quitting: false
    function quitApp() {
        quitting = true
        Qt.quit()
    }
    onClosing: close => {
        if (App.closeToTray && !quitting) {
            close.accepted = false
            window.hide()
        } else {
            quitApp()
        }
    }

    function bringToFront() {
        if (window.visibility === Window.Minimized)
            window.showNormal()
        else
            window.show()
        window.raise()
        window.requestActivate()
    }

    // kleulir was launched again while this one is running.
    Connections {
        target: App
        function onActivationRequested() { window.bringToFront() }
    }

    Platform.SystemTrayIcon {
        id: tray
        visible: App.closeToTray
        icon.source: "qrc:/qt/qml/Kleulir/assets/kleulir.svg"
        tooltip: Player.current ? Player.current.title + " — " + Player.current.artist : "kleulir"
        // Click (single or double): the main window, as in Spotify or Discord.
        // Right click: the menu, drawn by Windows, so it lands in the right place
        // on any monitor.
        onActivated: reason => {
            if (reason !== Platform.SystemTrayIcon.Context)
                window.bringToFront()
        }
        menu: Platform.Menu {
            Platform.MenuItem {
                text: window.visible ? "Hide window" : "Show kleulir"
                onTriggered: window.visible ? window.hide() : window.bringToFront()
            }
            Platform.MenuSeparator {}
            Platform.MenuItem {
                text: Player.playing ? "Pause" : "Play"
                enabled: Player.current !== null
                onTriggered: Player.toggle()
            }
            Platform.MenuItem {
                text: "Next"
                enabled: Player.current !== null
                onTriggered: Player.next()
            }
            Platform.MenuItem {
                text: "Previous"
                enabled: Player.current !== null
                onTriggered: Player.previous()
            }
            Platform.MenuSeparator {}
            Platform.MenuItem {
                text: "Quit"
                onTriggered: window.quitApp()
            }
        }
    }

    property bool queueOpen: true

    // Shows the page Nav is at. The album grid stays alive (so it keeps its scroll
    // position); the other pages are built when Nav moves to them, with the rest of the
    // entry as their properties.
    function render() {
        const page = Nav.pages[Nav.current.page]
        if (!page || !page.file) {
            stack.clear()
            return
        }
        const properties = Object.assign({}, Nav.current)
        delete properties.page
        stack.replace(null, Qt.resolvedUrl(page.file), properties)
    }
    Connections {
        target: Nav
        function onCurrentChanged() { window.render() }
    }

    Shortcut {
        sequences: ["Alt+Left", StandardKey.Back]
        onActivated: Nav.back()
    }
    Shortcut {
        sequences: ["Alt+Right", StandardKey.Forward]
        onActivated: Nav.forward()
    }

    // Panels sit flush; the 1px gaps let the window colour show as dividers.
    ColumnLayout {
        anchors.fill: parent
        spacing: 1

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 1

            Sidebar {
                dragging: queuePanel.dragging
                Layout.preferredWidth: 200
                Layout.fillHeight: true
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: Theme.panel

                AlbumsPage {
                    anchors.fill: parent
                    visible: Nav.current.page === "albums"
                }

                StackView {
                    id: stack
                    anchors.fill: parent
                    clip: true
                    visible: Nav.current.page !== "albums"

                    // Plain cross-fades; page slides feel heavy in a list-driven app.
                    pushEnter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140 } }
                    pushExit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 80 } }
                    popEnter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140 } }
                    popExit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 80 } }
                    replaceEnter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140 } }
                    replaceExit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 80 } }
                }
            }

            QueuePanel {
                id: queuePanel
                visible: window.queueOpen
                Layout.preferredWidth: 320
                Layout.fillHeight: true
            }
        }

        // Over the player bar: where the sound is, when it isn't here.
        SyncBanner {
            id: banner
            Layout.fillWidth: true
            sync: window.sync
        }
        PlayerBar {
            Layout.fillWidth: true
            clearance: banner.visible ? banner.height : 0
            queueOpen: window.queueOpen
            sync: window.sync
            onToggleQueue: window.queueOpen = !window.queueOpen
        }
    }

    // The shared remote control: made-up devices in a `--demo-sync` run, else the
    // server's; none when nothing is shared (a plain OpenSubsonic server).
    SyncLive { id: liveSync }
    readonly property var sync: demo.sync ? demo.sync : liveSync.available ? liveSync : null

    // `--demo-*` options, for screenshot runs.
    Demo {
        id: demo
        window: window
    }

    // The mouse's back and forward buttons, anywhere in the window.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.BackButton | Qt.ForwardButton
        onClicked: mouse => mouse.button === Qt.BackButton ? Nav.back() : Nav.forward()
    }

    // A short message: a call to the server failed (say so instead of showing nothing),
    // tracks went into a playlist, or a screenshot was saved.
    Rectangle {
        id: toast
        property string message: ""
        function show(text) {
            message = text
            toastTimer.restart()
        }
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 100
        width: Math.min(toastText.implicitWidth + 32, parent.width - 80)
        height: toastText.implicitHeight + 20
        radius: 6
        color: Theme.raised
        border.color: Theme.line
        opacity: toastTimer.running ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160 } }

        Text {
            id: toastText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, toast.parent.width - 112)
            text: toast.message
            color: Theme.text
            font.pixelSize: Theme.fontBody
            elide: Text.ElideRight
        }
        Timer {
            id: toastTimer
            interval: 4000
        }
        Connections {
            target: Library
            function onProblem(message) { toast.show(message) }
            function onNotice(message) { toast.show(message) }
        }
        Connections {
            target: Server
            function onProblem(message) { toast.show(message) }
            function onNotice(message) { toast.show(message) }
            // A new share link is for handing out: it goes to the clipboard.
            function onShareCreated(url) {
                App.copyText(url)
                toast.show("Share link copied: " + url)
            }
        }
    }

    LoginPage {
        anchors.fill: parent
        // Not while reconnecting with a saved key: that shows the cached library.
        visible: Session.state !== Session.Ready && !Session.restoring
        // Swallow clicks meant for the UI underneath.
        MouseArea { anchors.fill: parent; z: -1 }
    }

    Shortcut {
        sequence: "Space"
        onActivated: Player.toggle()
    }
    // F12 saves the window as a picture, for showing kleulir to someone (where it went
    // is in the message); tools/screenshots.ps1 takes the project's own pictures.
    Shortcut {
        sequence: "F12"
        onActivated: {
            const path = App.saveScreenshot(window)
            toast.show(path.length > 0 ? "Screenshot saved to " + path : "Could not save the screenshot")
        }
    }
}
