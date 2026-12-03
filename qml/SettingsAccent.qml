import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// Settings → Accent colour: a few to pick from, or any colour by its hex code.
SettingsSection {
    title: "Accent colour"

    Hint { text: "Marks the current selection and the playing track." }

    Row {
        spacing: 8
        Layout.topMargin: 4

        Repeater {
            model: Theme.accentPresets
            delegate: AbstractButton {
                id: swatch
                required property var modelData
                readonly property bool selected: Qt.colorEqual(Theme.accent, modelData.color)
                implicitWidth: 64
                implicitHeight: 64
                hoverEnabled: true
                Accessible.name: modelData.name
                onClicked: Theme.setAccent(modelData.color)
                background: Rectangle {
                    color: swatch.modelData.color
                    border.width: swatch.selected ? 2 : swatch.hovered ? 1 : 0
                    border.color: Theme.text
                }
                contentItem: Text {
                    text: swatch.modelData.name
                    color: Qt.color(swatch.modelData.color).hslLightness > 0.5 ? "#101010" : "#ffffff"
                    font.pixelSize: Theme.fontSmall
                    font.weight: Font.DemiBold
                    leftPadding: 6
                    bottomPadding: 4
                    verticalAlignment: Text.AlignBottom
                }
            }
        }
    }

    RowLayout {
        spacing: Theme.gap
        Layout.topMargin: 4

        SettingLabel { text: "Hex" }
        Field {
            id: hex
            implicitWidth: 110
            text: Theme.accent.toString()
            font.family: "Consolas"
            maximumLength: 7
            validator: RegularExpressionValidator { regularExpression: /^#[0-9a-fA-F]{6}$/ }
            onAccepted: Theme.setAccent(text)
        }
        Rectangle {
            implicitWidth: 32
            implicitHeight: 32
            color: hex.acceptableInput ? hex.text : Theme.accent
            border.color: Theme.line
        }
        IconButton {
            text: "Apply"
            enabled: hex.acceptableInput && !Qt.colorEqual(Theme.accent, hex.text)
            onClicked: Theme.setAccent(hex.text)
        }
        IconButton {
            text: "Reset"
            enabled: !Qt.colorEqual(Theme.accent, Theme.defaultAccent)
            onClicked: Theme.setAccent(Theme.defaultAccent)
        }
    }
}
