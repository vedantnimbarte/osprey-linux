import QtQuick
import Quickshell
import Quickshell.Wayland

// macOS-style dropdown menu (menu bar titles, dock icons).
// Items: { text, hint, action, enabled, checked, sub: [items] } or { sep: true }. An item with `sub` opens a
// submenu beside it when you point at it (one level; Menus.appMenuItems puts anything deeper inline).
//
// Drawn inside a transparent full-screen layer rather than an xdg popup: a popup opened by a
// click takes an implicit grab, and Hyprland then stops sending pointer motion to the bar, which
// breaks hover-switching between menu titles. The layer starts `passTop` px down so the bar stays
// live; a click anywhere else closes the menu (like macOS), and Escape closes it.
PanelWindow {
    id: menu

    property var items: []
    property Item source: null
    property bool upward: false        // open above the source (dock at the bottom)
    property string beside: ""         // "left" | "right": open beside the source instead (dock on a side)
    property int passTop: 0            // leave this strip at the top (the menu bar) uncovered
    property real ownerOffsetY: 0      // y of the owner window (bar/dock) on screen
    property real ownerOffsetX: 0      // x of the owner window on screen
    property var pending: null
    // the open submenu: its items and the row it hangs from (in this layer's coordinates)
    property var subItems: []
    property real subRowY: 0
    property int subIndex: -1

    signal dismissed()

    function open(src, list) {
        items = list
        closeSub()
        source = src
        const p = src.mapToItem(null, 0, 0)
        srcX = p.x; srcY = p.y; srcH = src.height; srcW = src.width
        if (!visible) Theme.sound("open")       // not again when you slide along the menu bar
        visible = true
    }
    function close() { visible = false }
    function openSub(row, index, list) {
        subRowY = row.mapToItem(menu.contentItem, 0, 0).y
        subIndex = index
        subItems = list
    }
    function closeSub() { subItems = []; subIndex = -1 }
    function run(action) {
        pending = action
        visible = false
        runLater.restart()
    }

    // Bindings, not values set in open(): the new items (box size) and this layer's height
    // (ownerOffsetY) are only known after open() returns.
    property real srcX: 0
    property real srcY: 0
    property real srcH: 0
    property real srcW: 0
    readonly property real boxX: beside === "right" ? srcX + ownerOffsetX + srcW + 8
                               : beside === "left" ? srcX + ownerOffsetX - box.width - 8
                               : Math.max(4, Math.min(srcX + ownerOffsetX, (screen?.width ?? 1920) - box.width - 4))
    readonly property real boxY: beside !== "" ? Math.max(4, Math.min(srcY + ownerOffsetY - passTop, height - box.height - 4))
                               : upward ? srcY + ownerOffsetY - passTop - box.height - 8
                                        : srcY + ownerOffsetY + srcH - passTop + 2

    visible: false
    anchors { top: true; bottom: true; left: true; right: true }
    margins.top: passTop
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "osprey-panel"
    // OnDemand, not Exclusive: Hyprland sends *all* pointer input to an exclusive-keyboard layer,
    // even over the bar, which would stop hover-switching between menu titles.
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    onVisibleChanged: {
        if (visible) Qt.callLater(() => box.forceActiveFocus())
        else { closeSub(); dismissed() }
    }

    // Run the action after the menu is gone, so app shortcuts reach the focused window.
    Timer {
        id: runLater
        interval: 90
        onTriggered: { const f = menu.pending; menu.pending = null; if (f) f() }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: menu.visible = false
    }

    Rectangle {
        id: box
        x: menu.boxX
        y: menu.boxY
        width: Math.max(230, list.implicitWidth + 10)
        height: list.implicitHeight + 10
        radius: Theme.r(10)
        color: Theme.panel
        border.color: Theme.stroke
        transform: HudReveal { open: menu.visible }
        GlassEdge {}
        Keys.onEscapePressed: menu.visible = false

        MouseArea { anchors.fill: parent }    // clicks between rows don't close the menu

        Column {
            id: list
            x: 5; y: 5
            width: box.width - 10
            Repeater {
                model: menu.items
                delegate: MenuRow { width: list.width; main: true }
            }
        }
    }

    // The submenu: beside the row, on the right unless that runs off the screen.
    Rectangle {
        id: subBox
        visible: menu.subItems.length > 0
        readonly property bool flip: box.x + box.width + width + 4 > (menu.screen?.width ?? 1920)
        x: flip ? box.x - width + 4 : box.x + box.width - 4
        y: Math.max(4, Math.min(menu.subRowY - 5, menu.height - height - 4))
        width: Math.max(200, subList.implicitWidth + 10)
        height: subList.implicitHeight + 10
        radius: Theme.r(10)
        color: Theme.panel
        border.color: Theme.stroke
        transform: HudReveal { open: subBox.visible }
        GlassEdge {}
        MouseArea { anchors.fill: parent }
        Column {
            id: subList
            x: 5; y: 5
            width: subBox.width - 10
            Repeater {
                model: menu.subItems
                delegate: MenuRow { width: subList.width; main: false }
            }
        }
    }

    component MenuRow: Item {
        id: row
        required property var modelData
        required property int index
        property bool main                         // a row of the menu itself, not of the submenu
        readonly property bool sep: modelData.sep === true
        readonly property bool on: !sep && modelData.enabled !== false
        readonly property bool hasSub: (modelData.sub ?? []).length > 0
        readonly property bool lit: on && (mouse.containsMouse || (main && hasSub && menu.subIndex === index))
        implicitWidth: label.implicitWidth + hint.implicitWidth + 64
        height: sep ? 11 : 24

        Rectangle {
            visible: row.sep
            anchors.centerIn: parent
            width: parent.width - 18
            height: 1
            color: Theme.stroke
        }
        Rectangle {
            anchors.fill: parent
            visible: !row.sep
            radius: Theme.r(5)
            color: row.lit ? Theme.accent : "transparent"
        }
        Text {
            visible: row.modelData.checked === true
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "✓"
            color: Theme.text
            font { family: Theme.font; pixelSize: Theme.t(12) }
        }
        Text {
            id: label
            visible: !row.sep
            x: 22
            anchors.verticalCenter: parent.verticalCenter
            text: row.modelData.text ?? ""
            color: Theme.text
            opacity: row.on ? 1 : 0.35
            font { family: Theme.font; pixelSize: Theme.fontSize }
        }
        Text {
            id: hint
            visible: !row.sep
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            text: row.hasSub ? "›" : (row.modelData.hint ?? "")
            color: row.lit ? Theme.text : Theme.textDim
            font { family: Theme.font; pixelSize: row.hasSub ? Theme.fontSize + 3 : Theme.fontSize }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: row.on
            // pointing at a row of the menu opens its submenu, or closes the one that's open
            onContainsMouseChanged: if (containsMouse && row.main) {
                if (row.hasSub) menu.openSub(row, row.index, row.modelData.sub)
                else menu.closeSub()
            }
            onClicked: {
                if (row.hasSub) return menu.openSub(row, row.index, row.modelData.sub)
                menu.run(row.modelData.action)
            }
        }
    }
}
