import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// Settings → Playback: volume levelling and the output device.
SettingsSection {
    id: root
    title: "Playback"
    readonly property bool mpv: Audio.backend === "mpv"

    GridLayout {
        columns: 2
        columnSpacing: 24
        rowSpacing: 12
        Layout.topMargin: 4

        SettingLabel { text: "Volume levelling" }
        Segmented {
            options: [
                { key: "track", label: "Per track" },
                { key: "album", label: "Per album" },
                { key: "off", label: "Off" }
            ]
            current: Audio.replayGain
            onPicked: key => Audio.replayGain = key
        }

        SettingLabel {
            text: "Pre-amp"
            color: Audio.replayGain === "off" ? Theme.textFaint : Theme.textDim
        }
        RowLayout {
            spacing: 12
            enabled: Audio.replayGain !== "off"
            opacity: enabled ? 1 : 0.4

            BarSlider {
                implicitWidth: 220
                implicitHeight: 24
                from: -12
                to: 12
                stepSize: 1
                snapMode: Slider.SnapAlways
                value: Audio.preamp
                onMoved: Audio.preamp = value
                fillColor: Theme.text
                fromMiddle: true
                alwaysShowHandle: true
                handleSize: 14
            }
            Text {
                text: (Audio.preamp > 0 ? "+" : "") + Audio.preamp.toFixed(0) + " dB"
                color: Theme.text
                font.pixelSize: Theme.fontBody
                font.features: { "tnum": 1 }
                Layout.preferredWidth: 48
            }
            IconButton {
                text: "Reset"
                visible: Audio.preamp !== 0
                onClicked: Audio.preamp = 0
            }
        }

        SettingLabel {
            text: "Without values"
            color: Audio.replayGain === "off" ? Theme.textFaint : Theme.textDim
        }
        RowLayout {
            spacing: 12
            enabled: Audio.replayGain !== "off"
            opacity: enabled ? 1 : 0.4

            BarSlider {
                implicitWidth: 220
                implicitHeight: 24
                from: -12
                to: 12
                stepSize: 1
                snapMode: Slider.SnapAlways
                value: Audio.fallback
                onMoved: Audio.fallback = value
                fillColor: Theme.text
                fromMiddle: true
                alwaysShowHandle: true
                handleSize: 14
            }
            Text {
                text: (Audio.fallback > 0 ? "+" : "") + Audio.fallback.toFixed(0) + " dB"
                color: Theme.text
                font.pixelSize: Theme.fontBody
                font.features: { "tnum": 1 }
                Layout.preferredWidth: 48
            }
            IconButton {
                text: "Reset"
                visible: Audio.fallback !== 0
                onClicked: Audio.fallback = 0
            }
        }

        SettingLabel { text: "Streaming" }
        RowLayout {
            spacing: 12
            Segmented {
                options: [
                    { key: "original", label: "Original" },
                    { key: "opus", label: "Opus" },
                    { key: "mp3", label: "MP3" }
                ]
                current: Audio.streamFormat
                onPicked: key => Audio.streamFormat = key
            }
            Dropdown {
                visible: Audio.streamFormat !== "original"
                implicitWidth: 130
                model: Audio.bitRates(Audio.streamFormat).map(k => ({ value: k, label: k + " kbps" }))
                textRole: "label"
                valueRole: "value"
                currentIndex: Math.max(0, model.findIndex(r => r.value === Audio.streamBitRate))
                onActivated: index => Audio.streamBitRate = model[index].value
            }
        }

        SettingLabel {
            text: "Output device"
            color: root.mpv ? Theme.textDim : Theme.textFaint
        }
        Dropdown {
            id: deviceBox
            // The chosen device stays listed while it is unplugged.
            readonly property bool missing: Audio.outputDevice !== "auto"
                                            && !Audio.outputDevices.some(d => d.id === Audio.outputDevice)
            implicitWidth: 380
            enabled: root.mpv
            opacity: enabled ? 1 : 0.4
            textRole: "name"
            valueRole: "id"
            model: [{ id: "auto", name: "System default" }]
                .concat(Audio.outputDevices)
                .concat(missing ? [{ id: Audio.outputDevice, name: "Not connected (using system default)" }] : [])
            currentIndex: Math.max(0, model.findIndex(d => d.id === Audio.outputDevice))
            onActivated: index => Audio.outputDevice = model[index].id

            // `--demo-devices`: show the list, for a screenshot run.
            Timer {
                interval: 2500
                running: Qt.application.arguments.indexOf("--demo-devices") >= 0
                onTriggered: deviceBox.popup.open()
            }
        }
    }

    Hint {
        text: (root.mpv
               ? "Levelling uses the ReplayGain values stored in the files, so tracks and albums play at a similar loudness. Without values sets the volume of tracks that have none."
               : "mpv was not found, so the Windows media player is used: it cannot choose a device, and levels per track only.")
              + " Opus and MP3 have the server convert each track, for a slow connection; Original sends the files as they are. A change applies from the next track that loads."
    }
}
