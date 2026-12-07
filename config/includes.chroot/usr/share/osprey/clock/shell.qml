//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark
//@ pragma AppId osprey-clock
// Clock: world clock, alarms, stopwatch and timers. Alarms and timers are systemd user timers set up by
// osprey-clock, so they ring with this window closed. One window; quits when it closes.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import "ui"

ShellRoot {
    id: root

    property string tab: ["alarms", "stopwatch", "timers"].includes(Quickshell.env("OSPREY_CLOCK_TAB")) ? Quickshell.env("OSPREY_CLOCK_TAB") : "world"
    property real now: Date.now()
    readonly property var dayNames: [I18n.tr("Mon"), I18n.tr("Tue"), I18n.tr("Wed"), I18n.tr("Thu"), I18n.tr("Fri"), I18n.tr("Sat"), I18n.tr("Sun")]

    // ---- world clock: ~/.config/osprey/clock.json {"cities": [time zones]}
    property var zones: []                 // every time zone, for adding a city
    property var cityTimes: ({})           // zone -> [HH:MM, YYYY-MM-DD, +HHMM]
    property var here: ["", "", "+0000"]
    function cityName(z) { return z.split("/").pop().replace(/_/g, " ") }
    function minutes(off) { const s = off[0] === "-" ? -1 : 1; return s * (parseInt(off.slice(1, 3)) * 60 + parseInt(off.slice(3, 5))) }
    function relative(t) {
        if (!t) return ""
        const diff = (minutes(t[2]) - minutes(root.here[2])) / 60
        const day = t[1] === root.here[1] ? I18n.tr("Today") : t[1] > root.here[1] ? I18n.tr("Tomorrow") : I18n.tr("Yesterday")
        return diff === 0 ? day : day + ", " + (diff > 0 ? "+" : "") + diff + I18n.tr("h")
    }
    function addCity(z) {
        if (!clock.cities.includes(z)) { clock.cities = clock.cities.concat([z]); clockFile.writeAdapter() }
        cityField.text = ""
    }
    function removeCity(z) { clock.cities = clock.cities.filter(c => c !== z); clockFile.writeAdapter() }

    FileView {
        id: clockFile
        path: Quickshell.env("HOME") + "/.config/osprey/clock.json"
        printErrors: false
        onAdapterUpdated: times.running = true
        JsonAdapter {
            id: clock
            property var cities: ["America/New_York", "Europe/London", "Asia/Tokyo"]
        }
    }
    Process {
        id: times
        // the local time first, then each city's
        command: ["sh", "-c", "date '+%H:%M %F %z'; for z in \"$@\"; do TZ=\"$z\" date \"+$z %H:%M %F %z\"; done", "sh"].concat(clock.cities)
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n"), t = {}
                root.here = lines[0].split(" ")
                for (const l of lines.slice(1)) { const p = l.split(" "); t[p[0]] = p.slice(1) }
                root.cityTimes = t
            }
        }
    }
    Process {
        running: true
        command: ["sh", "-c", "timedatectl list-timezones 2>/dev/null || (cd /usr/share/zoneinfo && find [A-Z]* -type f | grep / | sort)"]
        stdout: StdioCollector { onStreamFinished: root.zones = text.trim().split("\n") }
    }

    // ---- alarms and timers (osprey-clock keeps them)
    property var alarms: []
    property var timers: []
    property var newDays: []
    function refresh() { alarmsProc.running = true; timersProc.running = true }
    function run(args) { const p = runner.createObject(root, { command: ["osprey-clock"].concat(args) }); p.running = true }
    function setAlarm(a) { run(["alarm-set", JSON.stringify(a)]); alarms = alarms.filter(x => x.id !== a.id).concat([a]).sort((x, y) => x.time < y.time ? -1 : 1) }
    function daysText(days) {
        if (!days.length) return I18n.tr("Once")
        if (days.length === 7) return I18n.tr("Every day")
        if (days.join() === "1,2,3,4,5") return I18n.tr("Weekdays")
        if (days.join() === "6,7") return I18n.tr("Weekends")
        return days.map(d => root.dayNames[d - 1]).join(" ")
    }
    function hms(ms, tenths) {
        const s = Math.max(0, ms) / 1000, h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, sec = Math.floor(s) % 60
        const two = n => (n < 10 ? "0" : "") + n
        return (h ? h + ":" + two(m) : two(m)) + ":" + two(sec) + (tenths ? "." + Math.floor((s * 10) % 10) : "")
    }
    Component { id: runner; Process { onExited: { root.refresh(); destroy() } } }
    Process { id: alarmsProc; command: ["osprey-clock", "alarms"]; stdout: StdioCollector { onStreamFinished: root.alarms = JSON.parse(text || "[]") } }
    Process { id: timersProc; command: ["osprey-clock", "timers"]; stdout: StdioCollector { onStreamFinished: root.timers = JSON.parse(text || "[]") } }

    // ---- stopwatch
    property bool swRunning: false
    property real swStart: 0
    property real swBefore: 0             // time from earlier runs (after Stop)
    property var laps: []
    readonly property real swTime: swBefore + (swRunning ? now - swStart : 0)

    Timer { interval: 100; running: true; repeat: true; onTriggered: root.now = Date.now() }
    Timer { interval: 20000; running: true; repeat: true; triggeredOnStart: true; onTriggered: { times.running = true; root.refresh() } }

    IpcHandler {
        target: "clock"
        function open(tab: string): void { if (["world", "alarms", "stopwatch", "timers"].includes(tab)) root.tab = tab }
    }

    FloatingWindow {
        id: win
        visible: true
        title: I18n.tr("Clock")
        implicitWidth: 560
        implicitHeight: 540
        minimumSize: Qt.size(460, 420)
        color: Theme.window
        onVisibleChanged: if (!visible) Qt.quit()

        TitleDrag {}
        WindowDots { window: win; x: 16; y: 18 }
        // ⌘1…⌘4 pick a tab (Cmd arrives as Ctrl)
        Shortcut { sequence: "Ctrl+1"; onActivated: root.tab = "world" }
        Shortcut { sequence: "Ctrl+2"; onActivated: root.tab = "alarms" }
        Shortcut { sequence: "Ctrl+3"; onActivated: root.tab = "stopwatch" }
        Shortcut { sequence: "Ctrl+4"; onActivated: root.tab = "timers" }
        Segmented {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 12 }
            options: [["world", I18n.tr("World Clock")], ["alarms", I18n.tr("Alarms")], ["stopwatch", I18n.tr("Stopwatch")], ["timers", I18n.tr("Timers")]]
            value: root.tab
            onPicked: v => root.tab = v
        }

        StackLayout {
            anchors { fill: parent; topMargin: 52 }
            currentIndex: ["world", "alarms", "stopwatch", "timers"].indexOf(root.tab)

            // ---------------- World Clock
            ColumnLayout {
                spacing: 0
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 10
                    text: root.here[0]
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.t(56); weight: Font.Light }
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatDate(new Date(root.now), "dddd d MMMM")
                    color: Theme.textDim
                    font { family: Theme.font; pixelSize: Theme.t(13) }
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 20
                    clip: true
                    spacing: 2
                    model: clock.cities
                    delegate: Row2 {
                        id: city
                        required property string modelData
                        width: ListView.view.width
                        name: root.cityName(modelData)
                        detail: root.relative(root.cityTimes[modelData])
                        big: (root.cityTimes[modelData] ?? [""])[0]
                        onRemove: root.removeCity(modelData)
                    }
                }
                // add a city: type, then pick one of the matching time zones
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.margins: 20
                    Layout.topMargin: 0
                    spacing: 4
                    Repeater {
                        model: cityField.text.length < 2 ? [] : root.zones.filter(z => z.toLowerCase().replace(/_/g, " ").includes(cityField.text.toLowerCase())).slice(0, 5)
                        delegate: Rectangle {
                            required property string modelData
                            Layout.fillWidth: true
                            implicitHeight: 26
                            radius: Theme.r(6)
                            color: pick.containsMouse ? Theme.hover : "transparent"
                            Text {
                                anchors { verticalCenter: parent.verticalCenter; left: parent.left; leftMargin: 9 }
                                text: root.cityName(parent.modelData) + "  ·  " + parent.modelData
                                color: Theme.text
                                font { family: Theme.font; pixelSize: Theme.t(12) }
                            }
                            MouseArea { id: pick; anchors.fill: parent; hoverEnabled: true; onClicked: root.addCity(parent.modelData) }
                        }
                    }
                    Field {
                        id: cityField
                        Layout.fillWidth: true
                        placeholder: I18n.tr("Add a city…")
                    }
                }
            }

            // ---------------- Alarms
            ColumnLayout {
                spacing: 0
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 20
                    clip: true
                    spacing: 2
                    model: root.alarms
                    delegate: Row2 {
                        required property var modelData
                        width: ListView.view.width
                        big: modelData.time
                        bigFirst: true
                        dim: !modelData.on
                        name: modelData.label || I18n.tr("Alarm")
                        detail: root.daysText(modelData.days)
                        onRemove: root.run(["alarm-rm", modelData.id])
                        Toggle {
                            anchors { right: parent.right; rightMargin: 34; verticalCenter: parent.verticalCenter }
                            checked: parent.modelData.on
                            onToggled: on => root.setAlarm(Object.assign({}, parent.modelData, { on: on }))
                        }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !root.alarms.length
                        text: I18n.tr("No alarms")
                        color: Theme.textDim
                        font { family: Theme.font; pixelSize: Theme.t(14) }
                    }
                }
                Caption {
                    Layout.leftMargin: 20
                    Layout.rightMargin: 20
                    text: I18n.tr("Alarms ring while Osprey is on, even with the Clock closed, but don't wake a sleeping computer.")
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 20
                    Layout.topMargin: 8
                    spacing: 6
                    Field { id: alarmTime; implicitWidth: 64; text: "07:00"; input.inputMask: "99:99" }
                    Repeater {
                        model: 7
                        delegate: Rectangle {
                            required property int index
                            readonly property bool on: root.newDays.includes(index + 1)
                            implicitWidth: 26; implicitHeight: 26; radius: 13
                            color: on ? Theme.selected : Theme.track
                            Text {
                                anchors.centerIn: parent
                                text: root.dayNames[parent.index].slice(0, 1)
                                color: parent.on ? Theme.selectedText : Theme.text
                                font { family: Theme.font; pixelSize: Theme.t(11); weight: Font.DemiBold }
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: root.newDays = parent.on ? root.newDays.filter(d => d !== parent.index + 1) : root.newDays.concat([parent.index + 1]).sort()
                            }
                        }
                    }
                    Field { id: alarmLabel; Layout.fillWidth: true; placeholder: I18n.tr("Label") }
                    Button {
                        text: I18n.tr("Add Alarm")
                        primary: true
                        enabled: /^([01]\d|2[0-3]):[0-5]\d$/.test(alarmTime.text)
                        onClicked: {
                            root.setAlarm({ id: "a" + Date.now(), time: alarmTime.text, days: root.newDays, label: alarmLabel.text, on: true })
                            alarmLabel.text = ""
                        }
                    }
                }
            }

            // ---------------- Stopwatch
            ColumnLayout {
                spacing: 0
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 30
                    text: root.hms(root.swTime, true)
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.t(64); weight: Font.Light; features: { "tnum": 1 } }
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 16
                    spacing: 12
                    Button {
                        text: root.swRunning ? I18n.tr("Lap") : I18n.tr("Reset")
                        enabled: root.swRunning || root.swTime > 0
                        onClicked: {
                            if (root.swRunning) root.laps = [root.swTime].concat(root.laps)
                            else { root.swBefore = 0; root.laps = [] }
                        }
                    }
                    Button {
                        text: root.swRunning ? I18n.tr("Stop") : I18n.tr("Start")
                        primary: !root.swRunning
                        destructive: root.swRunning
                        onClicked: {
                            if (root.swRunning) { root.swBefore += root.now - root.swStart; root.swRunning = false }
                            else { root.swStart = Date.now(); root.now = root.swStart; root.swRunning = true }
                        }
                    }
                }
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 20
                    clip: true
                    model: root.laps
                    delegate: Item {
                        required property real modelData
                        required property int index
                        width: ListView.view.width
                        height: 30
                        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Theme.stroke }
                        Text {
                            anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
                            text: I18n.tr("Lap") + " " + (root.laps.length - parent.index)
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.t(13) }
                        }
                        Text {   // the lap's own time
                            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            text: root.hms(parent.modelData - (root.laps[parent.index + 1] ?? 0), true)
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.t(13); features: { "tnum": 1 } }
                        }
                    }
                }
            }

            // ---------------- Timers
            ColumnLayout {
                spacing: 0
                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.margins: 20
                    clip: true
                    spacing: 2
                    model: root.timers
                    delegate: Row2 {
                        required property var modelData
                        width: ListView.view.width
                        big: root.hms(modelData.ends * 1000 - root.now, false)
                        bigFirst: true
                        name: modelData.label
                        detail: I18n.tr("Ends at") + " " + Qt.formatTime(new Date(modelData.ends * 1000), "hh:mm")
                        onRemove: root.run(["timer-stop", modelData.unit])
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !root.timers.length
                        text: I18n.tr("No timers running")
                        color: Theme.textDim
                        font { family: Theme.font; pixelSize: Theme.t(14) }
                    }
                }
                Flow {
                    Layout.fillWidth: true
                    Layout.leftMargin: 20
                    Layout.rightMargin: 20
                    spacing: 6
                    Repeater {
                        model: [1, 3, 5, 10, 15, 30, 60]
                        delegate: Button {
                            required property int modelData
                            text: modelData < 60 ? modelData + " " + I18n.tr("min") : "1 " + I18n.tr("hour")
                            onClicked: root.run(["timer", String(modelData * 60), timerLabel.text || modelData + " " + I18n.tr("min")])
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 20
                    Layout.topMargin: 8
                    spacing: 6
                    Field { id: timerMinutes; implicitWidth: 64; placeholder: I18n.tr("Minutes"); input.validator: IntValidator { bottom: 1; top: 10080 } }
                    Field { id: timerLabel; Layout.fillWidth: true; placeholder: I18n.tr("Label") }
                    Button {
                        text: I18n.tr("Start Timer")
                        primary: true
                        enabled: parseInt(timerMinutes.text) > 0
                        onClicked: { root.run(["timer", String(parseInt(timerMinutes.text) * 60), timerLabel.text]); timerLabel.text = "" }
                    }
                }
            }
        }
    }

    // A list row: name and detail, a big time, and × to remove (on hover).
    component Row2: Rectangle {
        id: row
        property string name
        property string detail
        property string big
        property bool bigFirst: false       // alarms and timers: the time on the left
        property bool dim: false
        signal remove()
        implicitHeight: 62
        radius: Theme.r(10)
        color: hover.hovered ? Theme.hover : "transparent"
        opacity: dim ? 0.5 : 1
        HoverHandler { id: hover }
        Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 8; rightMargin: 8 } height: 1; color: Theme.stroke }
        Text {
            id: bigText
            anchors { verticalCenter: parent.verticalCenter; left: row.bigFirst ? parent.left : undefined; right: row.bigFirst ? undefined : parent.right
                      leftMargin: 10; rightMargin: 40 }
            text: row.big
            color: Theme.text
            font { family: Theme.font; pixelSize: Theme.t(32); weight: Font.Light; features: { "tnum": 1 } }
        }
        Column {
            anchors { verticalCenter: parent.verticalCenter; left: row.bigFirst ? bigText.right : parent.left; leftMargin: row.bigFirst ? 16 : 10 }
            Text { text: row.name; color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(14); weight: Font.DemiBold } }
            Text { text: row.detail; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(12) } }
        }
        Text {
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            visible: hover.hovered
            text: "×"
            color: Theme.textDim
            font { family: Theme.font; pixelSize: Theme.t(18) }
            MouseArea { anchors { fill: parent; margins: -6 } onClicked: row.remove() }
        }
    }
}
