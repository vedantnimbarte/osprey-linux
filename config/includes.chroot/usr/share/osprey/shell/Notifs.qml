pragma Singleton
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Notifications
import "logic.js" as Logic

// Notification daemon: banners in the top-right corner, history for the Notification Center.
Singleton {
    id: root

    // Do Not Disturb: switched on by hand, by its schedule, or while recording the screen (System Settings > Focus).
    readonly property var focus: Theme.focus
    readonly property bool scheduled: focus.schedule === true && Logic.inSchedule(clock.hours * 60 + clock.minutes, focus.from ?? "22:00", focus.to ?? "07:00")
    readonly property bool dnd: focus.dnd === true || scheduled || (Recorder.active && focus.whileRecording !== false)
    // Turning it off during its scheduled hours also turns the schedule off, so it stays off.
    function setDnd(on) {
        const f = Object.assign({}, focus)
        f.dnd = on
        if (!on && scheduled) f.schedule = false
        Theme.set("focus", f)
    }
    signal toggleCenter()
    SystemClock { id: clock; precision: SystemClock.Minutes }
    IpcHandler {
        target: "notifications"
        function toggle(): void { root.toggleCenter() }
        function dnd(on: bool): void { root.setDnd(on) }
    }

    // Per-app choices (System Settings > Notifications, settings.json "notifyApps"). An app is added the
    // first time it notifies; `learned` holds new ones until settings.json has them.
    FileView {
        path: Quickshell.env("HOME") + "/.config/osprey/settings.json"
        watchChanges: true
        onFileChanged: reload()
        JsonAdapter { id: notifyPrefs; property var notifyApps: ({}) }
    }
    property var learned: ({})
    function appPrefs(n) {
        const id = n.desktopEntry || n.appName || ""
        const known = notifyPrefs.notifyApps ?? {}
        if (!id) return {}
        if (!known[id] && !learned[id]) {
            learned[id] = { name: n.appName || id, icon: n.appIcon || "", allow: true, banners: true, sound: true }
            Theme.set("notifyApps", Object.assign({}, learned, known))
        }
        return known[id] ?? learned[id]
    }
    function playSound() {
        if (Theme.sounds) Theme.sound("notify")       // HUD interface sounds
        else Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/message.oga"])
    }

    property var banners: []
    readonly property var history: server.trackedNotifications.values

    function dismissBanner(n) { banners = banners.filter(b => b !== n) }
    function clearAll() { history.slice().forEach(n => n.dismiss()) }
    function activate(n) {
        const def = n.actions.find(a => a.identifier === "default")
        if (def) def.invoke()
        else n.dismiss()
    }

    NotificationServer {
        id: server
        bodySupported: true
        bodyMarkupSupported: true
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: n => {
            const app = root.appPrefs(n)
            if (app.allow === false) return          // not tracked: dropped
            n.tracked = true
            if (app.banners !== false && (!root.dnd || n.urgency === NotificationUrgency.Critical)) {
                root.banners = [n].concat(root.banners).slice(0, 4)
                if (app.sound !== false && !(n.hints ?? {})["suppress-sound"]) root.playSound()
            }
        }
    }

    PanelWindow {
        id: win
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        visible: root.banners.length > 0
        anchors { top: true; right: true }
        margins { top: 8; right: 8 }
        implicitWidth: 360
        implicitHeight: col.implicitHeight
        color: "transparent"
        exclusionMode: ExclusionMode.Normal
        WlrLayershell.namespace: "osprey-notify"
        WlrLayershell.layer: WlrLayer.Overlay

        ColumnLayout {
            id: col
            width: parent.width
            spacing: 8
            Repeater {
                model: root.banners
                delegate: NotificationCard {
                    id: banner
                    required property var modelData
                    notification: modelData
                    Layout.fillWidth: true
                    Timer {
                        running: banner.notification.urgency !== NotificationUrgency.Critical
                        interval: 5000
                        onTriggered: root.dismissBanner(banner.notification)
                    }
                    Connections {
                        target: banner.notification
                        function onClosed() { root.dismissBanner(banner.notification) }
                    }
                }
            }
        }
    }
}
