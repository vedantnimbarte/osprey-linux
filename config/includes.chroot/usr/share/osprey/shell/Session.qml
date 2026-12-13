pragma Singleton
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Lock, sleep, and the "Are you sure you want to shut down?" dialog (auto-confirms after 60 s).
Singleton {
    id: root

    property string kind: ""   // "", "logout", "restart", "shutdown"
    property int seconds: 60

    readonly property var copy: ({
        logout: ["Are you sure you want to quit all applications and log out now?", "Log Out"],
        restart: ["Are you sure you want to restart your computer now?", "Restart"],
        shutdown: ["Are you sure you want to shut down your computer now?", "Shut Down"],
    })

    function lock() { Theme.sound("lock"); Hypr.sh("pgrep -xu \"$USER\" hyprlock || hyprlock -c " + Theme.share + "/hypr/hyprlock.conf") }
    function sleep() { lock(); Quickshell.execDetached(["systemctl", "suspend"]) }
    function hibernate() { lock(); Quickshell.execDetached(["systemctl", "hibernate"]) }
    // System Settings › Battery › Hibernate, once the restart that sets it up has happened.
    property bool canHibernate: false
    Process {
        running: true
        command: ["sh", "-c", "test -f /swap/hibernate && grep -q resume= /proc/cmdline"]
        onExited: code => root.canHibernate = code === 0
    }
    function ask(k) { seconds = 60; kind = k }
    function cancel() { kind = "" }
    function confirm() {
        const k = kind
        kind = ""
        if (k === "logout") Hypr.dispatch("hl.dsp.exit()")
        if (k === "restart") Quickshell.execDetached(["systemctl", "reboot"])
        if (k === "shutdown") Quickshell.execDetached(["systemctl", "poweroff"])
    }

    IpcHandler {
        target: "session"
        function logout(): void { root.ask("logout") }
        function restart(): void { root.ask("restart") }
        function shutdown(): void { root.ask("shutdown") }
        function lock(): void { root.lock() }
    }

    Timer {
        running: root.kind !== ""
        interval: 1000
        repeat: true
        onTriggered: if (--root.seconds <= 0) root.confirm()
    }

    PanelWindow {
        visible: root.kind !== ""
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: Qt.rgba(0, 0, 0, 0.25)
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "osprey-panel"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive   // surface only exists while visible

        Rectangle {
            anchors.centerIn: parent
            width: 300
            height: box.implicitHeight + 36
            radius: Theme.r(14)
            color: Theme.panel
            border.color: Theme.stroke
            GlassEdge {}
            focus: true
            Keys.onEscapePressed: root.cancel()
            Keys.onReturnPressed: root.confirm()

            ColumnLayout {
                id: box
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                spacing: 10
                Image {
                    Layout.alignment: Qt.AlignHCenter
                    source: Theme.shareUrl + "/branding/logo.svg"
                    sourceSize: Qt.size(56, 56)
                }
                Text {
                    Layout.fillWidth: true
                    text: root.kind ? root.copy[root.kind][0] : ""
                    color: Theme.text
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("If you do nothing, the computer will ") + (root.kind === "logout" ? "log out" : root.kind === "restart" ? "restart" : "shut down") + " automatically in " + root.seconds + " seconds."
                    color: Theme.textDim
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    font { family: Theme.font; pixelSize: Theme.t(11) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    PushButton { Layout.fillWidth: true; text: I18n.tr("Cancel"); onClicked: root.cancel() }
                    PushButton { Layout.fillWidth: true; text: root.kind ? root.copy[root.kind][1] : ""; primary: true; onClicked: root.confirm() }
                }
            }
        }
    }
}
