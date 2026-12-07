import QtQuick
import Quickshell
import Quickshell.Wayland

// HUD themes: a short power-up over the desktop at login and when you switch to one. Rings open out from the
// middle of the screen, a scan line sweeps down, the theme's name shows, then it all fades. Clicks go
// through it. Reduce motion skips it.
PanelWindow {
    id: intro
    property real t: 0                       // 0 … 1 through the animation
    function play() {
        if (!Theme.motion || run.running) return
        visible = true
        if (screen === Quickshell.screens[0]) Theme.sound("intro")
        run.restart()
    }
    // How far t is from a to b, 0 … 1; and the fade at the end.
    function ramp(a, b) { return Math.max(0, Math.min(1, (t - a) / (b - a))) }
    readonly property real out: 1 - ramp(0.72, 1)

    visible: false
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "osprey-intro"

    Component.onCompleted: if (Theme.hud) play()
    Connections {           // turning HUD on, or going from one HUD theme to another
        target: Theme
        function onHudChanged() { if (Theme.hud) intro.play() }
        function onThemeNameChanged() { if (Theme.hud) intro.play() }
    }
    NumberAnimation { id: run; target: intro; property: "t"; from: 0; to: 1; duration: 1800; onFinished: intro.visible = false }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: 0.55 * intro.ramp(0, 0.12) * intro.out
    }

    Repeater {
        model: [[70, 3, 1], [120, 1, 0.6], [180, 8, 0.45], [240, 1, 0.35]]     // radius, line width, strength
        Rectangle {
            required property var modelData
            required property int index
            readonly property real p: intro.ramp(index * 0.07, 0.45 + index * 0.07)
            anchors.centerIn: parent
            width: modelData[0] * 2; height: width
            radius: width / 2
            color: "transparent"
            border { color: Theme.accent; width: modelData[1] }
            scale: 0.3 + 0.7 * (1 - Math.pow(1 - p, 3))
            opacity: modelData[2] * Math.min(1, p * 3) * intro.out
        }
    }

    Rectangle {                              // the scan line
        width: parent.width; height: 2
        y: parent.height * intro.ramp(0.08, 0.65)
        opacity: intro.out
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: Theme.accent }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    Column {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.verticalCenter; topMargin: 270 }
        opacity: intro.ramp(0.3, 0.45) * intro.out
        spacing: 6
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Theme.themeName.toUpperCase()
            color: Theme.accent
            font { family: Theme.display; pixelSize: Theme.t(26); weight: Font.DemiBold; letterSpacing: 2 + 6 * intro.ramp(0.3, 0.7) }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.tr("Systems online").toUpperCase()
            color: Theme.textDim
            font { family: Theme.display; pixelSize: Theme.t(12); letterSpacing: 4 }
        }
    }
}
