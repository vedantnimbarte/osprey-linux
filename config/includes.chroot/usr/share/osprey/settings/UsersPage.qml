import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"

// Users: the people with an account here (uid 1000+), administrators (the sudo group), adding and
// deleting accounts, automatic login (greetd) and guests. Changes go through settings-root.
Page {
    id: page
    title: I18n.tr("Users")

    readonly property string me: Quickshell.env("USER")
    property var users: []          // {name, full, admin}
    property string autologin: ""
    property bool adding: false
    property var confirmDelete: null
    property bool keepHome: true
    // Guests: Osprey's guest account (/etc/osprey/guest marks it) is the toggle below, not a person in the list.
    property bool guest: false
    Process { id: guestProbe; running: true; command: ["test", "-e", "/etc/osprey/guest"]; onExited: code => { page.guest = code === 0; page.parse() } }

    FileView { id: passwd; path: "/etc/passwd"; onLoaded: page.parse() }
    FileView { id: groups; path: "/etc/group"; onLoaded: page.parse() }
    FileView {
        id: greetd
        path: "/etc/greetd/config.toml"
        onLoaded: page.autologin = (/^\[initial_session\][^\[]*?^user\s*=\s*"([^"]*)"/m.exec(text()) ?? [, ""])[1]
    }
    function parse() {
        const sudo = ((groups.text().split("\n").find(l => l.startsWith("sudo:")) ?? "").split(":")[3] ?? "").split(",")
        users = passwd.text().split("\n").map(l => l.split(":"))
            .filter(f => f.length >= 7 && Number(f[2]) >= 1000 && Number(f[2]) < 60000 && !/(nologin|false)$/.test(f[6]))
            .filter(f => !(page.guest && f[0] === "guest"))
            .map(f => ({ name: f[0], full: f[4].split(",")[0] || f[0], admin: sudo.includes(f[0]) }))
    }
    Command {
        id: helper
        onDone: ok => {
            passwd.reload(); groups.reload(); greetd.reload(); guestProbe.running = true
            if (ok) page.adding = false
        }
    }

    function accountName(full) {
        const s = full.toLowerCase()
        return (s.normalize ? s.normalize("NFD") : s).replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9_-]+/g, "").slice(0, 32)
    }

    Group {
        Repeater {
            model: page.users
            delegate: SRow {
                required property var modelData
                readonly property bool self: modelData.name === page.me
                label: modelData.full + (self ? " (you)" : "")
                icon: "avatar-default-symbolic"
                detail: modelData.name + " · " + (modelData.admin ? "Admin" : "Standard")
                Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Admin"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
                Toggle {
                    checked: modelData.admin
                    enabled: !helper.running
                    onToggled: on => helper.root(["user-admin", modelData.name, on ? "on" : "off"])
                }
                Button { visible: !self; text: I18n.tr("Delete…"); destructive: true; onClicked: { page.keepHome = true; page.confirmDelete = modelData } }
            }
        }
        SRow {
            label: ""
            Button { text: I18n.tr("Add User…"); enabled: !page.adding; onClicked: page.adding = true }
        }
    }
    Caption { visible: helper.error !== ""; text: helper.error; color: Theme.red }

    // ---------------------------------------------------------------- new user
    Header { visible: page.adding; text: I18n.tr("New User") }
    Group {
        visible: page.adding
        SRow { label: I18n.tr("Full name"); Field { id: fullName; implicitWidth: 240 } }
        SRow {
            label: I18n.tr("Account name")
            detail: I18n.tr("Used for the home folder. Lowercase letters and digits.")
            Field { id: accName; implicitWidth: 240; placeholder: page.accountName(fullName.text) }
        }
        SRow { label: I18n.tr("Password"); Field { id: pw; implicitWidth: 240; echoMode: TextInput.Password } }
        SRow { label: I18n.tr("Verify"); Field { id: pw2; implicitWidth: 240; echoMode: TextInput.Password } }
        SRow {
            label: I18n.tr("Allow this user to administer this computer")
            Toggle { id: makeAdmin; checked: false; onToggled: on => checked = on }
        }
        SRow {
            id: create
            readonly property string name: accName.text.trim() || page.accountName(fullName.text)
            readonly property string problem: !/^[a-z_][a-z0-9_-]{0,31}$/.test(name) ? "Enter a name."
                                            : page.users.some(u => u.name === name) ? "There is already an account named " + name + "."
                                            : pw.text === "" ? "Enter a password." : pw.text !== pw2.text ? "The passwords don't match." : ""
            label: ""
            detail: problem
            Button { text: I18n.tr("Cancel"); onClicked: { page.adding = false; pw.text = ""; pw2.text = "" } }
            Button {
                text: helper.running ? "Creating…" : "Create User"
                primary: true
                enabled: create.problem === "" && !helper.running
                onClicked: {
                    helper.root(["user-add", create.name, fullName.text.trim(), makeAdmin.checked ? "admin" : "standard"], pw.text)
                    pw.text = ""; pw2.text = ""
                }
            }
        }
    }

    // ---------------------------------------------------------------- delete
    Rectangle {
        visible: page.confirmDelete !== null
        Layout.fillWidth: true
        implicitHeight: delCol.implicitHeight + 28
        radius: 10
        color: Qt.rgba(1, 0.27, 0.23, 0.12)
        border.color: Theme.red
        ColumnLayout {
            id: delCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 8
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: I18n.tr("Delete the account “%1”?", page.confirmDelete?.full ?? "")
                color: Theme.text
                font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
            }
            RowLayout {
                Toggle { checked: page.keepHome; onToggled: on => page.keepHome = on }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: page.keepHome ? "Keep the home folder (/home/" + (page.confirmDelete?.name ?? "") + ")."
                                        : "Erase the home folder too. Its files can't be recovered."
                    color: Theme.textDim
                    font { family: Theme.font; pixelSize: Theme.t(12) }
                }
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                Button { text: I18n.tr("Cancel"); onClicked: page.confirmDelete = null }
                Button {
                    text: I18n.tr("Delete User")
                    destructive: true
                    onClicked: { helper.root(["user-delete", page.confirmDelete.name, page.keepHome ? "keep" : "erase"]); page.confirmDelete = null }
                }
            }
        }
    }

    // ---------------------------------------------------------------- automatic login
    Header { text: I18n.tr("Login") }
    Group {
        SRow {
            label: I18n.tr("Log in automatically as")
            Select {
                // Never another administrator (e.g. the separate one from Setup Assistant); settings-root refuses too.
                options: [["off", "Off"]].concat(page.users.filter(u => !u.admin || u.name === page.me).map(u => [u.name, u.full]))
                value: page.autologin || "off"
                enabled: !helper.running
                onPicked: v => { if (v !== (page.autologin || "off")) helper.root(["autologin", v]) }
            }
        }
    }
    Caption { text: I18n.tr("With automatic login, the keyring (saved Wi-Fi passwords and API keys) stays locked until you type your password.") }
    Group {
        SRow {
            label: I18n.tr("Allow guests to log in")
            detail: I18n.tr("Guests log in without a password and can't administer this computer. Everything a guest does is erased when they log out.")
            Toggle {
                checked: page.guest
                enabled: !helper.running
                onToggled: on => helper.root(["guest", on ? "on" : "off"])
            }
        }
    }

    // ---------------------------------------------------------------- network accounts (Secure edition)
    // Active Directory or FreeIPA through realmd and sssd: people sign in with their organisation's account
    // (the login screen offers "Other User…"). Shown where the directory tools are installed.
    property bool hasRealm: false
    property string domain: ""
    Process {
        id: realmProbe
        running: true
        command: ["sh", "-c", "command -v realm >/dev/null || exit 3; realm list --name-only 2>/dev/null | head -1"]
        stdout: StdioCollector { onStreamFinished: page.domain = text.trim() }
        onExited: code => page.hasRealm = code !== 3
    }
    Command { id: realmHelper; onDone: realmProbe.running = true }

    Header { visible: page.hasRealm; text: I18n.tr("Network Accounts") }
    Group {
        visible: page.hasRealm && page.domain !== ""
        SRow {
            label: I18n.tr("Joined to %1", page.domain)
            icon: "network-workgroup-symbolic"
            detail: I18n.tr("People with an account there can sign in: choose Other User… on the login screen.")
            Button { text: I18n.tr("Leave…"); destructive: true; enabled: !realmHelper.running; onClicked: realmHelper.root(["domain-leave"]) }
        }
    }
    Group {
        visible: page.hasRealm && page.domain === ""
        SRow { label: I18n.tr("Domain"); Field { id: dom; implicitWidth: 240; placeholder: "corp.example.com" } }
        SRow { label: I18n.tr("Administrator account"); Field { id: domUser; implicitWidth: 240; placeholder: "Administrator" } }
        SRow { label: I18n.tr("Password"); Field { id: domPw; implicitWidth: 240; echoMode: TextInput.Password } }
        SRow {
            label: ""
            Button {
                text: realmHelper.running ? I18n.tr("Joining…") : I18n.tr("Join")
                primary: true
                enabled: !realmHelper.running && dom.text.trim() !== "" && domUser.text.trim() !== "" && domPw.text !== ""
                onClicked: { realmHelper.root(["domain-join", dom.text.trim(), domUser.text.trim()], domPw.text); domPw.text = "" }
            }
        }
    }
    Caption {
        visible: page.hasRealm
        text: realmHelper.error !== "" ? realmHelper.error : I18n.tr("Join an Active Directory or FreeIPA domain with an account that may add computers to it.")
        color: realmHelper.error !== "" ? Theme.red : Theme.textDim
    }
}
