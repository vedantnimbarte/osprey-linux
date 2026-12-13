import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"

// Privacy: what is using the microphone, camera and screen now (ui/Privacy.qml, the same as the menu bar's
// dots), Location Services, and what each Flatpak app may use: the portal's permission store, which
// `flatpak permissions` lists and `flatpak permission-set` changes (no root). An app gets rows there once it
// has asked for something.
Page {
    id: page
    title: I18n.tr("Privacy")

    readonly property var inUse: [[Privacy.mic, I18n.tr("Microphone"), "audio-input-microphone-symbolic"],
                                  [Privacy.camera, I18n.tr("Camera"), "camera-web-symbolic"],
                                  [Privacy.screen, I18n.tr("Screen"), "video-display-symbolic"]]
        .reduce((out, u) => out.concat(u[0].map(a => ({ name: a.name, what: u[1], icon: u[2] }))), [])

    Header { text: I18n.tr("In Use Now") }
    Group {
        Repeater {
            model: page.inUse
            delegate: SRow { required property var modelData; label: modelData.name; detail: modelData.what; icon: modelData.icon }
        }
        SRow { visible: page.inUse.length === 0; label: I18n.tr("No app is using the microphone, camera or screen.") }
    }
    Caption { text: I18n.tr("While one is, the menu bar shows a dot: orange for the microphone, green for the camera, purple for the screen.") }

    // geoclue gives apps a location only while the user's agent runs: osprey-location.service
    // (/usr/lib/osprey/location-agent), off until turned on here.
    property bool location: false
    Process {
        id: locationState
        running: true
        command: ["systemctl", "--user", "is-enabled", "-q", "osprey-location.service"]
        onExited: code => page.location = code === 0
    }
    Command { id: locationSwitch; onDone: locationState.running = true }

    Header { text: I18n.tr("Location Services") }
    Group {
        SRow {
            label: I18n.tr("Location Services")
            detail: I18n.tr("Apps can ask where you are. It's worked out from nearby Wi-Fi networks, with BeaconDB.")
            Toggle {
                checked: page.location
                onToggled: on => locationSwitch.run(["systemctl", "--user", on ? "enable" : "disable", "--now", "osprey-location.service"])
            }
        }
    }
    Caption { visible: locationSwitch.error !== ""; text: locationSwitch.error; color: Theme.red }

    // One per permission with a switch: { table, object, app, values }. `flatpak permissions` prints TABLE,
    // OBJECT, APP, PERMISSIONS (comma-separated), DATA, tab-separated when piped. Location's are
    // [accuracy, last used]; the others yes/no (background also "ask").
    property var perms: []
    readonly property var apps: perms.map(p => p.app).filter((a, i, all) => all.indexOf(a) === i).sort()
    Process {
        id: store
        running: true
        command: ["flatpak", "permissions"]
        stdout: StdioCollector {
            onStreamFinished: page.perms = text.split("\n").map(l => l.split("\t"))
                .filter(c => c.length >= 4 && c[2] && c[3] && (c[0] === "location" || ["yes", "no", "ask"].includes(c[3].split(",")[0])))
                .map(c => ({ table: c[0], object: c[1], app: c[2], values: c[3].split(",") }))
        }
    }
    Command { id: storeSet; onDone: store.running = true }

    function what(p) {
        const names = { camera: I18n.tr("Camera"), microphone: I18n.tr("Microphone"), speakers: I18n.tr("Speakers"),
                        location: I18n.tr("Location"), screenshot: I18n.tr("Take screenshots"),
                        background: I18n.tr("Run in the background"), notifications: I18n.tr("Notifications"),
                        wallpaper: I18n.tr("Set the wallpaper") }
        return names[p.table === "devices" ? p.object : p.table] ?? p.table + ": " + p.object
    }
    // Only the first value changes; location keeps its "last used" time.
    function set(p, on) {
        const first = p.table === "location" ? (on ? "EXACT" : "NONE") : (on ? "yes" : "no")
        storeSet.run(["flatpak", "permission-set", p.table, p.object, p.app, first].concat(p.values.slice(1)))
    }

    Header { text: I18n.tr("Flatpak Apps") }
    Caption {
        visible: page.apps.length === 0
        text: I18n.tr("Flatpak apps appear here once they ask for the camera, your location, a screenshot or to run in the background.")
    }
    Repeater {
        model: page.apps
        delegate: Group {
            id: app
            required property string modelData
            readonly property var entry: DesktopEntries.heuristicLookup(modelData)
            SRow { label: app.entry?.name ?? app.modelData; icon: app.entry?.icon || "application-x-executable" }
            Repeater {
                model: page.perms.filter(p => p.app === app.modelData)
                delegate: SRow {
                    required property var modelData
                    label: page.what(modelData)
                    Toggle { checked: !["no", "NONE"].includes(modelData.values[0]); onToggled: on => page.set(modelData, on) }
                }
            }
        }
    }
    Caption { visible: storeSet.error !== ""; text: storeSet.error; color: Theme.red }
    Caption { text: I18n.tr("Apps installed as Debian packages aren't sandboxed, so they can't be restricted here: they can use the camera, microphone and screen without asking.") }
}
