pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "logic.js" as Logic

// What the desktop widgets (Widgets.qml) show, fetched once for every screen and only while a widget that
// needs it is on. Also the Edit Widgets mode (drag to arrange), shared by all screens.
// settings.json "widgets": { <id>: bool (clock and calendar default on, the rest off), size: { <id>: "s" | "m" },
// pos: { <id>: [x, y] } (unset: stacked top right), place ("Berlin"; empty = where wttr.in thinks you are),
// units ("c" | "f"), cities: [time zone…] (World Clock) }.
Singleton {
    id: wd

    // In the order they're stacked when they have no saved position.
    readonly property var all: ["clock", "calendar", "upnext", "weather", "worldclock", "timers", "nowplaying",
                                "battery", "monitor", "notes", "status", "ask"]
    readonly property var cfg: Theme.widgets
    function on(id) { return id === "clock" || id === "calendar" ? cfg[id] !== false : cfg[id] === true }
    function medium(id) { return (cfg.size ?? {})[id] === "m" }

    property bool editing: false
    IpcHandler {
        target: "widgets"
        function edit(): void { wd.editing = true }
        function done(): void { wd.editing = false }
    }

    SystemClock { id: clock; precision: SystemClock.Seconds }
    readonly property date now: clock.date

    // Formatting shared by the widgets.
    function hm(d) { return Qt.formatTime(d, Theme.clock24 ? "HH:mm" : "h:mm AP") }
    function dayLabel(d) {
        const day = x => new Date(x.getFullYear(), x.getMonth(), x.getDate())
        const diff = Math.round((day(d) - day(now)) / 86400000)
        return diff === 0 ? I18n.tr("Today") : diff === 1 ? I18n.tr("Tomorrow") : diff === -1 ? I18n.tr("Yesterday") : Qt.formatDate(d, "dddd")
    }
    function eventWhen(e) {
        const s = new Date(e.start * 1000)
        return dayLabel(s) + (e.allDay ? " · " + I18n.tr("All day") : " · " + hm(s) + " – " + hm(new Date(e.end * 1000)))
    }
    function rate(b) { return b >= 1e6 ? (b / 1e6).toFixed(1) + " MB/s" : Math.round(b / 1e3) + " KB/s" }
    function run(cmd) { Quickshell.execDetached(cmd) }
    function ipc(target, fn, arg) { Quickshell.execDetached(["qs", "ipc", "-p", "/usr/share/osprey/shell", "call", target, fn].concat(arg === undefined ? [] : [arg])) }

    // Runs `proc` every `ms` while `when` holds, and right away when it starts holding.
    component Poll: Timer {
        property Process proc
        property bool when
        running: when
        repeat: true
        triggeredOnStart: true
        onTriggered: proc.running = true
    }

    // ------------------------------------------------------------ Weather (wttr.in, the only network use here)
    property var weather: null     // { c, f, desc, place, days: [{ date, hi, lo, hiF, loF, desc }] }
    Process {
        id: weatherProc
        command: ["curl", "-sf", "--max-time", "15", "https://wttr.in/" + encodeURIComponent(wd.cfg.place ?? "") + "?format=j1"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text)
                    const c = d.current_condition[0]
                    const a = d.nearest_area?.[0]
                    wd.weather = {
                        c: c.temp_C, f: c.temp_F, desc: c.weatherDesc?.[0]?.value ?? "",
                        place: wd.cfg.place || a?.areaName?.[0]?.value || "",
                        days: (d.weather ?? []).slice(0, 3).map(w => ({
                            date: w.date, hi: w.maxtempC, lo: w.mintempC, hiF: w.maxtempF, loF: w.mintempF,
                            desc: w.hourly?.[4]?.weatherDesc?.[0]?.value ?? ""     // midday
                        }))
                    }
                } catch (e) {}
            }
        }
    }
    Poll { interval: 1800000; proc: weatherProc; when: wd.on("weather") }
    onCfgChanged: if (on("weather")) weatherProc.running = true      // place or units changed

    // ------------------------------------------------------------ Up Next / Calendar (medium): today and tomorrow
    property var events: []        // osprey-events: [{ title, start, end, allDay, calendar, color }]
    Process {
        id: eventsProc
        command: ["osprey-events", "2"]
        stdout: StdioCollector { onStreamFinished: { try { wd.events = JSON.parse(text) } catch (e) { wd.events = [] } } }
    }
    Poll { interval: 300000; proc: eventsProc; when: wd.on("upnext") || (wd.on("calendar") && wd.medium("calendar")) }

    // ------------------------------------------------------------ Alarms & Timers
    property var alarms: []
    property var timers: []        // [{ unit, label, ends }] (Unix seconds)
    readonly property var nextAlarm: Logic.nextAlarm(alarms, now)
    function startTimer(sec) { run(["osprey-clock", "timer", String(sec)]); refreshSoon.restart() }
    function stopTimer(unit) { run(["osprey-clock", "timer-stop", unit]); refreshSoon.restart() }
    Timer { id: refreshSoon; interval: 800; onTriggered: clockProc.running = true }
    Process {
        id: clockProc
        command: ["sh", "-c", "osprey-clock alarms; osprey-clock timers"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n")
                try { wd.alarms = JSON.parse(l[0]) } catch (e) { wd.alarms = [] }
                try { wd.timers = JSON.parse(l[1]) } catch (e) { wd.timers = [] }
            }
        }
    }
    Poll { interval: 20000; proc: clockProc; when: wd.on("timers") }

    // ------------------------------------------------------------ World Clock: each city's UTC offset (DST-aware)
    readonly property var cities: (cfg.cities ?? []).filter(Boolean)
    property var offsets: ({})     // { "Europe/Berlin": 60 } minutes east of UTC
    Process {
        id: zoneProc
        command: ["sh", "-c", 'for z in "$@"; do printf "%s %s\\n" "$z" "$(TZ="$z" date +%z)"; done', "sh"].concat(wd.cities)
        stdout: StdioCollector {
            onStreamFinished: {
                const o = {}
                for (const l of text.trim().split("\n")) { const f = l.split(" "); if (f.length === 2) o[f[0]] = Logic.parseOffset(f[1]) }
                wd.offsets = o
            }
        }
    }
    Poll { interval: 900000; proc: zoneProc; when: wd.on("worldclock") && wd.cities.length > 0 }
    onCitiesChanged: if (on("worldclock")) zoneProc.running = true
    // The time in a city now (a Date whose local fields read as that city's wall clock).
    function cityTime(tz) { return new Date(now.getTime() + ((offsets[tz] ?? 0) + now.getTimezoneOffset()) * 60000) }

    // ------------------------------------------------------------ System monitor, every 2 s
    property var stats: ({ cpu: 0, mem: 0, disk: 0, down: 0, up: 0 })    // fractions; bytes per second
    property var lastSample: null
    Process {
        id: statsProc
        command: ["sh", "-c", "head -1 /proc/stat; grep -E '^Mem(Total|Available):' /proc/meminfo; " +
                  "awk -F'[: ]+' 'NR>2 && $2!=\"lo\" {print \"net\", $3, $11}' /proc/net/dev; " +
                  "df -Pk / | awk 'NR==2 {print \"disk\", $2, $3}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = Logic.parseStats(text), p = wd.lastSample, t = Date.now()
                const dt = p ? (t - p.t) / 1000 : 0
                wd.stats = {
                    cpu: p && s.cpu[0] > p.cpu[0] ? 1 - (s.cpu[1] - p.cpu[1]) / (s.cpu[0] - p.cpu[0]) : 0,
                    mem: s.mem[0] ? 1 - s.mem[1] / s.mem[0] : 0,
                    disk: s.disk[1] ? s.disk[0] / s.disk[1] : 0,
                    down: dt > 0 ? Math.max(0, (s.net[0] - p.net[0]) / dt) : 0,
                    up: dt > 0 ? Math.max(0, (s.net[1] - p.net[1]) / dt) : 0
                }
                s.t = t
                wd.lastSample = s
            }
        }
    }
    Poll { interval: 2000; proc: statsProc; when: wd.on("monitor") || Theme.hud }     // HUD: the menu bar's readouts

    // ------------------------------------------------------------ Notes: the three latest in ~/Notes
    property var notes: []         // [{ file, text }]
    Process {
        id: notesProc
        command: ["sh", "-c", 'cd "$HOME/Notes" 2>/dev/null || exit 0; ls -t -- *.md 2>/dev/null | head -3 | ' +
                  'while IFS= read -r f; do printf "\\036%s\\n" "$f"; head -c 600 -- "$f"; done']
        stdout: StdioCollector {
            onStreamFinished: wd.notes = text.split("\x1e").filter(Boolean).map(r => {
                const i = r.indexOf("\n")
                return { file: r.slice(0, i), text: r.slice(i + 1) }
            })
        }
    }
    Poll { interval: 60000; proc: notesProc; when: wd.on("notes") }

    // ------------------------------------------------------------ Updates & Backups
    property var backup: null      // osprey-backup status --json: { configured, present, last, error, running, auto }
    Process {
        id: backupProc
        command: ["osprey-backup", "status", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { wd.backup = JSON.parse(text) } catch (e) { wd.backup = null } } }
    }
    Poll { interval: 600000; proc: backupProc; when: wd.on("status") }
}
