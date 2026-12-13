import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import "ui"

// Displays: arrangement (drag), resolution, refresh rate, scale, rotation, mirroring, variable refresh rate,
// HDR, colour profile; casting to a TV; Night Shift.
// Changes apply at once through settings.json "monitors" (osprey.lua turns them into hl.monitor rules),
// and revert by themselves after 15 s unless kept, so a mode the screen can't show fixes itself.
Page {
    id: page
    title: I18n.tr("Displays")

    property var mons: []          // from hyprctl
    property string sel: ""        // selected output name
    property var previous: null    // monitors setting to go back to
    property int countdown: 0
    readonly property var cur: mons.find(m => m.name === sel) ?? mons[0] ?? null
    // The selected display's saved rule: VRR mode, HDR and colour profile aren't all in hyprctl's output.
    readonly property var mine: (Theme.prefs.monitors ?? []).find(r => r.output === cur?.name) ?? ({})
    property var profiles: []      // ICC files

    Process {
        id: probe
        running: true
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { page.mons = JSON.parse(text) } catch (e) { page.mons = [] }
                if (!page.mons.find(m => m.name === page.sel)) page.sel = (page.mons.find(m => m.focused) ?? page.mons[0])?.name ?? ""
            }
        }
    }
    Timer { id: reprobe; interval: 1200; onTriggered: probe.running = true }
    Process {
        id: iccList
        running: true
        command: ["sh", "-c", "find /usr/share/color/icc \"$HOME/.local/share/icc\" -maxdepth 2 -type f \\( -iname '*.icc' -o -iname '*.icm' \\) 2>/dev/null | sort"]
        stdout: StdioCollector { onStreamFinished: page.profiles = text.split("\n").filter(p => p) }
    }
    Process {
        id: importer
        property string dest
        onExited: code => { iccList.running = true; if (code === 0) page.change("icc", dest) }
    }
    // 2-in-1s and tablets (iio-sensor-proxy): offer automatic rotation of the built-in screen (osprey-autorotate).
    property bool accel: false
    Process {
        running: true
        command: ["gdbus", "call", "--system", "--dest", "net.hadess.SensorProxy", "--object-path", "/net/hadess/SensorProxy",
                  "--method", "org.freedesktop.DBus.Properties.Get", "net.hadess.SensorProxy", "HasAccelerometer"]
        stdout: StdioCollector { onStreamFinished: page.accel = text.includes("true") }
    }
    Timer {
        interval: 1000; repeat: true
        running: page.countdown > 0
        onTriggered: if (--page.countdown === 0) page.revert()
    }

    function size(m) {      // logical size on the desktop
        const rot = (m.transform ?? 0) % 2 === 1
        const w = Math.round(m.width / m.scale), h = Math.round(m.height / m.scale)
        return rot ? [h, w] : [w, h]
    }
    function modeOf(m) { return m.width + "x" + m.height + "@" + Number(m.refreshRate).toFixed(2) }
    function rules(changes) {
        return mons.map(m => {
            const saved = (Theme.prefs.monitors ?? []).find(r => r.output === m.name) ?? {}
            const c = Object.assign({ mode: modeOf(m), position: m.x + "x" + m.y, scale: m.scale, transform: m.transform ?? 0,
                                      disabled: !!m.disabled, mirror: m.mirrorOf && m.mirrorOf !== "none" ? m.mirrorOf : "",
                                      vrr: saved.vrr, hdr: saved.hdr, icc: saved.icc },
                                    changes[m.name] ?? {})
            const r = { output: m.name }
            // Kept while a display is off, so they're back when it's turned on again.
            if (c.vrr !== undefined) r.vrr = c.vrr
            if (c.hdr) r.hdr = true
            if (c.icc) r.icc = c.icc
            if (c.disabled) { r.disabled = true; return r }
            r.mode = c.mode; r.position = c.position; r.scale = c.scale; r.transform = c.transform
            if (c.mirror) r.mirror = c.mirror
            return r
        })
    }
    function apply(changes, confirm) {
        if (page.previous === null) page.previous = Theme.prefs.monitors ?? []
        Theme.set("monitors", rules(changes))
        page.countdown = confirm ? 15 : 0
        if (!confirm) page.previous = null
        reprobe.restart()
    }
    function keep() { page.countdown = 0; page.previous = null }
    function revert() {
        page.countdown = 0
        Theme.set("monitors", page.previous ?? [])
        page.previous = null
        reprobe.restart()
    }
    function change(field, value) {
        const c = {}
        c[page.cur.name] = {}
        c[page.cur.name][field] = value
        apply(c, true)
    }

    readonly property var modes: {
        const out = {}
        for (const s of (cur?.availableModes ?? [])) {
            const m = /^(\d+)x(\d+)@([\d.]+)Hz$/.exec(s)
            if (!m) continue
            const k = m[1] + "x" + m[2]
            ;(out[k] = out[k] ?? []).push(Number(m[3]))
        }
        return out
    }
    readonly property var resolutions: Object.keys(modes).sort((a, b) => {
        const [aw, ah] = a.split("x").map(Number), [bw, bh] = b.split("x").map(Number)
        return bw * bh - aw * ah
    })

    // ---------------------------------------------------------------- confirm bar
    Rectangle {
        visible: page.countdown > 0
        Layout.fillWidth: true
        implicitHeight: 48
        radius: 10
        color: Theme.accent
        RowLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
            Text {
                Layout.fillWidth: true
                text: I18n.tr("Keep these display settings? Reverting in ") + page.countdown + " s."
                color: "white"
                font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
            }
            Button { text: I18n.tr("Revert"); onClicked: page.revert() }
            Button { text: I18n.tr("Keep"); onClicked: page.keep() }
        }
    }

    // ---------------------------------------------------------------- arrangement
    Group {
        visible: page.mons.length > 1
        Item {
            id: canvas
            Layout.fillWidth: true
            implicitHeight: 200
            readonly property var bounds: {
                let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9
                for (const m of page.mons.filter(m => !m.disabled)) {
                    const [w, h] = page.size(m)
                    x0 = Math.min(x0, m.x); y0 = Math.min(y0, m.y); x1 = Math.max(x1, m.x + w); y1 = Math.max(y1, m.y + h)
                }
                return { x: x0, y: y0, w: Math.max(1, x1 - x0), h: Math.max(1, y1 - y0) }
            }
            readonly property real k: Math.min((width - 80) / (bounds.w * 1.6), (height - 40) / (bounds.h * 1.4))
            readonly property real ox: (width - bounds.w * k) / 2
            readonly property real oy: (height - bounds.h * k) / 2

            Repeater {
                model: page.mons.filter(m => !m.disabled)
                delegate: Rectangle {
                    id: box
                    required property var modelData
                    readonly property var sz: page.size(modelData)
                    x: canvas.ox + (modelData.x - canvas.bounds.x) * canvas.k
                    y: canvas.oy + (modelData.y - canvas.bounds.y) * canvas.k
                    width: sz[0] * canvas.k
                    height: sz[1] * canvas.k
                    radius: 4
                    color: Theme.dark ? "#3a3a3c" : "#d1d1d6"
                    border { width: page.sel === modelData.name ? 2 : 1; color: page.sel === modelData.name ? Theme.accent : Theme.stroke }
                    Text {
                        anchors.centerIn: parent
                        text: box.modelData.name
                        color: Theme.text
                        font { family: Theme.font; pixelSize: Theme.t(11) }
                    }
                    Rectangle {      // menu bar marks the main display (where the first desktop is)
                        visible: box.modelData.focused
                        anchors { top: parent.top; left: parent.left; right: parent.right; margins: 2 }
                        height: 3; color: "white"; opacity: 0.8
                    }
                    MouseArea {
                        anchors.fill: parent
                        drag.target: box
                        onPressed: page.sel = box.modelData.name
                        onReleased: {
                            // Snap next to the nearest other display, then store logical positions.
                            const me = box.modelData
                            const [w, h] = box.sz
                            const px = canvas.bounds.x + (box.x - canvas.ox) / canvas.k
                            const py = canvas.bounds.y + (box.y - canvas.oy) / canvas.k
                            let best = null
                            for (const o of page.mons.filter(o => o.name !== me.name && !o.disabled)) {
                                const [ow, oh] = page.size(o)
                                const cy = Math.max(o.y - h + 1, Math.min(o.y + oh - 1, py))
                                const cx = Math.max(o.x - w + 1, Math.min(o.x + ow - 1, px))
                                const alignY = Math.abs(cy - o.y) < 60 ? o.y : Math.round(cy)
                                const alignX = Math.abs(cx - o.x) < 60 ? o.x : Math.round(cx)
                                for (const c of [[o.x - w, alignY], [o.x + ow, alignY], [alignX, o.y - h], [alignX, o.y + oh]]) {
                                    const d = Math.hypot(c[0] - px, c[1] - py)
                                    if (!best || d < best.d) best = { d: d, x: c[0], y: c[1] }
                                }
                            }
                            if (!best) return
                            const pos = {}
                            pos[me.name] = { x: best.x, y: best.y }
                            // Normalise so the layout starts at 0,0.
                            const all = page.mons.filter(m => !m.disabled).map(m => ({ name: m.name, x: pos[m.name]?.x ?? m.x, y: pos[m.name]?.y ?? m.y }))
                            const mx = Math.min(...all.map(a => a.x)), my = Math.min(...all.map(a => a.y))
                            const changes = {}
                            for (const a of all) changes[a.name] = { position: (a.x - mx) + "x" + (a.y - my) }
                            page.apply(changes, false)
                        }
                    }
                }
            }
        }
    }
    Caption { visible: page.mons.length > 1; text: I18n.tr("Drag displays to arrange them. Click one to change its settings.") }

    // ---------------------------------------------------------------- selected display
    Header { text: page.cur ? (page.cur.description || page.cur.name) : "" }
    Group {
        visible: page.cur !== null
        SRow {
            visible: page.mons.length > 1
            label: I18n.tr("Use as")
            Select {
                options: [["", "Extended display"], ["off", "Off"]].concat(page.mons.filter(m => m.name !== page.cur?.name).map(m => [m.name, "Mirror " + m.name]))
                value: page.cur?.disabled ? "off" : (page.cur?.mirrorOf && page.cur.mirrorOf !== "none" ? page.cur.mirrorOf : "")
                onPicked: v => {
                    const c = {}
                    c[page.cur.name] = v === "off" ? { disabled: true } : { disabled: false, mirror: v }
                    page.apply(c, true)
                }
            }
        }
        SRow {
            label: I18n.tr("Resolution")
            Select {
                options: page.resolutions.map(r => [r, r.replace("x", " × ")])
                value: page.cur ? page.cur.width + "x" + page.cur.height : ""
                onPicked: v => page.change("mode", v + "@" + Math.max(...page.modes[v]).toFixed(2))
            }
        }
        SRow {
            label: I18n.tr("Refresh rate")
            Select {
                readonly property string res: page.cur ? page.cur.width + "x" + page.cur.height : ""
                options: (page.modes[res] ?? []).slice().sort((a, b) => b - a).map(r => [r.toFixed(2), Math.round(r) + " Hz"])
                value: page.cur ? Number(page.cur.refreshRate).toFixed(2) : ""
                onPicked: v => page.change("mode", res + "@" + v)
            }
        }
        SRow {
            label: I18n.tr("Scale")
            detail: I18n.tr("Larger makes text and windows bigger.")
            Select {
                options: [1, 1.25, 1.5, 1.6, 1.75, 2, 2.5, 3].map(s => [s, Math.round(s * 100) + "%"])
                value: page.cur ? [1, 1.25, 1.5, 1.6, 1.75, 2, 2.5, 3].reduce((a, b) => Math.abs(b - page.cur.scale) < Math.abs(a - page.cur.scale) ? b : a) : 1
                onPicked: v => page.change("scale", v)
            }
        }
        SRow {
            visible: page.accel && /^(eDP|DSI|LVDS)/.test(page.cur?.name ?? "")
            label: I18n.tr("Rotate automatically")
            detail: I18n.tr("Turns the screen when you turn the computer.")
            Toggle { checked: Theme.prefs.autoRotate; onToggled: on => Theme.set("autoRotate", on) }
        }
        SRow {
            label: I18n.tr("Rotation")
            Select {
                options: [[0, "Standard"], [1, "90°"], [2, "180°"], [3, "270°"]]
                value: (page.cur?.transform ?? 0) % 4
                onPicked: v => page.change("transform", v)
            }
        }
        SRow {
            label: I18n.tr("Variable refresh rate")
            detail: I18n.tr("Smoother games and video on FreeSync, G-Sync and Adaptive-Sync displays.")
            Select {
                // Hyprland's vrr modes; osprey.lua's default for every display is 2.
                options: [[0, I18n.tr("Off")], [1, I18n.tr("On")], [2, I18n.tr("Full-screen only")], [3, I18n.tr("Full-screen games and video")]]
                value: page.mine.vrr ?? 2
                onPicked: v => page.change("vrr", v)
            }
        }
        SRow {
            label: I18n.tr("HDR")
            // hyprctl doesn't say which displays can show HDR, so every display offers it.
            detail: I18n.tr("For HDR displays. If the picture looks wrong, it changes back by itself.")
            Toggle { checked: page.mine.hdr ?? false; onToggled: on => page.change("hdr", on) }
        }
        SRow {
            label: I18n.tr("Colour profile")
            detail: page.mine.hdr ? I18n.tr("Not used while HDR is on.") : I18n.tr("Matches colours to a calibrated screen.")
            Select {
                options: [["", I18n.tr("Default")]].concat(page.profiles.map(p => [p, p.split("/").pop().replace(/\.ic[cm]$/i, "")]))
                value: page.mine.icc ?? ""
                onPicked: v => page.change("icc", v)
            }
            Button { text: I18n.tr("Import…"); onClicked: iccPicker.open() }
        }
    }
    FileDialog {
        id: iccPicker
        title: I18n.tr("Import a Colour Profile")
        currentFolder: "file://" + Theme.home + "/Downloads"
        nameFilters: ["Colour profiles (*.icc *.icm *.ICC *.ICM)"]
        onAccepted: {
            const path = decodeURIComponent(String(selectedFile).replace(/^file:\/\//, ""))
            importer.dest = Theme.home + "/.local/share/icc/" + path.split("/").pop()
            if (path === importer.dest) return page.change("icc", path)
            importer.command = ["install", "-D", "-m", "644", path, importer.dest]
            importer.running = true
        }
    }
    Caption {
        visible: (Theme.prefs.monitors ?? []).length > 0
        text: "<a href='#'>Use automatic settings for all displays</a>"
        textFormat: Text.StyledText
        linkColor: Theme.accent
        onLinkActivated: { page.previous = null; Theme.set("monitors", []); reprobe.restart() }
    }
    Group {
        SRow {
            label: I18n.tr("Cast to a TV")
            icon: "video-display-symbolic"
            detail: I18n.tr("Show your screen on a TV or wireless display (Miracast or Chromecast). Installs GNOME Network Displays the first time.")
            // osprey-get install is a no-op when it's there already.
            Button { text: I18n.tr("Cast to a TV…"); onClicked: Quickshell.execDetached(["sh", "-c", "osprey-get install cast && exec gnome-network-displays"]) }
        }
    }

    // ---------------------------------------------------------------- Night Shift
    Header { text: I18n.tr("Night Light") }
    Group {
        SRow {
            label: I18n.tr("Night Light")
            detail: I18n.tr("Warmer colours in the evening, easier on the eyes.")
            Toggle { checked: Theme.prefs.nightShift?.enabled ?? false; onToggled: on => Theme.setIn("nightShift", "enabled", on) }
        }
        SRow {
            label: I18n.tr("Schedule")
            Segmented {
                options: [["schedule", "Custom"], ["always", "Always on"]]
                value: Theme.prefs.nightShift?.mode ?? "schedule"
                onPicked: v => Theme.setIn("nightShift", "mode", v)
            }
        }
        SRow {
            visible: (Theme.prefs.nightShift?.mode ?? "schedule") === "schedule"
            label: I18n.tr("From")
            Field { implicitWidth: 70; text: Theme.prefs.nightShift?.from ?? "21:00"; onAccepted: t => /^\d{1,2}:\d{2}$/.test(t) && Theme.setIn("nightShift", "from", t) }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "to"; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(12) } }
            Field { implicitWidth: 70; text: Theme.prefs.nightShift?.to ?? "07:00"; onAccepted: t => /^\d{1,2}:\d{2}$/.test(t) && Theme.setIn("nightShift", "to", t) }
        }
        SRow {
            label: I18n.tr("Colour temperature")
            Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Warmer"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
            SliderControl { from: 2500; to: 6000; stepSize: 100; value: Theme.prefs.nightShift?.temp ?? 4000; onReleased: v => Theme.setIn("nightShift", "temp", Math.round(v)) }
            Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Cooler"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
        }
    }
    Caption { text: I18n.tr("Type a time and press Return. Night Light also has a switch in Quick Settings.") }
}
