import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// Settings → Account: the server and the user signed in, a new password, logging out.
SettingsSection {
    title: "Account"

    GridLayout {
        columns: 2
        columnSpacing: 24
        rowSpacing: 6

        SettingLabel { text: "Server" }
        Text { text: Session.serverUrl; color: Theme.text; font.pixelSize: Theme.fontBody }

        SettingLabel { text: "Name" }
        // What kleulir calls the server where it names it (Play on, the strip under
        // the player bar). Empty: its address.
        Field {
            implicitWidth: 240
            text: Session.serverLabel
            placeholderText: Session.serverName
            maximumLength: 40
            onEditingFinished: Session.serverLabel = text
        }

        SettingLabel { text: "User" }
        Text {
            text: Session.username + (Session.admin ? "  (admin)" : "")
            color: Theme.text
            font.pixelSize: Theme.fontBody
        }

        SettingLabel { text: "Server type" }
        Text {
            text: Session.eosFeatures ? "eos (extended API available)" : "OpenSubsonic (standard API only)"
            color: Theme.text
            font.pixelSize: Theme.fontBody
        }
    }

    // A password of one's own. The key this device signed in with goes on working.
    ColumnLayout {
        id: ownPassword
        property bool open: false
        visible: Session.eosFeatures
        spacing: 8
        Layout.topMargin: 4

        OutlineButton {
            implicitHeight: 34
            text: ownPassword.open ? "Cancel" : "Change password"
            onClicked: {
                ownPassword.open = !ownPassword.open
                newPassword.text = ""
                repeatPassword.text = ""
                if (ownPassword.open)
                    newPassword.forceActiveFocus()
            }
        }
        Flow {
            visible: ownPassword.open
            Layout.fillWidth: true
            spacing: Theme.gap

            Field {
                id: newPassword
                implicitWidth: 200
                placeholderText: "New password"
                echoMode: TextInput.Password
            }
            Field {
                id: repeatPassword
                implicitWidth: 200
                placeholderText: "Again"
                echoMode: TextInput.Password
                onAccepted: if (changePassword.enabled) changePassword.clicked()
            }
            OutlineButton {
                id: changePassword
                implicitHeight: 32
                text: "Change"
                enabled: newPassword.text.length > 0 && newPassword.text === repeatPassword.text
                onClicked: {
                    Server.setPassword(Session.username, newPassword.text)
                    ownPassword.open = false
                    newPassword.text = ""
                    repeatPassword.text = ""
                }
            }
        }
        Hint {
            visible: ownPassword.open && repeatPassword.text.length > 0 && newPassword.text !== repeatPassword.text
            text: "The two don't match."
            color: Theme.estimated
        }
    }

    OutlineButton {
        // Two clicks, so a slip does not sign this device out (as a playlist's
        // Delete). Moving the pointer away takes the first click back.
        property bool armed: false
        implicitHeight: 34
        Layout.topMargin: 4
        text: armed ? "Click again to log out" : "Log out"
        // Forgets this device's key and returns to the login screen.
        // (The queue stays: on an eos server it is the user's, shared by their devices.)
        onClicked: {
            if (armed)
                Session.logout()
            else
                armed = true
        }
        onHoveredChanged: if (!hovered) armed = false
    }
}
