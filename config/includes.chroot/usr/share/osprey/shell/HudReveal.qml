import QtQuick

// HUD themes: a panel unfolds from a line at its top when it opens. Use as the panel's transform, with
// `open` bound to whether it shows: transform: HudReveal { open: pop.visible }. Reduce motion skips it.
Scale {
    id: s
    property bool open: false
    origin.y: 0
    onOpenChanged: play()
    Component.onCompleted: play()
    function play() { if (open && Theme.hud && Theme.motion) unfold.restart() }
    property NumberAnimation unfold: NumberAnimation {
        target: s; property: "yScale"; from: 0.03; to: 1; duration: 200; easing.type: Easing.OutCubic
    }
}
