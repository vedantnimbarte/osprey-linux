//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark
//@ pragma AppId osprey-monitor
// Osprey Activity Monitor: every process (CPU, memory, energy, disk) and the machine's load, like macOS.
// The numbers come from /usr/lib/osprey/monitor-sample (one JSON line every 2 s, while the window is open).
// Started by `osprey-monitor [TAB]` (one window; a second call brings it forward); quits when it closes.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "ui"

ShellRoot {
    id: root

    readonly property var allTabs: [["cpu", "CPU"], ["memory", "Memory"], ["energy", "Energy"], ["disk", "Disk"], ["network", "Network"]]
    readonly property var tabs: allTabs.filter(t => t[0] !== "energy" || root.s?.battery)
    property string tab: allTabs.some(t => t[0] === Quickshell.env("OSPREY_MONITOR_TAB")) ? Quickshell.env("OSPREY_MONITOR_TAB") : "cpu"

    // Table columns per tab: [role, title, width]. The name column comes first and takes the rest.
    readonly property var columns: ({
        cpu: [["cpu", "% CPU", 70], ["time", "CPU Time", 84], ["threads", "Threads", 64], ["pid", "PID", 64], ["user", "User", 96]],
        memory: [["mem", "Memory", 96], ["threads", "Threads", 64], ["pid", "PID", 64], ["user", "User", 96]],
        energy: [["cpu", "Energy Impact", 104], ["time", "CPU Time", 84], ["pid", "PID", 64], ["user", "User", 96]],
        disk: [["wr", "Bytes Written/s", 116], ["rd", "Bytes Read/s", 116], ["pid", "PID", 64], ["user", "User", 96]],
        network: [["cpu", "% CPU", 70], ["mem", "Memory", 96], ["pid", "PID", 64], ["user", "User", 96]],
    })
    readonly property var cols: columns[tab] ?? columns.cpu

    property var s: null                 // latest sample
    property var hist: ({ user: [], sys: [], mem: [], rd: [], wr: [], rx: [], tx: [] })
    property var rows: []                // processes as shown (filtered, sorted)
    property string sortKey: cols[0][0]
    property bool sortDesc: true
    property string search: ""
    property int selPid: 0
    readonly property var selected: rows.find(r => r.pid === selPid) ?? null
    property var confirm: null           // process to quit, while asking

    function setTab(t) {
        tab = t
        if (sortKey !== "name" && !cols.some(c => c[0] === sortKey)) { sortKey = cols[0][0]; sortDesc = true }
        rebuild()
    }
    function sortBy(k) {
        if (sortKey === k) sortDesc = !sortDesc
        else { sortKey = k; sortDesc = k !== "name" && k !== "user" }
        rebuild()
    }

    Process {
        running: true
        command: ["/usr/lib/osprey/monitor-sample", "2"]
        stdout: SplitParser {
            onRead: line => {
                let d
                try { d = JSON.parse(line) } catch (e) { return }
                root.take(d)
            }
        }
    }
    function push(a, v) { const b = a.concat([v]); return b.length > 60 ? b.slice(b.length - 60) : b }
    function take(d) {
        s = d
        const h = hist
        hist = {
            user: push(h.user, d.cpu.user + d.cpu.system), sys: push(h.sys, d.cpu.system),
            mem: push(h.mem, d.mem.total ? 100 * d.mem.used / d.mem.total : 0),
            rd: push(h.rd, d.disk.read), wr: push(h.wr, d.disk.write), rx: push(h.rx, d.net.in), tx: push(h.tx, d.net.out),
        }
        Hyprland.refreshToplevels()      // window pids, for app names and icons next time
        rebuild()
    }

    // Processes that own a window show the app's name and icon.
    function rebuild() {
        if (!s) return
        const wins = {}
        for (const t of Hyprland.toplevels.values) {
            const pid = t.lastIpcObject?.pid
            if (pid) wins[pid] = t.wayland?.appId || t.lastIpcObject?.class || ""
        }
        let r = s.procs.map(p => {
            const e = wins[p.pid] ? DesktopEntries.heuristicLookup(wins[p.pid]) : null
            return Object.assign({}, p, { name: e?.name || p.name, icon: e?.icon || "" })
        })
        const q = search
        if (q) r = r.filter(p => p.name.toLowerCase().includes(q) || p.user.toLowerCase().includes(q) || String(p.pid).startsWith(q) || p.agent.includes(q))
        const k = sortKey, dir = sortDesc ? -1 : 1
        r.sort((a, b) => (typeof a[k] === "string" ? a[k].localeCompare(b[k]) : a[k] - b[k]) * dir || a.pid - b.pid)
        rows = r
        // Update the list in place, so it keeps its scroll position.
        for (let i = 0; i < r.length; i++) {
            if (i < procModel.count) procModel.set(i, r[i])
            else procModel.append(r[i])
        }
        if (procModel.count > r.length) procModel.remove(r.length, procModel.count - r.length)
    }
    ListModel { id: procModel }

    function stop(p, force) {
        const sig = force ? "-KILL" : "-TERM"
        Quickshell.execDetached(p.own ? ["kill", sig, String(p.pid)] : ["pkexec", "/usr/bin/kill", sig, String(p.pid)])
        confirm = null
    }

    function bytes(b) {
        const u = ["bytes", "KB", "MB", "GB", "TB"]
        let i = 0
        while (b >= 1024 && i < 4) { b /= 1024; i++ }
        return (i ? b.toFixed(b < 10 ? 1 : 0) : Math.round(b)) + " " + u[i]
    }
    function dur(t) {            // CPU time: m:ss.s, or h:mm:ss
        const h = Math.floor(t / 3600), m = Math.floor(t / 60) % 60, sec = t % 60
        return h ? h + ":" + String(m).padStart(2, "0") + ":" + String(Math.floor(sec)).padStart(2, "0")
                 : m + ":" + sec.toFixed(1).padStart(4, "0")
    }
    function cell(k, v) {
        if (k === "cpu") return v.toFixed(1)
        if (k === "time") return dur(v)
        if (k === "mem") return bytes(v)
        if (k === "rd" || k === "wr") return bytes(v)
        return String(v)
    }
    function hours(h) { return h === null || h === undefined ? "—" : Math.floor(h) + ":" + String(Math.round(h % 1 * 60)).padStart(2, "0") }

    IpcHandler {
        target: "monitor"
        function open(tab: string): void { if (root.allTabs.some(t => t[0] === tab)) root.setTab(tab) }
    }

    FloatingWindow {
        id: win
        visible: true
        title: I18n.tr("Activity Monitor")
        implicitWidth: 980
        implicitHeight: 680
        minimumSize: Qt.size(760, 480)
        color: Theme.window
        onVisibleChanged: if (!visible) Qt.quit()

        TitleDrag {}                       // toolbar: under the window buttons, tabs and search

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ------------------------------------------------------------ toolbar
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                spacing: 12
                WindowDots { window: win }
                ColumnLayout {
                    Layout.leftMargin: 6
                    spacing: 0
                    Text { text: I18n.tr("Activity Monitor"); color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.Bold } }
                    Text { text: root.rows.length + " processes"; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
                }
                Button { text: I18n.tr("Quit Process…"); enabled: root.selected !== null; onClicked: root.confirm = root.selected }
                Item { Layout.fillWidth: true }
                Segmented { options: root.tabs; value: root.tab; onPicked: v => root.setTab(v) }
                Item { Layout.fillWidth: true }
                Field {
                    implicitWidth: 180
                    placeholder: I18n.tr("Search")
                    onTextChanged: { root.search = text.trim().toLowerCase(); root.rebuild() }
                }
            }

            // ------------------------------------------------------------ quit confirmation
            Rectangle {
                visible: root.confirm !== null
                Layout.fillWidth: true
                Layout.margins: 10
                Layout.topMargin: 0
                implicitHeight: quitCol.implicitHeight + 24
                radius: Theme.r(10)
                color: Qt.rgba(1, 0.27, 0.23, 0.12)
                border.color: Theme.red
                RowLayout {
                    id: quitCol
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 14 }
                    spacing: 8
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: I18n.tr("Quit “%1” (PID %2)?", root.confirm?.name ?? "", root.confirm?.pid ?? "")
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
                        }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: (root.confirm && !root.confirm.own ? "It runs as " + root.confirm.user + ", so Osprey will ask for your password. " : "")
                                + "Force Quit ends it at once: unsaved work is lost."
                            color: Theme.textDim
                            font { family: Theme.font; pixelSize: Theme.t(12) }
                        }
                    }
                    Button { text: I18n.tr("Cancel"); onClicked: root.confirm = null }
                    Button { text: I18n.tr("Force Quit"); destructive: true; onClicked: root.stop(root.confirm, true) }
                    Button { text: I18n.tr("Quit"); primary: true; onClicked: root.stop(root.confirm, false) }
                }
            }

            // ------------------------------------------------------------ table header
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 26
                color: Theme.sidebar
                Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Theme.stroke }
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Theme.stroke }
                RowLayout {
                    anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                    spacing: 8
                    Repeater {
                        model: [["name", "Process Name", 0]].concat(root.cols)
                        delegate: Item {
                            id: head
                            required property var modelData
                            readonly property bool num: !["name", "user"].includes(modelData[0])
                            Layout.fillWidth: modelData[2] === 0
                            Layout.preferredWidth: modelData[2] || 100
                            Layout.fillHeight: true
                            Text {
                                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                                horizontalAlignment: head.num ? Text.AlignRight : Text.AlignLeft
                                text: head.modelData[1] + (root.sortKey === head.modelData[0] ? (root.sortDesc ? "  ⌄" : "  ⌃") : "")
                                color: root.sortKey === head.modelData[0] ? Theme.text : Theme.textDim
                                elide: Text.ElideRight
                                font { family: Theme.font; pixelSize: Theme.t(11); weight: Font.DemiBold }
                            }
                            MouseArea { anchors.fill: parent; onClicked: root.sortBy(head.modelData[0]) }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ processes
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: procModel
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    id: row
                    required property var model
                    required property int index
                    readonly property bool sel: model.pid === root.selPid
                    width: ListView.view.width
                    height: 24
                    color: sel ? Theme.selected : index % 2 ? Theme.a(Theme.text, 0.035) : "transparent"
                    border.color: sel ? Theme.selectedEdge : "transparent"
                    RowLayout {
                        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                        spacing: 8
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredWidth: 100
                            spacing: 6
                            Icon {
                                implicitSize: 16
                                name: row.model.icon || "application-x-executable"
                                opacity: row.model.icon ? 1 : 0.5
                            }
                            Text {
                                Layout.fillWidth: true
                                text: row.model.name
                                color: row.sel ? Theme.selectedText : Theme.text
                                elide: Text.ElideRight
                                font { family: Theme.font; pixelSize: Theme.t(12) }
                            }
                            Rectangle {     // processes of an osprey-agent session (its systemd scope)
                                visible: row.model.agent !== ""
                                implicitWidth: agentText.implicitWidth + 12
                                implicitHeight: 16
                                radius: 8
                                color: row.sel ? Theme.a(Theme.selectedText, 0.25) : Theme.a(Theme.accent, 0.22)
                                Text {
                                    id: agentText
                                    anchors.centerIn: parent
                                    text: I18n.tr("Agent · ") + row.model.agent
                                    color: row.sel ? Theme.selectedText : Theme.text
                                    font { family: Theme.font; pixelSize: Theme.t(10) }
                                }
                            }
                        }
                        Repeater {
                            model: root.cols
                            delegate: Text {
                                required property var modelData
                                Layout.preferredWidth: modelData[2]
                                horizontalAlignment: modelData[0] === "user" ? Text.AlignLeft : Text.AlignRight
                                text: root.cell(modelData[0], row.model[modelData[0]])
                                color: row.sel ? Theme.selectedText : modelData[0] === "user" ? Theme.textDim : Theme.text
                                elide: Text.ElideRight
                                font { family: Theme.font; pixelSize: Theme.t(12) }
                            }
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.selPid = row.model.pid
                        onDoubleClicked: { root.selPid = row.model.pid; root.confirm = root.selected }
                    }
                }
            }

            // ------------------------------------------------------------ summary
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 150
                color: Theme.sidebar
                Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Theme.stroke }

                RowLayout {
                    anchors { fill: parent; margins: 16 }
                    spacing: 24
                    visible: root.tab === "cpu" || root.tab === "energy"
                    Stats {
                        Layout.preferredWidth: 220
                        items: root.tab === "cpu"
                            ? [["System:", (root.s?.cpu.system ?? 0).toFixed(1) + " %", Theme.red],
                               ["User:", (root.s?.cpu.user ?? 0).toFixed(1) + " %", Theme.accent],
                               ["Idle:", (root.s?.cpu.idle ?? 100).toFixed(1) + " %", ""]]
                            : [["Remaining charge:", (root.s?.battery?.level ?? 0) + " %", ""],
                               ["Status:", root.s?.battery?.status ?? "", ""],
                               [root.s?.battery?.status === "Charging" ? "Time until full:" : "Time remaining:", root.hours(root.s?.battery?.hours), ""]]
                    }
                    Graph {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        title: root.tab === "cpu" ? "CPU LOAD" : "ENERGY IMPACT"
                        max: 100
                        series: [{ values: root.hist.user, color: Theme.accent }, { values: root.hist.sys, color: Theme.red }]
                    }
                    Stats {
                        Layout.preferredWidth: 200
                        items: [["Threads:", String(root.s?.threads ?? 0), ""], ["Processes:", String(root.s?.procs.length ?? 0), ""],
                                ["Cores:", String(root.s?.cores ?? 0), ""]]
                    }
                }

                RowLayout {
                    anchors { fill: parent; margins: 16 }
                    spacing: 24
                    visible: root.tab === "memory"
                    readonly property real pressure: root.s?.mem.pressure ?? 0
                    Graph {
                        Layout.preferredWidth: 220
                        Layout.fillHeight: true
                        title: I18n.tr("MEMORY PRESSURE")
                        max: 100
                        // Green while nothing waits for memory, yellow, then red as programs stall on it (PSI).
                        series: [{ values: root.hist.mem, color: parent.pressure < 5 ? Theme.green : parent.pressure < 25 ? (Theme.c.yellow ?? "#ffd60a") : Theme.red }]
                    }
                    Stats {
                        Layout.fillWidth: true
                        items: [["Physical Memory:", root.bytes(root.s?.mem.total ?? 0), ""],
                                ["Memory Used:", root.bytes(root.s?.mem.used ?? 0), ""],
                                ["Cached Files:", root.bytes(root.s?.mem.cached ?? 0), ""],
                                ["Swap Used (zram):", root.bytes(root.s?.mem.swapUsed ?? 0) + " of " + root.bytes(root.s?.mem.swapTotal ?? 0), ""]]
                    }
                    Stats {
                        Layout.preferredWidth: 220
                        items: [["Available:", root.bytes(root.s?.mem.available ?? 0), ""],
                                ["Stalled on memory:", (root.s?.mem.pressure ?? 0).toFixed(1) + " %", ""]]
                    }
                }

                RowLayout {
                    anchors { fill: parent; margins: 16 }
                    spacing: 24
                    visible: root.tab === "disk" || root.tab === "network"
                    readonly property bool disk: root.tab === "disk"
                    Stats {
                        Layout.preferredWidth: 220
                        items: parent.disk
                            ? [["Read/s:", root.bytes(root.s?.disk.read ?? 0), Theme.accent], ["Written/s:", root.bytes(root.s?.disk.write ?? 0), Theme.red]]
                            : [["Received/s:", root.bytes(root.s?.net.in ?? 0), Theme.accent], ["Sent/s:", root.bytes(root.s?.net.out ?? 0), Theme.red]]
                    }
                    Graph {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        title: parent.disk ? "DATA READ / WRITTEN" : "DATA RECEIVED / SENT"
                        series: parent.disk ? [{ values: root.hist.rd, color: Theme.accent }, { values: root.hist.wr, color: Theme.red }]
                                            : [{ values: root.hist.rx, color: Theme.accent }, { values: root.hist.tx, color: Theme.red }]
                    }
                    Stats {
                        Layout.preferredWidth: 220
                        items: parent.disk
                            ? [["Data read:", root.bytes(root.s?.disk.readTotal ?? 0), ""], ["Data written:", root.bytes(root.s?.disk.writeTotal ?? 0), ""]]
                            : [["Data received:", root.bytes(root.s?.net.inTotal ?? 0), ""], ["Data sent:", root.bytes(root.s?.net.outTotal ?? 0), ""],
                               ["Per app:", "not measured", ""]]
                    }
                }
            }
        }
    }
}
