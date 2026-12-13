import QtQuick
import QtQuick.Layouts
import "ui"

// Developer › Local Domains: myapp.osprey reaches this computer, and https:// to it is trusted (osprey-dev).
// A section for a Settings page: `DevDomains {}`.
ColumnLayout {
    id: dev
    Layout.fillWidth: true
    spacing: 8

    property bool domainsOn: false   // the switch: NetworkManager's dnsmasq answers .osprey (changes system DNS)
    property bool works: false       // a .osprey name resolves to 127.0.0.1 right now
    property bool https: false
    property string certs: ""

    Command {
        id: status
        onDone: (ok, out) => {
            const v = {}
            for (const l of out.split("\n")) { const i = l.indexOf(" "); if (i > 0) v[l.slice(0, i)] = l.slice(i + 1) }
            dev.domainsOn = v.domains === "on"
            dev.works = v.resolves === "yes"
            dev.https = v.https === "yes"
            dev.certs = v.certs ?? ""
        }
    }
    function refresh() { status.run(["osprey-dev", "status"]) }
    Component.onCompleted: refresh()

    // NetworkManager starts its dnsmasq just after the reload returns: look again a moment later.
    Command { id: domains; onDone: { dev.refresh(); again.start() } }
    Timer { id: again; interval: 2000; onTriggered: dev.refresh() }
    Command { id: setup; onDone: dev.refresh() }

    Header { text: I18n.tr("Local Domains") }
    Group {
        SRow {
            label: I18n.tr(".osprey Domains")
            detail: dev.works ? I18n.tr("On. Every name ending in .osprey, like myapp.osprey, is this computer.")
                  : dev.domainsOn ? I18n.tr("On, but .osprey names don't work yet.")
                  : I18n.tr("Names like myapp.osprey reach servers running on this computer.")
            Toggle { checked: dev.domainsOn; enabled: !domains.running; onToggled: on => domains.root(["dev-domains", on ? "on" : "off"]) }
        }
        SRow {
            label: I18n.tr("Local HTTPS")
            detail: dev.https ? I18n.tr("Set up. Firefox, Chromium and command-line tools trust certificates made here.")
                  : I18n.tr("Certificates your browsers trust, for https:// on this computer (mkcert).")
            Button {
                visible: !dev.https
                text: setup.running ? I18n.tr("Setting Up…") : I18n.tr("Set Up Local HTTPS")
                enabled: !setup.running
                onClicked: setup.run(["osprey-dev", "https"])
            }
        }
        SRow {
            visible: dev.https
            label: I18n.tr("Certificates")
            detail: dev.certs
        }
    }
    Caption {
        readonly property string err: domains.error || setup.error
        visible: err !== ""
        text: err
        color: Theme.red
    }
    Caption {
        text: I18n.tr("Example: start a server on port 3000 and open http://myapp.osprey:3000. For https://, osprey-dev cert myapp prints the certificate and key to give the server.")
    }
}
