import QtQuick
import Quickshell
import Quickshell.Hyprland

// A panel that drops down from a menu-bar item (Control Center, Notification Center).
PopupWindow {
    id: pop
    property var bar
    property Item source: null
    default property alias content: body.data
    property int panelWidth: 320
    property int panelHeight: body.childrenRect.height + 24

    function toggle(src) {
        if (visible) { visible = false; return }
        source = src
        visible = true
        Theme.sound("open")
    }

    anchor.item: source
    anchor.edges: Edges.Bottom | Edges.Right
    anchor.gravity: Edges.Bottom | Edges.Left
    anchor.adjustment: PopupAdjustment.All
    anchor.margins.top: 4
    implicitWidth: panelWidth
    implicitHeight: panelHeight
    color: "transparent"
    visible: false

    HyprlandFocusGrab {
        windows: [pop, pop.bar]
        active: pop.visible
        onCleared: pop.visible = false
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.r(16)
        color: Theme.panel
        border.color: Theme.stroke
        transform: HudReveal { open: pop.visible }
        GlassEdge {}
        Item {
            id: body
            x: 12; y: 12
            width: parent.width - 24
            height: childrenRect.height
        }
    }
}
