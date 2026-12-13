import QtQuick
import QtQuick.Layouts
import "ui"

// Sharing › Screen Sharing: a VNC app on another computer sees and controls this one (wayvnc through
// osprey-screen-sharing; sign-in with the account name and a password, encrypted with RSA-AES).
// Turning it on or off also opens or closes port 5900 in the firewall (settings-root: one password).
Page {
    id: page
    title: I18n.tr("Sharing")

    property bool sharing: false
    property bool want: false
    property bool hasPassword: false
    property string user: ""
    property string host: ""
    property var ips: []
    readonly property bool busy: fw.running || svc.running || pw.running

    Command {
        id: status
        onDone: (ok, out) => {
            const l = out.split("\n")
            page.sharing = l[0] === "on"
            page.hasPassword = l[1] === "password"
            page.user = l[2] ?? ""
            page.host = l[3] ?? ""
            page.ips = l.slice(4).filter(x => x)
        }
    }
    function refresh() { status.run(["osprey-screen-sharing", "status"]) }
    Component.onCompleted: refresh()

    // On: open the port first, so nothing starts if the password prompt is dismissed.
    // Off: stop sharing first, so it stops even then; the port closes after.
    function turn(on) {
        page.want = on
        if (on) fw.root(["fw-allow", "5900/tcp"]); else svc.run(["osprey-screen-sharing", "off"])
    }
    Command { id: fw; onDone: ok => { if (ok && page.want) svc.run(["osprey-screen-sharing", "on"]); else page.refresh() } }
    Command { id: svc; onDone: ok => { if (ok && !page.want) fw.root(["fw-delete", "5900/tcp"]); else page.refresh() } }
    Command { id: pw; onDone: page.refresh() }

    Group {
        SRow {
            label: I18n.tr("Screen Sharing")
            icon: "preferences-system-sharing-symbolic"
            detail: page.sharing ? I18n.tr("On. People with the password can see and control this computer.")
                  : page.hasPassword ? I18n.tr("Let someone on another computer see and control this one.")
                  : I18n.tr("Set a password below first.")
            Toggle { checked: page.sharing; enabled: (page.hasPassword || page.sharing) && !page.busy; onToggled: on => page.turn(on) }
        }
        SRow {
            label: I18n.tr("Password")
            detail: page.hasPassword ? I18n.tr("Set. Type a new one to change it.") : I18n.tr("People connecting sign in with your account name and this password.")
            Field {
                id: pass
                implicitWidth: 180
                echoMode: TextInput.Password
                placeholder: I18n.tr("8 or more characters")
                onAccepted: t => setPass.clicked()
            }
            Button {
                id: setPass
                text: I18n.tr("Set")
                enabled: pass.text.length >= 8 && !page.busy
                onClicked: { if (enabled) { pw.run(["osprey-screen-sharing", "password"], pass.text); pass.text = "" } }
            }
        }
    }
    Caption {
        readonly property string err: fw.error || svc.error || pw.error || status.error
        visible: err !== ""
        text: err
        color: Theme.red
    }

    Header { visible: page.sharing; text: I18n.tr("How to Connect") }
    Group {
        visible: page.sharing
        Repeater {
            model: page.ips
            delegate: SRow {
                required property var modelData
                label: I18n.tr("Address")
                Text { text: "vnc://" + modelData + ":5900"; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(12) } }
            }
        }
        SRow { visible: page.ips.length === 0; label: I18n.tr("Address"); detail: I18n.tr("Not connected to a network.") }
        SRow { label: I18n.tr("Computer name"); Text { text: page.host + ".local"; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(12) } } }
        SRow { label: I18n.tr("Account name"); Text { text: page.user; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(12) } } }
    }
    Caption {
        text: I18n.tr("Only the main display is shared, and only while you're logged in. Connect with a VNC app that supports RSA-AES encryption, such as TigerVNC or RealVNC Viewer. macOS Screen Sharing can't connect: it doesn't support that encryption.")
    }
}
