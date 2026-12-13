import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import "ui"

// Network: wired connections, VPNs (NetworkManager via nmcli) and the proxy (GNOME proxy settings,
// used by GTK apps and Firefox). Wi-Fi has its own page.
Page {
    id: page
    title: I18n.tr("Network")

    property var wired: []      // {device, state, uuid, connection, ip, metered}
    property var vpns: []       // {name, uuid, type, active}
    property var confirmDelete: null
    property var proxy: ({ mode: "none" })

    // nmcli -t: fields split by ":", with "\:" and "\\" escaped.
    function fields(line) {
        return line.replace(/\\\\/g, "\u0002").replace(/\\:/g, "\u0001").split(":")
                   .map(s => s.replace(/\u0001/g, ":").replace(/\u0002/g, "\\"))
    }

    Process {
        id: probe
        running: true
        command: ["sh", "-c", "export LC_ALL=C; nmcli -t -f DEVICE,TYPE,STATE,CON-UUID,CONNECTION device; echo @@; nmcli -t -f GENERAL.DEVICE,GENERAL.METERED,IP4.ADDRESS device show; echo @@; nmcli -t -f NAME,UUID,TYPE,ACTIVE connection show"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [devs, addrs, conns] = text.split("@@\n").concat(["", ""])
                const ip = {}, metered = {}
                let dev = ""
                for (const l of addrs.split("\n")) {
                    const f = page.fields(l)
                    if (f[0] === "GENERAL.DEVICE") dev = f[1]
                    else if (f[0] === "GENERAL.METERED") metered[dev] = f[1]
                    else if (f[0].startsWith("IP4.ADDRESS") && !ip[dev]) ip[dev] = (f[1] ?? "").replace(/\/\d+$/, "")
                }
                page.wired = devs.split("\n").map(page.fields).filter(f => f[1] === "ethernet")
                                 .map(f => ({ device: f[0], state: f[2], uuid: f[3], connection: f[4], ip: ip[f[0]] ?? "", metered: metered[f[0]] ?? "" }))
                page.vpns = conns.split("\n").map(page.fields).filter(f => f[2] === "vpn" || f[2] === "wireguard")
                                 .map(f => ({ name: f[0], uuid: f[1], type: f[2], active: f[3] === "yes" }))
            }
        }
    }
    Timer { interval: 3000; running: true; repeat: true; onTriggered: probe.running = true }

    Command { id: nm; onDone: probe.running = true }

    // ---------------------------------------------------------------- proxy
    readonly property var proxyKeys: [["mode", "org.gnome.system.proxy mode"], ["url", "org.gnome.system.proxy autoconfig-url"],
        ["httpHost", "org.gnome.system.proxy.http host"], ["httpPort", "org.gnome.system.proxy.http port"],
        ["httpsHost", "org.gnome.system.proxy.https host"], ["httpsPort", "org.gnome.system.proxy.https port"],
        ["socksHost", "org.gnome.system.proxy.socks host"], ["socksPort", "org.gnome.system.proxy.socks port"],
        ["ignore", "org.gnome.system.proxy ignore-hosts"]]
    Process {
        id: proxyProbe
        running: true
        command: ["sh", "-c", 'for k in "$@"; do gsettings get $k; done', "sh"].concat(page.proxyKeys.map(k => k[1]))
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n"), o = {}
                page.proxyKeys.forEach((k, i) => o[k[0]] = (lines[i] ?? "").replace(/^'(.*)'$/, "$1"))
                o.ignore = (o.ignore.match(/'[^']*'/g) ?? []).map(s => s.slice(1, -1)).join(", ")
                page.proxy = o
            }
        }
    }
    function gset(key, value) {
        Quickshell.execDetached(["gsettings", "set"].concat(key.split(" "), [value]))
        proxyAgain.restart()
    }
    Timer { id: proxyAgain; interval: 400; onTriggered: proxyProbe.running = true }
    // "host:port" for one proxy kind; empty clears it.
    function setServer(kind, t) {
        t = t.trim()
        const m = /^([A-Za-z0-9.\-]+|\[[0-9A-Fa-f:]+\]):(\d{1,5})$/.exec(t)
        if (t !== "" && (!m || Number(m[2]) < 1 || Number(m[2]) > 65535)) return
        gset("org.gnome.system.proxy." + kind + " host", "'" + (m ? m[1] : "") + "'")
        gset("org.gnome.system.proxy." + kind + " port", m ? m[2] : "0")
    }
    function server(kind) { const h = proxy[kind + "Host"] ?? ""; return h ? h + ":" + proxy[kind + "Port"] : "" }

    // ---------------------------------------------------------------- wired
    Header { text: I18n.tr("Ethernet") }
    Group {
        Repeater {
            model: page.wired
            delegate: ColumnLayout {
                id: eth
                required property var modelData
                Layout.fillWidth: true
                spacing: 0
                SRow {
                    label: eth.modelData.connection || "Ethernet"
                    icon: "network-wired-symbolic"
                    detail: eth.modelData.device + " · " + (eth.modelData.state === "connected" ? "Connected" + (eth.modelData.ip ? " · " + eth.modelData.ip : "")
                                                       : eth.modelData.state === "unavailable" ? "Cable unplugged" : eth.modelData.state.replace(/ \(.*\)$/, ""))
                    Button {
                        visible: eth.modelData.state !== "unavailable"
                        text: eth.modelData.state === "connected" ? "Disconnect" : "Connect"
                        onClicked: nm.run(["nmcli", "device", eth.modelData.state === "connected" ? "disconnect" : "connect", eth.modelData.device])
                    }
                }
                // The device's metered state: "yes"/"no" as set on the connection, "… (guessed)" when NetworkManager decided.
                SRow {
                    visible: eth.modelData.uuid !== ""
                    label: I18n.tr("Limit data use")
                    detail: eth.modelData.metered === "yes (guessed)" ? I18n.tr("On: detected as a metered connection, like a phone hotspot.")
                                                                    : I18n.tr("Background updates and app downloads wait while this is on.")
                    Toggle {
                        checked: eth.modelData.metered.startsWith("yes")
                        // Off: back to NetworkManager's guess, or "no" when its guess was what said yes.
                        onToggled: on => nm.run(["nmcli", "connection", "modify", "uuid", eth.modelData.uuid, "connection.metered",
                                                 on ? "yes" : eth.modelData.metered === "yes (guessed)" ? "no" : "unknown"])
                    }
                }
            }
        }
        SRow { visible: page.wired.length === 0; label: I18n.tr("No Ethernet port"); icon: "network-wired-symbolic" }
    }

    // ---------------------------------------------------------------- VPN
    Header { text: I18n.tr("VPN") }
    Group {
        Repeater {
            model: page.vpns
            delegate: SRow {
                required property var modelData
                label: modelData.name
                icon: "network-vpn-symbolic"
                detail: (modelData.type === "wireguard" ? "WireGuard" : "VPN") + " · " + (modelData.active ? "Connected" : "Not connected")
                Button { text: I18n.tr("Delete…"); destructive: true; onClicked: page.confirmDelete = modelData }
                Button {
                    text: modelData.active ? "Disconnect" : "Connect"
                    primary: !modelData.active
                    enabled: !nm.running
                    onClicked: nm.run(["nmcli", "connection", modelData.active ? "down" : "up", "uuid", modelData.uuid])
                }
            }
        }
        SRow {
            label: page.vpns.length ? "" : "No VPN connections"
            detail: page.vpns.length ? "" : "Import a WireGuard (.conf) or OpenVPN (.ovpn) file from your VPN provider."
            Button { text: I18n.tr("Import VPN Configuration…"); onClicked: picker.open() }
        }
    }
    Caption { visible: nm.error !== ""; text: nm.error; color: Theme.red }

    Rectangle {
        visible: page.confirmDelete !== null
        Layout.fillWidth: true
        implicitHeight: delRow.implicitHeight + 24
        radius: 10
        color: Qt.rgba(1, 0.27, 0.23, 0.12)
        border.color: Theme.red
        RowLayout {
            id: delRow
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 14 }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: I18n.tr("Delete the VPN “%1”? You'd need its configuration file to add it again.", page.confirmDelete?.name ?? "")
                color: Theme.text
                font { family: Theme.font; pixelSize: Theme.t(13) }
            }
            Button { text: I18n.tr("Cancel"); onClicked: page.confirmDelete = null }
            Button {
                text: I18n.tr("Delete")
                destructive: true
                onClicked: { nm.run(["nmcli", "connection", "delete", "uuid", page.confirmDelete.uuid]); page.confirmDelete = null }
            }
        }
    }

    FileDialog {
        id: picker
        title: I18n.tr("Import VPN Configuration")
        currentFolder: "file://" + Theme.home + "/Downloads"
        nameFilters: ["VPN configurations (*.conf *.ovpn)"]
        onAccepted: {
            const path = decodeURIComponent(String(selectedFile).replace(/^file:\/\//, ""))
            nm.run(["nmcli", "connection", "import", "type", /\.ovpn$/i.test(path) ? "openvpn" : "wireguard", "file", path])
        }
    }

    // ---------------------------------------------------------------- proxy
    Header { text: I18n.tr("Proxy") }
    Group {
        SRow {
            label: I18n.tr("Proxy")
            Segmented {
                options: [["none", "Off"], ["auto", "Automatic"], ["manual", "Manual"]]
                value: page.proxy.mode
                onPicked: v => page.gset("org.gnome.system.proxy mode", v)
            }
        }
        SRow {
            visible: page.proxy.mode === "auto"
            label: I18n.tr("Configuration URL")
            Field {
                implicitWidth: 280
                text: page.proxy.url ?? ""
                placeholder: "http://wpad/wpad.dat"
                onAccepted: t => /^(https?|file):\/\/\S+$|^$/.test(t.trim()) && page.gset("org.gnome.system.proxy autoconfig-url", "'" + t.trim().replace(/'/g, "") + "'")
            }
        }
        Repeater {
            model: page.proxy.mode === "manual" ? [["http", "Web proxy (HTTP)"], ["https", "Secure web proxy (HTTPS)"], ["socks", "SOCKS proxy"]] : []
            delegate: SRow {
                required property var modelData
                label: modelData[1]
                Field { implicitWidth: 220; text: page.server(modelData[0]); placeholder: "host:port"; onAccepted: t => page.setServer(modelData[0], t) }
            }
        }
        SRow {
            visible: page.proxy.mode === "manual"
            label: I18n.tr("Bypass proxy for")
            Field {
                implicitWidth: 280
                text: page.proxy.ignore ?? ""
                placeholder: "localhost, 127.0.0.0/8, *.local"
                onAccepted: t => {
                    const hosts = t.split(",").map(s => s.trim()).filter(s => s)
                    if (hosts.every(h => /^[A-Za-z0-9.*:\/\-_\[\]]+$/.test(h)))
                        page.gset("org.gnome.system.proxy ignore-hosts", "[" + hosts.map(h => "'" + h + "'").join(", ") + "]")
                }
            }
        }
    }
    Caption { text: I18n.tr("Type a value and press Return. The proxy is used by Firefox, GTK apps and most others that follow the system setting.") }
}
