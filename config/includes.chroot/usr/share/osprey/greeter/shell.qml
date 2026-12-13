//@ pragma IconTheme Papirus-Dark
// Osprey login screen (greetd greeter). Runs inside /usr/share/osprey/greeter/hyprland.lua.
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Greetd

ShellRoot {
    id: root

    property var users: []          // [{ name, full }]
    // Joined to a directory (Settings › Users › Network Accounts: sssd): network accounts aren't in
    // /etc/passwd, so "Other User" lets you type the account name.
    property bool network: false
    Process { running: true; command: ["systemctl", "is-active", "-q", "sssd"]; onExited: code => root.network = code === 0 }
    readonly property var choices: network ? users.concat([{ name: "", full: I18n.tr("Other User…"), other: true }]) : users
    property int selected: 0
    property string error: ""
    property string otherName: ""
    readonly property var user: choices[selected] ?? null

    function login(password) {
        if (!user) return
        if (openSession) { error = ""; activate.running = true; return }
        const name = user.other ? otherName.trim() : user.name
        if (!name) { error = I18n.tr("Enter an account name"); return }
        error = ""
        pending = password
        Greetd.createSession(name)
    }
    property string pending: ""
    signal failed()

    // Guests (Settings › Users › Allow guests to log in): Osprey's guest account has no password.
    property bool guests: false
    Process { running: true; command: ["test", "-e", "/etc/osprey/guest"]; onExited: code => root.guests = code === 0 }
    readonly property bool guest: guests && user?.name === "guest"

    // Switch User: who is logged in already (account -> session). Picking them goes back to their session,
    // where the lock screen asks the password. Asked again whenever another account is picked.
    property var sessions: ({})
    readonly property string openSession: user && !user.other ? (sessions[user.name] ?? "") : ""
    onSelectedChanged: sessionProbe.running = true
    Process {
        id: sessionProbe
        running: true
        command: ["sh", "-c", "loginctl list-users --no-legend | while read -r _ u _; do " +
                  "s=$(loginctl show-user \"$u\" -p Display --value); [ -z \"$s\" ] || echo \"$u $s\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = {}
                for (const l of text.split("\n")) { const f = l.trim().split(" "); if (f.length === 2) m[f[0]] = f[1] }
                root.sessions = m
            }
        }
    }
    Process {
        id: activate
        command: ["loginctl", "activate", root.openSession]
        onExited: code => {
            if (code !== 0) { root.error = I18n.tr("Couldn't switch to that session"); sessionProbe.running = true }
            // The extra login screen (osprey-greeter@.service) has done its job: greetd ends with it.
            else if (Quickshell.env("OSPREY_GREETER_SWITCH")) Qt.quit()
        }
    }

    // Session: the Osprey desktop, or Game Mode (Steam Big Picture in gamescope) once Steam is installed.
    property string session: "desktop"
    property bool hasGame: false

    // Settings › Appearance › Use on the login screen: /etc/osprey/login-theme.json (written by osprey-theme,
    // a theme that comes with Osprey). Without it, the standard look below.
    property var look: ({})
    FileView {
        path: "/etc/osprey/login-theme.json"
        printErrors: false
        onLoaded: { try { root.look = JSON.parse(text()) } catch (e) { root.look = {} } }
    }
    readonly property bool hud: look.hud === true
    readonly property color accent: look.colors?.accent ?? "white"
    readonly property string font: look.font || "Inter"
    readonly property string display: look.displayFont || "Inter"
    // Text, and the fill and outline of the fields and avatar.
    readonly property color ink: hud ? accent : "white"
    readonly property color field: hud ? Qt.rgba(0, 0, 0, 0.45) : Qt.rgba(1, 1, 1, 0.18)
    readonly property color edge: hud ? accent : "transparent"
    Process {
        running: true
        command: ["sh", "-c", "command -v gamescope >/dev/null && [ -x /usr/games/steam ] && echo yes"]
        stdout: StdioCollector { onStreamFinished: root.hasGame = text.trim() === "yes" }
    }

    FileView {
        path: "/etc/passwd"
        onLoaded: {
            root.users = text().split("\n")
                .map(l => l.split(":"))
                .filter(f => f.length > 6 && +f[2] >= 1000 && +f[2] < 60000 && !/nologin|false$/.test(f[6]))
                .map(f => ({ name: f[0], full: (f[4] || "").split(",")[0] || f[0] }))
        }
    }

    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (responseRequired) { Greetd.respond(root.pending); root.pending = "" }
            else if (error) root.error = message
        }
        function onAuthFailure(message) {
            root.error = "Incorrect password"
            Greetd.cancelSession()
            root.failed()
        }
        // Output to the journal, not the text console (no banner flash before the desktop draws).
        // greetd joins this argv with spaces and runs it via `sh -c "exec …"`: no nested shells or quoting.
        function onReadyToLaunch() { Greetd.launch(["systemd-cat", "-t", "osprey-session", "osprey-session", root.session]) }
        function onError(message) { root.error = message }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property ShellScreen modelData
            readonly property bool primary: modelData === Quickshell.screens[0]
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "black"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "osprey-greeter"
            WlrLayershell.keyboardFocus: primary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Image {
                id: wall
                anchors.fill: parent
                source: root.look.wallpaper ? "file://" + root.look.wallpaper : "/usr/share/osprey/wallpapers/default.jpg"
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(win.width, win.height)
                visible: false
            }
            MultiEffect {
                anchors.fill: parent
                source: wall
                blurEnabled: true
                blur: root.hud ? 0.7 : 1.0
                blurMax: 48
                brightness: root.hud ? -0.5 : -0.15     // HUD: dimmer, so the rings in front stand out
            }
            Image {             // HUD themes: the reactor rings in the middle, as on the lock screen
                visible: root.hud && win.primary && root.look.lockRing !== ""
                anchors { centerIn: parent; verticalCenterOffset: -40 }
                width: 360; height: 360
                source: root.look.lockRing ? "file://" + root.look.lockRing : ""
                sourceSize: Qt.size(360, 360)
            }

            SystemClock { id: clock; precision: SystemClock.Minutes }

            ColumnLayout {
                visible: win.primary
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: parent.height * 0.08 }
                spacing: 0
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatDateTime(clock.date, "dddd, MMMM d")
                    color: root.hud ? root.accent : Qt.rgba(1, 1, 1, 0.85)
                    opacity: root.hud ? 0.75 : 1
                    font { family: root.font; pixelSize: 22; weight: Font.Medium; capitalization: root.hud ? Font.AllUppercase : Font.MixedCase; letterSpacing: root.hud ? 3 : 0 }
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatDateTime(clock.date, "h:mm AP").replace(/\s*[AP]M$/i, "")
                    color: root.hud ? root.accent : Qt.rgba(1, 1, 1, 0.92)
                    font { family: root.display; pixelSize: root.hud ? 84 : 110; weight: Font.Bold }
                }
            }

            ColumnLayout {
                id: login
                visible: win.primary
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: parent.height * 0.12 }
                spacing: 12

                Connections { target: root; function onFailed() { shake.restart() } }
                SequentialAnimation {
                    id: shake
                    loops: 3
                    NumberAnimation { target: login; property: "anchors.horizontalCenterOffset"; to: 12; duration: 40 }
                    NumberAnimation { target: login; property: "anchors.horizontalCenterOffset"; to: -12; duration: 80 }
                    NumberAnimation { target: login; property: "anchors.horizontalCenterOffset"; to: 0; duration: 40 }
                }

                // Avatar: initial in a circle (click to switch user when there are several).
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 76; implicitHeight: 76; radius: root.hud ? 0 : 38
                    color: root.hud ? root.field : Qt.rgba(1, 1, 1, 0.2)
                    border.color: root.edge
                    Text {
                        anchors.centerIn: parent
                        text: (root.user?.full ?? "?").charAt(0).toUpperCase()
                        color: root.ink
                        font { family: root.hud ? root.display : "Inter"; pixelSize: 32; weight: Font.DemiBold }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: root.choices.length > 1
                        onClicked: root.selected = (root.selected + 1) % root.choices.length
                    }
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.guest ? I18n.tr("Guest") : root.user?.full ?? ""
                    color: root.ink
                    font { family: root.font; pixelSize: root.hud ? 17 : 15; weight: Font.DemiBold; capitalization: root.hud ? Font.AllUppercase : Font.MixedCase; letterSpacing: root.hud ? 2 : 0 }
                }
                Rectangle {          // network account name (Other User)
                    Layout.alignment: Qt.AlignHCenter
                    visible: root.user?.other ?? false
                    implicitWidth: 220; implicitHeight: 34; radius: root.hud ? 0 : 17
                    color: root.field
                    border.color: root.edge
                    TextInput {
                        id: acct
                        anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                        verticalAlignment: TextInput.AlignVCenter
                        horizontalAlignment: TextInput.AlignHCenter
                        color: "white"
                        font { family: root.font; pixelSize: 14 }
                        onTextChanged: root.otherName = text
                        onAccepted: pw.forceActiveFocus()
                        Text {
                            visible: !acct.text
                            anchors.centerIn: parent
                            text: I18n.tr("Account name")
                            color: Qt.rgba(1, 1, 1, 0.6)
                            font: acct.font
                        }
                    }
                }
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 220; implicitHeight: 34; radius: root.hud ? 0 : 17
                    color: root.field
                    border.color: root.edge
                    TextInput {
                        id: pw
                        anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                        verticalAlignment: TextInput.AlignVCenter
                        horizontalAlignment: TextInput.AlignHCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "●"
                        color: root.ink
                        font { family: root.font; pixelSize: 14 }
                        focus: win.primary
                        enabled: Greetd.state === GreetdState.Inactive
                        onAccepted: { root.login(text); text = "" }
                        // No password here for the guest, or for someone logged in already (their lock screen asks).
                        readonly property string hint: root.openSession ? I18n.tr("Switch to Session") : root.guest ? I18n.tr("Log In") : I18n.tr("Enter Password")
                        Text {
                            visible: !pw.text
                            anchors.centerIn: parent
                            text: root.hud ? pw.hint.toUpperCase() : pw.hint
                            color: root.hud ? root.accent : Qt.rgba(1, 1, 1, 0.6)
                            opacity: root.hud ? 0.7 : 1
                            font: pw.font
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        visible: root.guest || root.openSession !== ""
                        enabled: Greetd.state === GreetdState.Inactive
                        onClicked: root.login("")
                    }
                }
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    visible: root.hasGame
                    spacing: 6
                    Repeater {
                        model: [["desktop", "Osprey"], ["game", "Game Mode"]]
                        delegate: Rectangle {
                            required property var modelData
                            width: label.implicitWidth + 20; height: 22; radius: 11
                            color: root.session === modelData[0] ? Qt.rgba(1, 1, 1, 0.3) : Qt.rgba(1, 1, 1, 0.1)
                            Text { id: label; anchors.centerIn: parent; text: modelData[1]; color: "white"; font { family: root.font; pixelSize: 11 } }
                            MouseArea { anchors.fill: parent; onClicked: { root.session = modelData[0]; pw.forceActiveFocus() } }
                        }
                    }
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    visible: root.error !== ""
                    text: root.error
                    color: "#ffb4ab"
                    font { family: root.font; pixelSize: 12 }
                }
            }

            // Sleep / Restart / Shut Down.
            RowLayout {
                visible: win.primary
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 30 }
                spacing: 36
                Repeater {
                    model: [["Sleep", "suspend"], ["Restart", "reboot"], ["Shut Down", "poweroff"]]
                    delegate: Text {
                        required property var modelData
                        text: modelData[0]
                        color: root.hud ? root.accent : Qt.rgba(1, 1, 1, 0.75)
                        opacity: root.hud ? 0.8 : 1
                        font { family: root.font; pixelSize: root.hud ? 14 : 12; capitalization: root.hud ? Font.AllUppercase : Font.MixedCase; letterSpacing: root.hud ? 2 : 0 }
                        MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: Quickshell.execDetached(["systemctl", modelData[1]]) }
                    }
                }
            }
        }
    }
}
