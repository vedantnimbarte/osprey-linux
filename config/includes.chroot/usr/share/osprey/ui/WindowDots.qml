import QtQuick
import Quickshell

// Osprey window buttons for Osprey's own apps (same look as the GTK ones osprey-theme writes): neutral dots
// that fill with the theme's colours when you point at them. Put it at the top-left of the sidebar.
Row {
    id: dots
    property var window                 // the FloatingWindow: Close hides it (the app then quits)
    spacing: 8
    readonly property bool hot: hover.hovered

    HoverHandler { id: hover }

    Repeater {
        model: [
            { sym: "×", col: Theme.red, run: () => { dots.window.visible = false } },
            { sym: "–", col: Theme.c.yellow ?? "#ffd60a", run: () => Quickshell.execDetached(["hyprctl", "eval", "osprey.minimize()"]) },
            // green: full screen, on the same desktop. Double-click the title bar to maximize instead (TitleDrag).
            { sym: "+", col: Theme.green, run: () => Quickshell.execDetached(["hyprctl", "dispatch",
                  'hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" })']) },
        ]
        delegate: Rectangle {
            required property var modelData
            width: 13; height: 13; radius: Theme.hud ? 0 : 6.5       // HUD themes: square
            color: dots.hot ? modelData.col : Theme.a(Theme.text, 0.26)
            border.color: Theme.a(Theme.text, 0.12)
            Behavior on color { ColorAnimation { duration: 120 } }
            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -1
                visible: dots.hot
                text: parent.modelData.sym
                color: Theme.window
                font { family: Theme.font; pixelSize: Theme.t(11); weight: Font.Bold }
            }
            MouseArea { anchors.fill: parent; onClicked: parent.modelData.run() }
        }
    }
}
