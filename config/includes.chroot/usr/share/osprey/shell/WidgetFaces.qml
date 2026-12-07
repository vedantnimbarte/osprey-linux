import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import "logic.js" as Logic

// What each desktop widget shows (Widgets.qml draws the card around it). Every face has `medium` (the wide
// size) and may set `action`, run when the card is clicked. Data comes from WidgetData.
Item {
    // ------------------------------------------------------------------------------------------ building blocks
    component Face: Item {
        property bool medium: false
        property var action: null
    }
    component Label: Text {
        color: Theme.text
        elide: Text.ElideRight
        font { family: Theme.font; pixelSize: Theme.t(13) }
    }
    component Dim: Label { color: Theme.textDim; font.pixelSize: Theme.t(12) }
    component Heading: Label { color: Theme.accent; font { pixelSize: Theme.t(11); weight: Font.Bold; capitalization: Theme.hud ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.spread } }
    component Chip: Rectangle {
        id: chip
        property string text
        signal clicked()
        implicitWidth: chipText.implicitWidth + 20
        implicitHeight: 26
        radius: 13
        color: chipMouse.pressed ? Theme.hover : Theme.tile
        Text { id: chipText; anchors.centerIn: parent; text: chip.text; color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(12) } }
        MouseArea { id: chipMouse; anchors.fill: parent; onClicked: chip.clicked() }
    }
    // A progress ring with a value in the middle.
    component Ring: Item {
        id: ring
        property real value: 0
        property color tint: Theme.accent
        property string label
        property string caption
        implicitWidth: 64
        implicitHeight: width + (caption ? 18 : 0)
        function css(c) { return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a + ")" }
        onValueChanged: cv.requestPaint()
        onTintChanged: cv.requestPaint()
        Canvas {
            id: cv
            width: ring.width; height: ring.width
            onPaint: {
                const c = getContext("2d"), r = width / 2 - 4
                c.reset()
                c.lineWidth = 6
                c.lineCap = "round"
                c.strokeStyle = ring.css(Theme.hover)
                c.beginPath(); c.arc(width / 2, height / 2, r, 0, 2 * Math.PI); c.stroke()
                c.strokeStyle = ring.css(ring.tint)
                c.beginPath(); c.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * Math.max(0.001, Math.min(1, ring.value))); c.stroke()
            }
        }
        Label { anchors.centerIn: cv; text: ring.label; font { pixelSize: Theme.t(13); weight: Font.DemiBold } }
        Dim { visible: ring.caption !== ""; anchors { horizontalCenter: cv.horizontalCenter; top: cv.bottom; topMargin: 2 } text: ring.caption; font.pixelSize: Theme.t(11) }
    }
    // Calendar events: a colour bar per calendar, title, day and time.
    component EventList: Column {
        id: evl
        property int max: 4
        readonly property var list: WidgetData.events.slice(0, max)
        spacing: 7
        Repeater {
            model: evl.list
            delegate: Row {
                required property var modelData
                width: evl.width
                spacing: 8
                Rectangle { width: 3; height: 32; radius: 1.5; color: modelData.color || Theme.accent }
                Column {
                    width: parent.width - 11
                    Label { width: parent.width; text: modelData.title; font.weight: Font.DemiBold }
                    Dim { width: parent.width; text: WidgetData.eventWhen(modelData); font.pixelSize: Theme.t(11) }
                }
            }
        }
        Dim { visible: evl.list.length === 0; width: evl.width; wrapMode: Text.WordWrap; text: I18n.tr("No events today or tomorrow.") }
    }
    // A clock face for `date`.
    component Analog: Canvas {
        id: dial
        property date date
        onDateChanged: requestPaint()
        function css(c) { return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a + ")" }
        onPaint: {
            const c = getContext("2d"), r = Math.min(width, height) / 2, cx = width / 2, cy = height / 2
            const hand = (turn, len, w, col) => {
                const a = turn * 2 * Math.PI - Math.PI / 2
                c.strokeStyle = col; c.lineWidth = w; c.lineCap = "round"
                c.beginPath(); c.moveTo(cx, cy); c.lineTo(cx + Math.cos(a) * len, cy + Math.sin(a) * len); c.stroke()
            }
            c.reset()
            c.fillStyle = css(Theme.tile)
            c.beginPath(); c.arc(cx, cy, r - 1, 0, 2 * Math.PI); c.fill()
            for (let i = 0; i < 12; i++) {
                const a = i / 12 * 2 * Math.PI
                c.strokeStyle = css(Theme.textDim); c.lineWidth = i % 3 ? 1 : 2
                c.beginPath(); c.moveTo(cx + Math.cos(a) * r * 0.82, cy + Math.sin(a) * r * 0.82)
                c.lineTo(cx + Math.cos(a) * r * 0.92, cy + Math.sin(a) * r * 0.92); c.stroke()
            }
            const d = dial.date, m = d.getMinutes() + d.getSeconds() / 60
            hand((d.getHours() % 12 + m / 60) / 12, r * 0.5, 4, css(Theme.text))
            hand(m / 60, r * 0.75, 3, css(Theme.text))
            hand(d.getSeconds() / 60, r * 0.8, 1, css(Theme.accent))
        }
    }

    // HUD themes' clock: rings turning slowly around the time, and an arc counting the seconds.
    // Reduce motion stops the rings.
    component HudDial: Item {
        id: hd
        property date date
        property bool showTime: true
        readonly property color tint: Theme.accent
        onTintChanged: { for (const c of [outer, mid, ticks, secs]) c.requestPaint() }
        onDateChanged: secs.requestPaint()
        function css(c, alpha) { return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + alpha + ")" }
        // Arc from a0 to a1 degrees, clockwise from 12 o'clock, at r (a share of the dial's radius).
        function arc(c, r, a0, a1, w, alpha) {
            const R = Math.min(c.canvas.width, c.canvas.height) / 2
            c.strokeStyle = css(hd.tint, alpha); c.lineWidth = w
            c.beginPath(); c.arc(c.canvas.width / 2, c.canvas.height / 2, R * r, (a0 - 90) * Math.PI / 180, (a1 - 90) * Math.PI / 180); c.stroke()
        }
        Canvas {
            id: outer
            anchors.fill: parent
            onPaint: { const c = getContext("2d"); c.reset(); for (let i = 0; i < 40; i++) hd.arc(c, 0.96, i * 9, i * 9 + 4, 2, 0.5) }
            NumberAnimation on rotation { from: 0; to: 360; duration: 60000; loops: Animation.Infinite; running: Theme.motion && hd.visible }
        }
        Canvas {
            id: mid
            anchors.fill: parent
            onPaint: { const c = getContext("2d"); c.reset(); for (let i = 0; i < 3; i++) hd.arc(c, 0.8, i * 120, i * 120 + 70, 4, 0.85) }
            NumberAnimation on rotation { from: 360; to: 0; duration: 24000; loops: Animation.Infinite; running: Theme.motion && hd.visible }
        }
        Canvas {
            id: ticks
            anchors.fill: parent
            onPaint: {
                const c = getContext("2d"); c.reset()
                for (let i = 0; i < 60; i++) hd.arc(c, i % 5 ? 0.7 : 0.69, i * 6 - 0.6, i * 6 + 0.6, i % 5 ? 4 : 8, i % 5 ? 0.35 : 0.7)
                hd.arc(c, 0.62, 0, 360, 1, 0.35)
            }
        }
        Canvas {
            id: secs
            anchors.fill: parent
            onPaint: { const c = getContext("2d"); c.reset(); hd.arc(c, 0.88, 0, Math.max(1, hd.date.getSeconds() * 6), 1.5, 1) }
        }
        Column {
            visible: hd.showTime
            anchors.centerIn: parent
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatTime(hd.date, Theme.clock24 ? "HH:mm" : "h:mm")
                color: Theme.accent
                font { family: Theme.display; pixelSize: Theme.t(Math.round(hd.width * 0.14)); weight: Font.DemiBold }
            }
            Dim {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Qt.formatDate(hd.date, "ddd d MMM").toUpperCase()
                font { family: Theme.display; pixelSize: Theme.t(10); letterSpacing: 1.5 }
            }
        }
    }

    // ------------------------------------------------------------------------------------------ the widgets

    component Clock: Face {
        id: f
        action: () => WidgetData.run(["osprey-clock"])
        ColumnLayout {
            visible: f.medium || !Theme.hud
            width: f.medium ? parent.width / 2 : parent.width
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Label {
                text: Qt.formatTime(WidgetData.now, Theme.clock24 ? "HH:mm" : "h:mm")
                color: Theme.hud ? Theme.accent : Theme.text
                font { family: Theme.display; pixelSize: Theme.t(Theme.hud ? 40 : 48); weight: Font.Light }
            }
            Dim { Layout.fillWidth: true; text: Qt.formatDate(WidgetData.now, "dddd"); font.pixelSize: Theme.t(14) }
            Dim { Layout.fillWidth: true; text: Qt.formatDate(WidgetData.now, "d MMMM yyyy"); font.pixelSize: Theme.t(14) }
        }
        Analog {
            visible: f.medium && !Theme.hud
            width: 160; height: 160
            anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            date: WidgetData.now
        }
        HudDial {
            visible: Theme.hud
            showTime: !f.medium
            width: f.medium ? 160 : Math.min(f.width, f.height); height: width
            x: f.medium ? f.width - width - 12 : (f.width - width) / 2
            y: (f.height - height) / 2
            date: WidgetData.now
        }
    }

    component Calendar: Face {
        id: f
        action: () => WidgetData.run(["gnome-calendar"])
        readonly property int first: Qt.locale().firstDayOfWeek % 7
        readonly property date now: WidgetData.now
        ColumnLayout {
            id: month
            width: f.medium ? 172 : parent.width
            spacing: 4
            Label { text: Qt.formatDate(f.now, "MMMM").toUpperCase(); color: Theme.red; font { pixelSize: Theme.t(11); weight: Font.Bold } }
            GridLayout {
                columns: 7
                columnSpacing: 0
                rowSpacing: 1
                Layout.fillWidth: true
                Repeater {
                    model: 7
                    Text {
                        required property int index
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: Qt.locale().dayName((index + f.first) % 7, Locale.NarrowFormat)
                        color: Theme.textDim
                        font { family: Theme.font; pixelSize: Theme.t(10); weight: Font.DemiBold }
                    }
                }
                Repeater {
                    model: Logic.monthGrid(f.now.getFullYear(), f.now.getMonth(), f.first)
                    Rectangle {
                        required property int modelData
                        readonly property bool today: modelData === f.now.getDate()
                        Layout.fillWidth: true
                        implicitHeight: 20
                        radius: 10
                        color: today ? Theme.red : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: modelData || ""
                            color: parent.today ? "white" : Theme.text
                            font { family: Theme.font; pixelSize: Theme.t(10) }
                        }
                    }
                }
            }
        }
        EventList {
            visible: f.medium
            anchors { left: month.right; leftMargin: 18; right: parent.right; top: parent.top; topMargin: 2 }
            max: 4
        }
    }

    component UpNext: Face {
        id: f
        action: () => WidgetData.run(["gnome-calendar"])
        readonly property var next: WidgetData.events[0] ?? null
        Heading { id: head; text: I18n.tr("UP NEXT") }
        // Small: the next event, large.
        Column {
            visible: !f.medium
            anchors { left: parent.left; right: parent.right; top: head.bottom; topMargin: 10 }
            spacing: 6
            Rectangle { visible: f.next !== null; width: 28; height: 4; radius: 2; color: f.next?.color || Theme.accent }
            Label {
                width: parent.width
                text: f.next?.title ?? I18n.tr("Nothing else today")
                wrapMode: Text.WordWrap
                maximumLineCount: 3
                font { pixelSize: Theme.t(18); weight: Font.DemiBold }
            }
            Dim { visible: f.next !== null; width: parent.width; text: f.next ? WidgetData.eventWhen(f.next) : ""; wrapMode: Text.WordWrap }
            Dim { visible: WidgetData.events.length > 1; text: (WidgetData.events.length - 1) + " " + I18n.tr("more") }
        }
        EventList {
            visible: f.medium
            anchors { left: parent.left; right: parent.right; top: head.bottom; topMargin: 10 }
            max: 4
        }
    }

    component Weather: Face {
        id: f
        readonly property var wx: WidgetData.weather
        readonly property bool fahr: WidgetData.cfg.units === "f"
        ColumnLayout {
            width: f.medium ? parent.width * 0.42 : parent.width
            spacing: 2
            Label { Layout.fillWidth: true; text: f.wx?.place || I18n.tr("Weather"); font.weight: Font.DemiBold }
            Label { text: f.wx ? (f.fahr ? f.wx.f : f.wx.c) + "°" : "—"; font { pixelSize: Theme.t(44); weight: Font.Light } }
            Dim { Layout.fillWidth: true; visible: f.wx !== null; text: f.wx?.desc ?? ""; wrapMode: Text.WordWrap; maximumLineCount: 2 }
            Dim {
                visible: f.wx?.days?.length > 0
                text: "H:" + (f.fahr ? f.wx?.days?.[0]?.hiF : f.wx?.days?.[0]?.hi) + "°  L:" + (f.fahr ? f.wx?.days?.[0]?.loF : f.wx?.days?.[0]?.lo) + "°"
            }
        }
        // Medium: the next three days.
        Row {
            visible: f.medium
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 6
            Repeater {
                model: f.wx?.days ?? []
                delegate: Rectangle {
                    required property var modelData
                    width: 64; height: 150; radius: Theme.r(12)
                    color: Theme.tile
                    Column {
                        anchors { fill: parent; margins: 8 }
                        spacing: 6
                        Label { text: Qt.formatDate(new Date(modelData.date + "T12:00"), "ddd"); font.weight: Font.DemiBold }
                        Label { text: (f.fahr ? modelData.hiF : modelData.hi) + "°"; font.pixelSize: Theme.t(18) }
                        Dim { text: (f.fahr ? modelData.loF : modelData.lo) + "°" }
                        Dim { width: parent.width; text: modelData.desc; wrapMode: Text.WordWrap; maximumLineCount: 3; font.pixelSize: Theme.t(10) }
                    }
                }
            }
        }
    }

    component WorldClock: Face {
        id: f
        action: () => WidgetData.run(["osprey-clock", "open", "world"])
        readonly property var cities: WidgetData.cities.slice(0, f.medium ? 4 : 2)
        Dim {
            visible: f.cities.length === 0
            anchors.centerIn: parent
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: I18n.tr("Choose cities in System Settings › Widgets.")
        }
        Grid {
            anchors.fill: parent
            columns: f.medium ? 2 : 1
            columnSpacing: 16
            rowSpacing: 10
            Repeater {
                model: f.cities
                delegate: Column {
                    required property string modelData
                    readonly property date t: WidgetData.cityTime(modelData)
                    width: f.medium ? (f.width - 16) / 2 : f.width
                    Label { width: parent.width; text: Logic.zoneName(modelData); font.weight: Font.DemiBold }
                    Dim {
                        width: parent.width
                        readonly property int diff: Math.round(((WidgetData.offsets[modelData] ?? 0) + WidgetData.now.getTimezoneOffset()) / 60)
                        text: WidgetData.dayLabel(parent.t) + ", " + (diff >= 0 ? "+" : "−") + Math.abs(diff) + " h"
                        font.pixelSize: Theme.t(11)
                    }
                    Label { text: WidgetData.hm(parent.t); font { pixelSize: Theme.t(26); weight: Font.Light } }
                }
            }
        }
    }

    component Timers: Face {
        id: f
        action: () => WidgetData.run(["osprey-clock", "open", "timers"])
        readonly property var alarm: WidgetData.nextAlarm
        readonly property var timers: WidgetData.timers
        ColumnLayout {
            anchors.fill: parent
            spacing: 6
            Heading { text: I18n.tr("ALARMS & TIMERS") }
            Dim {
                Layout.fillWidth: true
                text: f.alarm ? "⏰ " + WidgetData.hm(f.alarm.at) + " " + WidgetData.dayLabel(f.alarm.at) + (f.alarm.label ? " · " + f.alarm.label : "")
                              : I18n.tr("No alarms")
            }
            Repeater {
                model: f.timers.slice(0, f.medium ? 3 : 1)
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Label {
                        text: Logic.countdown(modelData.ends - WidgetData.now.getTime() / 1000)
                        font { pixelSize: Theme.t(f.medium ? 22 : 30); weight: Font.Light }
                    }
                    Dim { Layout.fillWidth: true; text: modelData.label }
                    Chip { visible: f.medium; text: I18n.tr("Stop"); onClicked: WidgetData.stopTimer(modelData.unit) }
                }
            }
            Dim { visible: f.timers.length === 0; text: I18n.tr("No timers running") }
            Item { Layout.fillHeight: true }
            Flow {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: f.medium ? [1, 5, 10, 25] : [5, 25]
                    delegate: Chip {
                        required property int modelData
                        text: modelData + " " + I18n.tr("min")
                        onClicked: WidgetData.startTimer(modelData * 60)
                    }
                }
            }
        }
    }

    component NowPlaying: Face {
        id: f
        readonly property var player: Mpris.players.values[0] ?? null
        action: () => { if (f.player?.canRaise) f.player.raise() }
        Timer { running: f.player?.isPlaying ?? false; interval: 1000; repeat: true; onTriggered: f.player.positionChanged() }
        Column {
            visible: f.player === null
            anchors.centerIn: parent
            spacing: 6
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: "♫"; color: Theme.textDim; font.pixelSize: Theme.t(34) }
            Dim { text: I18n.tr("Nothing playing") }
        }
        ClippingRectangle {
            id: art
            visible: f.player !== null
            width: f.medium ? 172 : 64; height: width
            anchors.verticalCenter: f.medium ? parent.verticalCenter : undefined
            radius: Theme.r(10)
            color: Theme.hover
            Image { anchors.fill: parent; source: f.player?.trackArtUrl ?? ""; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(344, 344) }
        }
        ColumnLayout {
            visible: f.player !== null
            anchors {
                left: f.medium ? art.right : parent.left; leftMargin: f.medium ? 14 : 0
                right: parent.right
                top: f.medium ? parent.top : art.bottom; topMargin: f.medium ? 8 : 10
                bottom: parent.bottom
            }
            spacing: 1
            Label { Layout.fillWidth: true; text: f.player?.trackTitle || f.player?.identity || ""; font.weight: Font.DemiBold }
            Dim { Layout.fillWidth: true; text: f.player?.trackArtist ?? "" }
            Dim { Layout.fillWidth: true; visible: f.medium; text: f.player?.trackAlbum ?? "" }
            Item { Layout.fillHeight: true }
            Rectangle {      // progress
                visible: f.medium && (f.player?.lengthSupported ?? false) && f.player.length > 0
                Layout.fillWidth: true
                implicitHeight: 4; radius: 2
                color: Theme.hover
                Rectangle { width: parent.width * Math.min(1, (f.player?.position ?? 0) / Math.max(1, f.player?.length ?? 1)); height: 4; radius: 2; color: Theme.text }
            }
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 22
                Repeater {
                    model: [["⏮", () => f.player.previous()], [f.player?.isPlaying ? "⏸" : "▶", () => f.player.togglePlaying()], ["⏭", () => f.player.next()]]
                    delegate: Text {
                        required property var modelData
                        text: modelData[0]
                        color: Theme.text
                        font.pixelSize: Theme.t(20)
                        MouseArea { anchors { fill: parent; margins: -6 } onClicked: modelData[1]() }
                    }
                }
            }
        }
    }

    component Battery: Face {
        id: f
        action: () => WidgetData.run(["osprey-settings", "battery"])
        readonly property var main: UPower.displayDevice
        readonly property bool laptop: main?.isLaptopBattery ?? false
        // Headphones, mice, keyboards… that report their charge.
        readonly property var others: (UPower.devices.values ?? []).filter(d => !d.isLaptopBattery && d.percentage > 0 && d.model)
        readonly property bool charging: main?.state === UPowerDeviceState.Charging || main?.state === UPowerDeviceState.FullyCharged
        function left(sec) { const h = Math.floor(sec / 3600), m = Math.round(sec / 60) % 60; return (h ? h + " h " : "") + m + " min" }
        Ring {
            id: ring
            visible: f.laptop
            anchors { left: f.medium ? parent.left : undefined; verticalCenter: f.medium ? parent.verticalCenter : undefined; horizontalCenter: f.medium ? undefined : parent.horizontalCenter }
            width: 96; implicitWidth: 96
            value: f.main?.percentage ?? 0
            tint: f.charging ? Theme.c.green : (value < 0.2 ? Theme.red : Theme.accent)
            label: Math.round(value * 100) + "%"
        }
        Dim {
            visible: f.laptop && !f.medium
            anchors { horizontalCenter: parent.horizontalCenter; top: ring.bottom; topMargin: 8 }
            text: f.charging ? (f.main.timeToFull > 0 ? f.left(f.main.timeToFull) + " " + I18n.tr("to full") : I18n.tr("Charging"))
                             : (f.main?.timeToEmpty > 0 ? f.left(f.main.timeToEmpty) + " " + I18n.tr("left") : I18n.tr("On battery"))
        }
        Dim { visible: !f.laptop && f.others.length === 0; anchors.centerIn: parent; text: I18n.tr("No batteries") }
        Column {
            visible: f.medium || !f.laptop
            anchors { left: f.laptop ? ring.right : parent.left; leftMargin: f.laptop ? 20 : 0; right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
            Repeater {
                model: f.others.slice(0, 4)
                delegate: Row {
                    required property var modelData
                    width: parent.width
                    Label { width: parent.width - 48; text: modelData.model }
                    Label { width: 48; horizontalAlignment: Text.AlignRight; text: Math.round(modelData.percentage * 100) + "%"; font.weight: Font.DemiBold }
                }
            }
            Dim { visible: f.medium && f.others.length === 0; text: I18n.tr("No other devices report their battery.") }
        }
    }

    component Monitor: Face {
        id: f
        action: () => WidgetData.run(["osprey-monitor"])
        readonly property var s: WidgetData.stats
        Row {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            spacing: f.medium ? 18 : 2
            Ring { value: f.s.cpu; label: Math.round(f.s.cpu * 100) + "%"; caption: "CPU"; width: 56; implicitWidth: 56 }
            Ring { value: f.s.mem; label: Math.round(f.s.mem * 100) + "%"; caption: I18n.tr("Memory"); tint: Theme.c.green; width: 56; implicitWidth: 56 }
            Ring { value: f.s.disk; label: Math.round(f.s.disk * 100) + "%"; caption: I18n.tr("Disk"); tint: Theme.c.yellow; width: 56; implicitWidth: 56 }
        }
        Column {
            visible: f.medium
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 6
            Dim { text: I18n.tr("Network") }
            Label { text: "↓ " + WidgetData.rate(f.s.down); font { pixelSize: Theme.t(16) } }
            Label { text: "↑ " + WidgetData.rate(f.s.up); font { pixelSize: Theme.t(16) } }
        }
    }

    component Notes: Face {
        id: f
        action: () => WidgetData.run(["osprey-notes"])
        function title(t) { return (t.split("\n").find(l => l.trim()) ?? "").replace(/^#+\s*/, "").trim() || I18n.tr("New Note") }
        function body(t) { const l = t.split("\n").filter(x => x.trim()); return l.slice(1).join(" ").replace(/[#*_>`]/g, "").trim() }
        RowLayout {
            id: top
            width: parent.width
            Heading { Layout.fillWidth: true; text: I18n.tr("NOTES"); color: Theme.c.yellow }
            Text {
                text: "+"
                color: Theme.text
                font { family: Theme.font; pixelSize: Theme.t(20) }
                MouseArea { anchors { fill: parent; margins: -6 } onClicked: WidgetData.run(["osprey-notes", "--new"]) }
            }
        }
        Dim { visible: WidgetData.notes.length === 0; anchors.centerIn: parent; text: I18n.tr("No notes yet") }
        Column {
            anchors { left: parent.left; right: parent.right; top: top.bottom; topMargin: 6; bottom: parent.bottom }
            spacing: 8
            clip: true
            Repeater {
                model: WidgetData.notes.slice(0, f.medium ? 3 : 1)
                delegate: Column {
                    required property var modelData
                    required property int index
                    width: parent.width
                    Label { width: parent.width; text: f.title(modelData.text); font.weight: Font.DemiBold }
                    Dim {
                        width: parent.width
                        text: f.body(modelData.text)
                        wrapMode: Text.WordWrap
                        maximumLineCount: f.medium ? 1 : 6
                    }
                }
            }
        }
    }

    component Status: Face {
        id: f
        action: () => WidgetData.run(["osprey-settings", "update"])
        readonly property var b: WidgetData.backup
        readonly property string backupText: !b || !b.configured ? I18n.tr("No backup disk")
            : b.running ? I18n.tr("Backing up…")
            : b.error ? I18n.tr("Last backup failed")
            : b.last ? I18n.tr("Backed up") + " " + Logic.ago(WidgetData.now.getTime() / 1000 - b.last)
            : I18n.tr("Not backed up yet")
        ColumnLayout {
            anchors.fill: parent
            spacing: 4
            Heading { text: I18n.tr("THIS COMPUTER") }
            Item { implicitHeight: 4 }
            Label {
                Layout.fillWidth: true
                text: Updates.count > 0 ? "⬆  " + Updates.count + " " + I18n.tr("updates available") : "✓  " + I18n.tr("Up to date")
                font.pixelSize: Theme.t(15)
            }
            Dim { Layout.fillWidth: true; visible: Updates.staged; text: I18n.tr("An update is ready. Restart to finish.") }
            Item { implicitHeight: 6 }
            Label { Layout.fillWidth: true; text: "⟲  " + f.backupText; font.pixelSize: Theme.t(15); color: f.b?.error ? Theme.red : Theme.text }
            Dim { Layout.fillWidth: true; visible: f.b?.configured === true && !f.b.present; text: I18n.tr("Backup disk not connected") }
            Item { Layout.fillHeight: true }
            Row {
                visible: f.medium
                spacing: 8
                Chip { text: I18n.tr("Software Update…"); onClicked: WidgetData.run(["osprey-settings", "update"]) }
                Chip {
                    visible: f.b?.configured === true && f.b.present && !f.b.running
                    text: I18n.tr("Back Up Now")
                    onClicked: WidgetData.run(["osprey-backup", "now"])
                }
            }
        }
    }

    component Ask: Face {
        id: f
        action: () => WidgetData.ipc("spotlight", "askWith", "")
        ColumnLayout {
            anchors.fill: parent
            spacing: 10
            Label { text: "✦ " + I18n.tr("Ask Osprey"); font { pixelSize: Theme.t(16); weight: Font.DemiBold } }
            Dim { Layout.fillWidth: true; visible: !f.medium; wrapMode: Text.WordWrap; text: I18n.tr("Questions, writing and help with your computer.") }
            Item { Layout.fillHeight: true }
            Rectangle {     // looks like a text box; opens Search's Ask mode, where you type
                Layout.fillWidth: true
                implicitHeight: 36
                radius: 18
                color: Theme.tile
                border.color: Theme.stroke
                Dim { anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter } text: I18n.tr("Ask anything…") }
            }
            Flow {
                visible: f.medium
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: [[I18n.tr("Explain…"), I18n.tr("Explain ")], [I18n.tr("Write…"), I18n.tr("Write ")],
                            [I18n.tr("Summarize…"), I18n.tr("Summarize ")], [I18n.tr("Translate…"), I18n.tr("Translate ")]]
                    delegate: Chip {
                        required property var modelData
                        text: modelData[0]
                        onClicked: WidgetData.ipc("spotlight", "askWith", modelData[1])
                    }
                }
            }
        }
    }
}
