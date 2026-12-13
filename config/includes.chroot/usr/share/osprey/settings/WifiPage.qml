import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "ui"

Page {
    id: page
    title: I18n.tr("Wi-Fi")

    readonly property var dev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var networks: (dev?.networks.values ?? []).slice().sort((a, b) => b.signalStrength - a.signalStrength)
    readonly property var current: networks.find(n => n.connected) ?? null
    property var asking: null

    Component.onCompleted: if (dev) dev.scannerEnabled = true
    Component.onDestruction: if (dev) dev.scannerEnabled = false

    function bars(s) { return s > 0.75 ? "excellent" : s > 0.5 ? "good" : s > 0.25 ? "ok" : "weak" }

    // Saved networks (for Limit data use) and Personal Hotspot come from nmcli: Quickshell doesn't show either.
    property var saved: []                  // saved Wi-Fi networks: {uuid, name, active, metered}
    property string iface: ""               // the Wi-Fi card, e.g. wlp2s0
    property string hostname: ""
    property bool hotspotSaved: false       // the "Hotspot" profile exists (made the first time it's turned on)
    property bool hotspotOn: false
    // Plain strings, not one object: the fields below are bound to them, and a binding only re-runs (and
    // replaces what's being typed) when a value really changes.
    property string hotspotSsid: ""
    property string hotspotPsk: ""
    property string newPassword: ""         // suggested until a hotspot is saved
    property string hotspotError: ""

    // nmcli -t: fields split by ":", with "\:" and "\\" escaped.
    function fields(line) {
        return line.replace(/\\\\/g, "\u0002").replace(/\\:/g, "\u0001").split(":")
                   .map(s => s.replace(/\u0001/g, ":").replace(/\u0002/g, "\\"))
    }
    Process {
        id: probe
        running: true
        command: ["sh", "-c", [
            "export LC_ALL=C",
            "hostname; echo @@",
            "head -c 9 /dev/urandom | base64 | tr '+/' 'xy'; echo @@",
            "list=$(nmcli -t -f UUID,TYPE,DEVICE connection show); echo \"$list\"; echo @@",
            "set -- $(echo \"$list\" | awk -F: '$2 == \"802-11-wireless\" { print \"uuid\", $1 }')",
            "[ $# = 0 ] || nmcli -t -f connection.uuid,connection.id,connection.metered,802-11-wireless.mode,802-11-wireless.ssid connection show \"$@\"",
            "echo @@; nmcli -t -f GENERAL.DEVICE,GENERAL.TYPE,GENERAL.METERED device show; echo @@",
            "nmcli -s -t -f 802-11-wireless.mode,802-11-wireless-security.psk connection show id Hotspot 2>/dev/null"
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const [host, pw, list, conns, devs, secret] = text.split("@@\n").concat(["", "", "", "", ""])
                page.hostname = host.trim()
                if (!page.newPassword) page.newPassword = pw.trim()
                const device = {}                       // connection uuid -> the device it's active on
                for (const l of list.split("\n")) { const f = page.fields(l); if (f[2]) device[f[0]] = f[2] }
                // A device's metered state: "yes"/"no" as set on the connection, "… (guessed)" when NetworkManager decided.
                const metered = {}
                let dev = "", iface = ""
                for (const l of devs.split("\n")) {
                    const f = page.fields(l)
                    if (f[0] === "GENERAL.DEVICE") dev = f[1]
                    else if (f[0] === "GENERAL.TYPE" && f[1] === "wifi" && !iface) iface = dev
                    else if (f[0] === "GENERAL.METERED") metered[dev] = f[1]
                }
                page.iface = iface
                const recs = []                         // one per saved Wi-Fi profile, keyed by nmcli's field names
                for (const l of conns.split("\n")) {
                    const f = page.fields(l), v = f.slice(1).join(":")
                    if (f[0] === "connection.uuid") recs.push({ uuid: v })
                    else if (recs.length) recs[recs.length - 1][f[0]] = v
                }
                let mode = "", psk = ""
                for (const l of secret.split("\n")) {
                    const f = page.fields(l)
                    if (f[0] === "802-11-wireless.mode") mode = f[1]
                    else if (f[0] === "802-11-wireless-security.psk" && mode === "ap") psk = f.slice(1).join(":")
                }
                const hs = recs.find(r => r["connection.id"] === "Hotspot" && r["802-11-wireless.mode"] === "ap")
                page.hotspotSaved = !!hs
                page.hotspotOn = !!hs && !!device[hs.uuid]
                page.hotspotSsid = hs?.["802-11-wireless.ssid"] ?? ""
                page.hotspotPsk = psk
                page.saved = recs.filter(r => r["802-11-wireless.mode"] !== "ap").map(r => ({
                    uuid: r.uuid, name: r["connection.id"], active: !!device[r.uuid],
                    metered: (device[r.uuid] ? metered[device[r.uuid]] : r["connection.metered"]) ?? ""
                }))
            }
        }
    }
    Timer { interval: 5000; running: true; repeat: true; onTriggered: probe.running = true }
    Command { id: nm; onDone: probe.running = true }

    function startHotspot() {
        const name = hsName.text.trim(), pw = hsPassword.text
        if (name === "" || encodeURIComponent(name).replace(/%../g, "x").length > 32)     // 32 bytes
            hotspotError = I18n.tr("The network name needs 1 to 32 characters.")
        else if (!/^[\x20-\x7e]{8,63}$/.test(pw))
            hotspotError = I18n.tr("The password needs 8 to 63 characters: letters, numbers and symbols, no accents.")
        else {
            hotspotError = ""
            // `hotspot` reuses a saved hotspot only when the network name matches: rename it first, or it'd add another.
            nm.run(["sh", "-c", "[ \"$(nmcli -g 802-11-wireless.mode connection show id Hotspot 2>/dev/null)\" != ap ] || nmcli connection modify id Hotspot 802-11-wireless.ssid \"$2\"\n"
                              + "nmcli device wifi hotspot ifname \"$1\" con-name Hotspot ssid \"$2\" password \"$3\"", "sh", iface, name, pw])
        }
    }

    Caption { visible: page.dev === null; text: I18n.tr("No Wi-Fi hardware found. Wired connections work automatically.") }

    Group {
        visible: page.dev !== null
        SRow {
            label: I18n.tr("Wi-Fi")
            icon: "network-wireless-symbolic"
            detail: !Networking.wifiEnabled ? "Off" : page.current ? "Connected to " + page.current.name : "Not connected"
            Toggle { checked: Networking.wifiEnabled; onToggled: on => Networking.wifiEnabled = on }
        }
    }

    Header { visible: Networking.wifiEnabled && page.dev !== null; text: I18n.tr("Networks") }
    Group {
        visible: Networking.wifiEnabled && page.dev !== null
        Repeater {
            model: page.networks
            delegate: ColumnLayout {
                id: net
                required property var modelData
                Layout.fillWidth: true
                spacing: 0
                SRow {
                    label: net.modelData.name
                    detail: net.modelData.connected ? "Connected" : net.modelData.known ? "Saved" : ""
                    icon: "network-wireless-signal-" + page.bars(net.modelData.signalStrength) + "-symbolic"
                    Text {
                        visible: net.modelData.security !== WifiSecurityType.Open
                        anchors.verticalCenter: parent.verticalCenter
                        text: "🔒"; font.pixelSize: Theme.t(11)
                    }
                    Button {
                        visible: net.modelData.known && !net.modelData.connected
                        text: I18n.tr("Forget")
                        onClicked: net.modelData.forget()
                    }
                    Button {
                        text: net.modelData.connected ? "Disconnect" : "Connect"
                        onClicked: {
                            const n = net.modelData
                            if (n.connected) n.disconnect()
                            else if (n.known || n.security === WifiSecurityType.Open) n.connect()
                            else page.asking = n
                        }
                    }
                }
                RowLayout {
                    visible: page.asking === net.modelData
                    Layout.fillWidth: true
                    Layout.margins: 10
                    Layout.leftMargin: 42
                    spacing: 8
                    Field {
                        id: psk
                        Layout.fillWidth: true
                        placeholder: I18n.tr("Password for ") + net.modelData.name
                        echoMode: TextInput.Password
                        onAccepted: t => { net.modelData.connectWithPsk(t); text = ""; page.asking = null }
                    }
                    Button { text: I18n.tr("Cancel"); onClicked: page.asking = null }
                    Button { text: I18n.tr("Join"); primary: true; onClicked: psk.accepted(psk.text) }
                }
            }
        }
        SRow { visible: page.networks.length === 0; label: I18n.tr("Looking for networks…") }
    }

    Header { visible: page.saved.length > 0; text: I18n.tr("Limit Data Use") }
    Group {
        visible: page.saved.length > 0
        Repeater {
            model: page.saved
            delegate: SRow {
                required property var modelData
                label: modelData.name
                detail: modelData.metered === "yes (guessed)" ? I18n.tr("On: detected as a metered connection, like a phone hotspot.")
                      : modelData.active ? I18n.tr("Connected") : ""
                Toggle {
                    checked: modelData.metered.startsWith("yes")
                    // Off: back to NetworkManager's guess, or "no" when its guess was what said yes.
                    onToggled: on => nm.run(["nmcli", "connection", "modify", "uuid", modelData.uuid, "connection.metered",
                                             on ? "yes" : modelData.metered === "yes (guessed)" ? "no" : "unknown"])
                }
            }
        }
    }
    Caption {
        visible: page.saved.length > 0
        text: I18n.tr("On these networks Osprey's background updates and app downloads wait for another connection. Downloads you start still run.")
    }

    Header { visible: page.dev !== null; text: I18n.tr("Personal Hotspot") }
    Group {
        visible: page.dev !== null
        SRow {
            label: I18n.tr("Hotspot")
            icon: "network-wireless-hotspot-symbolic"
            detail: page.hotspotOn ? I18n.tr("Sharing this computer's connection as “%1”", page.hotspotSsid) : I18n.tr("Off")
            Toggle {
                checked: page.hotspotOn
                enabled: !nm.running
                onToggled: on => on ? page.startHotspot() : nm.run(["nmcli", "connection", "down", "id", "Hotspot"])
            }
        }
        SRow {
            label: I18n.tr("Network name")
            Field {
                id: hsName
                text: page.hotspotSaved ? page.hotspotSsid : page.hostname
                onAccepted: if (page.hotspotOn) page.startHotspot()
            }
        }
        SRow {
            label: I18n.tr("Password")
            Field {
                id: hsPassword
                text: page.hotspotPsk || page.newPassword
                onAccepted: if (page.hotspotOn) page.startHotspot()
            }
        }
    }
    Caption { visible: page.hotspotError !== "" || nm.error !== ""; text: page.hotspotError || nm.error; color: Theme.red }
    Caption {
        visible: page.dev !== null
        text: I18n.tr("Most Wi-Fi cards can't join a network and share at the same time: share from Ethernet, or Wi-Fi disconnects while the hotspot is on.")
    }
}
