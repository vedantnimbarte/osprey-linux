import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "logic.js" as Logic

// Launchpad (F4, the Dock's Launchpad icon, or Spotlight): every app on a frosted full screen.
// Type to filter, arrows and Return to pick, Esc or a click on the background to close.
PanelWindow {
    id: lp

    visible: false
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "osprey-launchpad"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive   // surface only exists while visible

    property int current: 0
    readonly property string q: field.text.trim().toLowerCase()
    readonly property var apps: q
        ? Apps.all.map(e => ({ e, s: Math.max(Logic.score(q, e.name), Logic.score(q, String(e.keywords ?? "")) * 0.6) }))
            .filter(x => x.s > 0).sort((a, b) => b.s - a.s).map(x => x.e)
        : Apps.all
    readonly property int cols: Math.max(4, Math.min(8, Math.floor((width - 160) / 150)))

    function toggle() {
        if (visible) { visible = false; return }
        field.text = ""
        current = 0
        visible = true
        Theme.sound("open")
    }
    function launch(e) { visible = false; Apps.launch(e) }
    onVisibleChanged: if (visible) Qt.callLater(() => field.forceActiveFocus())

    IpcHandler {
        target: "launchpad"
        function toggle(): void { lp.toggle() }
    }

    Rectangle {     // tint over the blur (osprey.lua blurs the osprey-launchpad layer)
        anchors.fill: parent
        color: Theme.a(Theme.c.background, Theme.glass ? 0.45 : 0.96)
        MouseArea { anchors.fill: parent; onClicked: lp.visible = false }
    }

    Rectangle {
        id: searchBox
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 60 }
        width: 260; height: 32
        radius: Theme.r(9)
        color: Theme.tile
        border.color: Theme.stroke
        TextInput {
            id: field
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.text
            selectionColor: Theme.accent
            clip: true
            font { family: Theme.font; pixelSize: Theme.t(14) }
            onTextChanged: lp.current = 0
            Keys.onEscapePressed: lp.visible = false
            Keys.onReturnPressed: if (lp.apps[lp.current]) lp.launch(lp.apps[lp.current])
            Keys.onEnterPressed: if (lp.apps[lp.current]) lp.launch(lp.apps[lp.current])
            Keys.onLeftPressed: e => { if (text) e.accepted = false; else lp.current = Math.max(0, lp.current - 1) }
            Keys.onRightPressed: e => { if (text) e.accepted = false; else lp.current = Math.min(lp.apps.length - 1, lp.current + 1) }
            Keys.onUpPressed: lp.current = Math.max(0, lp.current - lp.cols)
            Keys.onDownPressed: lp.current = Math.min(lp.apps.length - 1, lp.current + lp.cols)
            Text {
                visible: !field.text
                anchors.centerIn: parent
                text: I18n.tr("Search")
                color: Theme.textDim
                font: field.font
            }
        }
    }

    GridView {
        id: grid
        anchors { top: searchBox.bottom; topMargin: 40; bottom: parent.bottom; bottomMargin: (Theme.dockEdge === "bottom" ? Theme.dockReserve : 0) + 20; horizontalCenter: parent.horizontalCenter }
        width: lp.cols * cellWidth
        cellWidth: 150
        cellHeight: 130
        clip: true
        model: lp.visible ? lp.apps : []
        currentIndex: lp.current
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)
        delegate: Item {
            required property var modelData
            required property int index
            width: grid.cellWidth; height: grid.cellHeight
            Rectangle {
                anchors { fill: parent; margins: 6 }
                radius: Theme.r(14)
                color: index === lp.current && lp.q ? Theme.hover : "transparent"
            }
            AppTile {
                id: icon
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 14 }
                size: 72
                source: Apps.icon(modelData)
                scale: tileMouse.pressed ? 0.92 : 1
                Behavior on scale { NumberAnimation { duration: 90 } }
            }
            Text {
                anchors { top: icon.bottom; topMargin: 8; horizontalCenter: parent.horizontalCenter }
                width: parent.width - 16
                horizontalAlignment: Text.AlignHCenter
                text: modelData.name
                color: Theme.text
                elide: Text.ElideRight
                font { family: Theme.font; pixelSize: Theme.t(12) }
            }
            MouseArea {
                id: tileMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: lp.launch(modelData)
            }
        }
    }
}
