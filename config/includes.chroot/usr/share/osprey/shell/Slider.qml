import QtQuick
import Quickshell.Widgets

// Control Center slider (0..1) with a leading icon, like macOS Display / Sound.
// HUD themes: the icon, then a row of segments that light up to the value.
Item {
    id: s
    property real value: 0
    property string icon
    signal moved(real v)
    implicitHeight: 26
    readonly property real v: Math.max(0, Math.min(1, value))

    Rectangle {
        id: track
        visible: !Theme.hud
        anchors.fill: parent
        radius: height / 2
        color: Theme.hover
        clip: true
        Rectangle {
            width: Math.max(track.height, track.width * s.v)
            height: parent.height
            radius: height / 2
            color: Theme.text
        }
    }
    SymIcon {
        x: 6
        anchors.verticalCenter: parent.verticalCenter
        implicitSize: 14
        source: s.icon
        color: Theme.hud ? Theme.accent : Theme.dark ? "#1d1d1f" : "white"   // sits on the fill, which is Theme.text
        opacity: Theme.hud ? 1 : 0.7
    }
    Row {
        id: segments
        visible: Theme.hud
        readonly property int count: 24
        anchors { left: parent.left; leftMargin: 28; right: parent.right; verticalCenter: parent.verticalCenter }
        spacing: 2
        Repeater {
            model: segments.count
            Rectangle {
                required property int index
                width: (segments.width - segments.spacing * (segments.count - 1)) / segments.count
                height: 14
                color: index < Math.round(s.v * segments.count) ? Theme.accent : Theme.tile
                border.color: Theme.a(Theme.accent, 0.25)
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        readonly property real x0: Theme.hud ? segments.x : 0
        function set(m) { s.moved(Math.max(0, Math.min(1, (m.x - x0) / (width - x0)))) }
        onPressed: m => set(m)
        onPositionChanged: m => { if (pressed) set(m) }
        onWheel: w => s.moved(Math.max(0, Math.min(1, s.value + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
    }
}
