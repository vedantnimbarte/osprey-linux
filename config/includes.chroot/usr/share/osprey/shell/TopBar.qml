import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Networking
import Quickshell.Services.UPower
import Quickshell.Services.SystemTray

// macOS menu bar: Osprey menu, app name and menus on the left; status items and clock on the right.
PanelWindow {
    id: bar

    anchors { top: true; left: true; right: true }
    implicitHeight: Theme.barHeight
    color: Theme.bar
    WlrLayershell.namespace: "osprey-bar"

    // Which menu title is open ("" = none). While one is open, hovering another switches to it.
    property string open: ""

    function toggle(name, item, items) {
        if (open === name) { menu.close(); return }
        open = name
        menu.open(item, items)
    }
    function hoverSwitch(name, item, items) {
        if (open !== "" && open !== name && menu.visible) { open = name; menu.open(item, items) }
    }

    Menu {
        id: menu
        screen: bar.screen
        passTop: Theme.barHeight
        onDismissed: bar.open = ""
    }

    // ---------------------------------------------------------------- left side
    Row {
        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }

        BarButton {
            id: logo
            icon: Theme.shareUrl + "/branding/logo-symbolic.svg"
            iconSize: 15
            highlighted: bar.open === "osprey"
            onClicked: bar.toggle("osprey", logo, Menus.ospreyMenu())
            onEntered: bar.hoverSwitch("osprey", logo, Menus.ospreyMenu())
        }
        BarButton {
            id: appTitle
            text: Menus.appName
            bold: true
            tab: true
            highlighted: bar.open === "app"
            onClicked: bar.toggle("app", appTitle, Menus.appMenu())
            onEntered: bar.hoverSwitch("app", appTitle, Menus.appMenu())
        }
        Repeater {
            model: Menus.titles
            delegate: BarButton {
                id: title
                required property var modelData
                visible: Menus.hasApp || modelData[0] === "Window" || modelData[0] === "Help"
                text: modelData[0]
                highlighted: bar.open === modelData[0]
                onClicked: { bar.toggle(modelData[0], title, modelData[1]()); if (Menus.appMenus.length) Menus.refreshAppMenus() }
                onEntered: bar.hoverSwitch(modelData[0], title, modelData[1]())
            }
        }
    }

    // ---------------------------------------------------------------- right side
    Row {
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 2

        // HUD themes: live readouts of the processor, memory, battery (laptops) and network, from the
        // system monitor in WidgetData.
        Row {
            visible: Theme.hud
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14
            rightPadding: 12
            Repeater {
                model: [["CPU", WidgetData.stats.cpu], ["MEM", WidgetData.stats.mem]].concat(
                    UPower.displayDevice?.isLaptopBattery ? [["PWR", UPower.displayDevice.percentage]] : [])
                Row {
                    id: gauge
                    required property var modelData
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: gauge.modelData[0]
                        color: Theme.textDim
                        font { family: Theme.display; pixelSize: 8; letterSpacing: 1 }
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Repeater {
                            model: 10
                            Rectangle {
                                required property int index
                                width: 3; height: 10
                                color: index < Math.round(gauge.modelData[1] * 10) ? Theme.accent : Theme.tile
                            }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 26
                        text: Math.round(gauge.modelData[1] * 100) + "%"
                        color: Theme.accent
                        font { family: Theme.display; pixelSize: 9 }
                    }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "NET ↓ " + WidgetData.rate(WidgetData.stats.down)
                color: Theme.accent
                font { family: Theme.display; pixelSize: 9; letterSpacing: 0.5 }
            }
        }

        // The desktop this screen shows: its number in a pill.
        // Click: this screen's desktops, New Desktop, Remove This Desktop, Mission Control.
        BarButton {
            id: desktopButton
            readonly property var d: Hypr.desktopOn(bar.screen?.name)
            visible: d !== null
            highlighted: bar.open === "desktops"
            implicitWidth: 34
            onClicked: bar.toggle("desktops", desktopButton, Menus.desktopMenu(bar.screen?.name))
            onEntered: bar.hoverSwitch("desktops", desktopButton, Menus.desktopMenu(bar.screen?.name))
            Rectangle {
                anchors.centerIn: parent
                width: Math.max(20, deskNumber.implicitWidth + 10)
                height: 16
                radius: 5
                color: "transparent"
                border { color: Theme.text; width: 1.3 }
                Text {
                    id: deskNumber
                    anchors.centerIn: parent
                    text: desktopButton.d?.n ?? ""
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.t(11); weight: Font.DemiBold }
                }
            }
        }

        // Screen recording: click to stop (also ⌃⌘Esc).
        BarButton {
            visible: Recorder.active
            icon: Quickshell.iconPath("media-playback-stop-symbolic", true)
            text: I18n.tr("Recording")
            onClicked: Recorder.stop()
        }

        // An app is using the microphone (orange dot), camera (green) or screen (purple), like macOS.
        // Click: which apps. Osprey's own recorder (wf-recorder) has the Recording button above instead.
        BarButton {
            id: privacyButton
            readonly property var mic: Privacy.mic.filter(a => !(Recorder.active && a.binary === "wf-recorder"))
            readonly property var uses: [[mic, "#ff9f0a", I18n.tr("Microphone")], [Privacy.camera, "#30d158", I18n.tr("Camera")],
                                         [Privacy.screen, "#bf5af2", I18n.tr("Screen")]].filter(u => u[0].length > 0)
            function items() {
                const settings = () => Quickshell.execDetached(["osprey-settings", "privacy"])
                return uses.reduce((out, u) => out.concat(u[0].map(a => ({ text: a.name, hint: u[2], action: settings }))), [])
                           .concat([{ sep: true }, { text: I18n.tr("Privacy Settings…"), action: settings }])
            }
            visible: uses.length > 0
            highlighted: bar.open === "privacy"
            implicitWidth: dots.implicitWidth + 16
            onClicked: bar.toggle("privacy", privacyButton, items())
            onEntered: bar.hoverSwitch("privacy", privacyButton, items())
            Row {
                id: dots
                anchors.centerIn: parent
                spacing: 4
                Repeater {
                    model: privacyButton.uses
                    Rectangle { required property var modelData; width: 8; height: 8; radius: 4; color: modelData[1] }
                }
            }
        }

        // Do Not Disturb.
        BarButton {
            visible: Notifs.dnd
            icon: Quickshell.iconPath("weather-clear-night-symbolic", true)
            iconSize: 14
            onClicked: Quickshell.execDetached(["osprey-settings", "focus"])
        }

        // Accessibility › On-screen keyboard: show or hide it (wvkbd toggles on SIGRTMIN; starts it if it quit).
        BarButton {
            visible: Theme.osk
            icon: Quickshell.iconPath("input-keyboard-symbolic", true)
            iconSize: 15
            onClicked: Quickshell.execDetached(["sh", "-c", "pkill -RTMIN -x wvkbd-mobintl || exec wvkbd-mobintl -L 280"])
        }

        // App indicators (status notifier tray).
        Repeater {
            model: SystemTray.items
            delegate: BarButton {
                id: trayItem
                required property SystemTrayItem modelData
                icon: modelData.icon
                onClicked: m => {
                    if (m.button === Qt.RightButton || modelData.onlyMenu) {
                        const p = bar.contentItem.mapFromItem(trayItem, 0, trayItem.height)
                        modelData.display(bar, p.x, p.y)
                    } else modelData.activate()
                }
            }
        }

        // Battery (laptops only).
        BarButton {
            readonly property var dev: UPower.displayDevice
            visible: dev?.isLaptopBattery ?? false
            text: Math.round((dev?.percentage ?? 0) * 100) + "%"
            icon: Quickshell.iconPath(dev?.iconName || "battery-good-symbolic", "battery-good-symbolic")
        }

        // Wi-Fi strength.
        BarButton {
            id: wifi
            readonly property var dev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
            readonly property var net: dev?.networks.values.find(n => n.connected) ?? null
            visible: dev !== null
            icon: {
                if (!Networking.wifiEnabled) return Quickshell.iconPath("network-wireless-disabled-symbolic", true)
                if (!net) return Quickshell.iconPath("network-wireless-offline-symbolic", true)
                const s = net.signalStrength
                const level = s > 0.75 ? "excellent" : s > 0.5 ? "good" : s > 0.25 ? "ok" : "weak"
                return Quickshell.iconPath("network-wireless-signal-" + level + "-symbolic", true)
            }
            highlighted: cc.visible
            onClicked: cc.toggle(wifi)
        }

        // AI menu: what answers Ask, GPU memory, agent sessions with Undo.
        BarButton {
            id: aiButton
            icon: Quickshell.iconPath("starred-symbolic", true)
            iconSize: 15
            highlighted: aiMenu.visible
            onClicked: aiMenu.toggle(aiButton)
        }

        // Control Center (two toggles glyph).
        BarButton {
            id: ccButton
            highlighted: cc.visible
            onClicked: cc.toggle(ccButton)
            implicitWidth: 30
            Column {
                anchors.centerIn: parent
                spacing: 2
                Repeater {
                    model: [true, false]
                    delegate: Rectangle {
                        required property bool modelData
                        width: 15; height: 6; radius: 3
                        color: "transparent"
                        border { color: Theme.text; width: 1.3 }
                        Rectangle {
                            width: 4; height: 4; radius: 2
                            anchors.verticalCenter: parent.verticalCenter
                            x: parent.modelData ? parent.width - width - 1 : 1
                            color: Theme.text
                        }
                    }
                }
            }
        }

        // Clock. Click opens the Notification Center.
        BarButton {
            id: clockButton
            SystemClock { id: clock; precision: SystemClock.Minutes }
            text: Qt.formatDateTime(clock.date, (Theme.menuBarDate ? "ddd d MMM  " : "") + (Theme.clock24 ? "HH:mm" : "h:mm AP"))
            family: Theme.display
            highlighted: nc.visible
            onClicked: nc.toggle(clockButton)
        }
    }

    Connections {
        target: Notifs
        function onToggleCenter() { if (bar.screen?.name === (Hyprland.focusedMonitor?.name ?? bar.screen?.name)) nc.toggle(clockButton) }
    }

    // HUD themes: a line of light along the bottom of the bar.
    Rectangle {
        visible: Theme.hud
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: Theme.edge }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    ControlCenter { id: cc; bar: bar }
    AiMenu { id: aiMenu; bar: bar }
    NotificationCenter { id: nc; bar: bar }
}
