import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import Kleulir

// Settings → Users, for an administrator of an eos server: who may sign in, who else is
// an administrator, their passwords, and adding or deleting a user.
SettingsSection {
    id: root
    title: "Users"
    spacing: 8

    readonly property int adminCount: Server.users.filter(u => u.admin).length

    Hint { text: "Who may sign in to this server. An administrator may also change this list and the server's settings." }
    Hint {
        visible: Server.usersError.length > 0
        text: Server.usersError
        color: Theme.estimated
    }

    Repeater {
        model: Server.users

        delegate: ColumnLayout {
            id: userRow
            required property var modelData
            readonly property string name: modelData.username
            readonly property bool self: name === Session.username
            // The server keeps one administrator: the last one stays what they are.
            // One's own role and account are for another administrator to change,
            // so a slip does not lock this one out.
            readonly property bool locked: self || (modelData.admin && root.adminCount <= 1)
            property bool settingPassword: false
            Layout.fillWidth: true
            spacing: 6

            Flow {
                Layout.fillWidth: true
                spacing: Theme.gap

                Text {
                    width: 180
                    height: 28
                    text: userRow.name + (userRow.self ? "  (you)" : "")
                    color: Theme.text
                    font.pixelSize: Theme.fontBody
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
                Toggle {
                    text: "Administrator"
                    checked: userRow.modelData.admin
                    enabled: !userRow.locked
                    onClicked: Server.setUserAdmin(userRow.name, checked)
                }
                IconButton {
                    visible: !userRow.self   // one's own is under Account
                    text: userRow.settingPassword ? "Cancel" : "Set password"
                    labelSize: Theme.fontSmall
                    implicitHeight: 28
                    onClicked: {
                        userRow.settingPassword = !userRow.settingPassword
                        userPassword.text = ""
                        if (userRow.settingPassword)
                            userPassword.forceActiveFocus()
                    }
                }
                // Two clicks: with the user go their keys, devices, stars,
                // playlists, queue and share links, and none of it comes back.
                ConfirmButton {
                    visible: !userRow.self
                    enabled: !userRow.locked
                    label: "Delete"
                    confirmText: "Click again: deletes their playlists and stars too"
                    labelSize: Theme.fontSmall
                    implicitHeight: 28
                    onConfirmed: Server.deleteUser(userRow.name)
                }
            }
            Flow {
                visible: userRow.settingPassword
                Layout.fillWidth: true
                spacing: Theme.gap

                Field {
                    id: userPassword
                    placeholderText: "New password for " + userRow.name
                    echoMode: TextInput.Password
                    implicitWidth: 260
                    onAccepted: if (setUserPassword.enabled) setUserPassword.clicked()
                }
                OutlineButton {
                    id: setUserPassword
                    implicitHeight: 32
                    text: "Set"
                    enabled: userPassword.text.length > 0
                    onClicked: {
                        Server.setPassword(userRow.name, userPassword.text)
                        userPassword.text = ""
                        userRow.settingPassword = false
                    }
                }
            }
        }
    }

    // A new user. The name: letters, digits, dot, underscore and hyphen.
    Flow {
        Layout.fillWidth: true
        Layout.topMargin: 6
        spacing: Theme.gap

        Field {
            id: addName
            implicitWidth: 180
            placeholderText: "New user's name"
            validator: RegularExpressionValidator { regularExpression: /[A-Za-z0-9._-]{1,64}/ }
        }
        Field {
            id: addPassword
            implicitWidth: 180
            placeholderText: "Password"
            echoMode: TextInput.Password
            onAccepted: if (addUser.enabled) addUser.clicked()
        }
        Toggle {
            id: addAdmin
            implicitHeight: 32
            text: "Administrator"
        }
        OutlineButton {
            id: addUser
            implicitHeight: 32
            text: "Add user"
            enabled: addName.acceptableInput && addPassword.text.length > 0
                     && !Server.users.some(u => u.username === addName.text)
            onClicked: {
                Server.createUser(addName.text, addPassword.text, addAdmin.checked)
                addName.text = ""
                addPassword.text = ""
                addAdmin.checked = false
            }
        }
    }
}
