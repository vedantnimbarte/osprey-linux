import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import "logic.js" as Logic

// macOS Dock: pinned + running apps (dot under running ones), minimized windows, Trash.
// Icons magnify under the pointer. Right-click for windows / Keep in Dock / Quit.
// Size, magnification, auto-hide and screen edge come from System Settings › Desktop & Dock.
PanelWindow {
    id: dock

    readonly property string edge: Theme.dockEdge       // bottom | left | right
    readonly property bool vertical: edge !== "bottom"

    anchors { bottom: true; top: vertical; left: edge !== "right"; right: edge !== "left" }
    // Room for magnified icons and the name label (beside the icons on a side dock).
    readonly property int depth: Math.ceil(base * (1 + Theme.dockMagnify)) + (vertical ? 270 : 60)
    implicitHeight: depth
    implicitWidth: depth
    exclusiveZone: Theme.dockReserve
    color: "transparent"
    WlrLayershell.namespace: "osprey-dock"
    mask: Region { item: dock.shown ? hit : strip }

    readonly property int base: Theme.dockIcon
    readonly property int gap: 6
    // Pointer position along the dock, relative to where the un-magnified row would start (stable
    // while icons grow). Window coordinates, never row.x: the row re-centres as icons grow, and reading
    // its x here made sizes -> row.x -> mouseX -> sizes loop forever in layout, freezing the whole shell.
    readonly property real mouseX: !hover.hovered ? -1
        : vertical ? hover.point.scenePosition.y - (height - plainWidth) / 2
                   : hover.point.scenePosition.x - (width - plainWidth) / 2

    // Auto-hide: slid off the edge until the pointer touches the edge strip; back shortly after it leaves.
    property bool shown: !Theme.dockAutohide
    readonly property bool wanted: !Theme.dockAutohide || inside.hovered || menu.visible
    onWantedChanged: if (wanted) { hideLater.stop(); shown = true } else hideLater.restart()
    Timer { id: hideLater; interval: 500; onTriggered: dock.shown = false }

    // One entry per app: pinned first (in order), then running apps that aren't pinned.
    readonly property var apps: {
        const list = []
        const byKey = {}
        for (const id of Apps.pinned) {
            const e = Apps.byId(id)
            if (!e) continue
            byKey[id] = { key: id, entry: e, cls: "", windows: [] }
            list.push(byKey[id])
        }
        for (const t of Hypr.toplevels) {
            if (!t.workspace) continue
            const c = Hypr.cls(t)
            const e = Apps.forClass(c)
            const k = e?.id ?? c
            if (!byKey[k]) {
                byKey[k] = { key: k, entry: e, cls: c, windows: [] }
                list.push(byKey[k])
            }
            byKey[k].windows.push(t)
        }
        return list
    }
    readonly property var minimized: Hypr.toplevels.filter(t => Hypr.isMinimized(t))
    readonly property int count: apps.length + minimized.length + 1
    readonly property real plainWidth: count * (base + gap) + 1   // icons + gaps + 1px divider

    function iconSize(i) { return Logic.magnify(i, base, gap, mouseX, Theme.dockMagnify) }

    function activate(app, item) {
        const wins = app.windows.filter(t => Hypr.isNormal(t) || Hypr.isMinimized(t))
        if (wins.length === 0) {
            item.bounce()
            Apps.launch(app.entry)
            return
        }
        const active = Hyprland.activeToplevel
        const mine = wins.indexOf(active)
        // Already focused: cycle its windows. Otherwise bring up the most recent one.
        const next = mine >= 0 ? wins[(mine + 1) % wins.length]
            : wins.slice().sort((a, b) => (a.lastIpcObject?.focusHistoryID ?? 99) - (b.lastIpcObject?.focusHistoryID ?? 99))[0]
        Hypr.focus(next)
    }

    function contextMenu(app, item) {
        const items = []
        for (const t of app.windows)
            items.push({ text: t.title || Apps.name(app.cls), action: () => Hypr.focus(t) })
        if (items.length) items.push({ sep: true })
        if (app.entry) {
            items.push({ text: app.windows.length ? "New Window" : "Open", action: () => Apps.launch(app.entry) })
            if (Apps.hybrid) items.push({ text: I18n.tr("Open on Dedicated GPU"), action: () => Apps.launch(app.entry, true) })
            const pinned = Apps.isPinned(app.key)
            items.push({ text: I18n.tr("Keep in Dock"), checked: pinned, action: () => Apps.setPinned(app.key, !pinned) })
        }
        if (app.windows.length) {
            items.push({ sep: true })
            items.push({ text: I18n.tr("Quit"), action: () => app.windows.forEach(t => Hypr.close(t)) })
        }
        menu.open(item, items)
    }

    Menu {
        id: menu
        screen: dock.screen
        upward: !dock.vertical
        beside: dock.edge === "left" ? "right" : dock.edge === "right" ? "left" : ""
        ownerOffsetY: height - dock.height
        ownerOffsetX: dock.edge === "right" ? width - dock.width : 0
    }

    Item {
        anchors.fill: parent
        HoverHandler { id: inside }      // pointer anywhere in the input region keeps an auto-hidden dock out

        // Input region = the dock background, out to the screen edge. Magnified icons draw past it but
        // the region stays put: growing it on hover makes the compositor re-send enter/leave in a loop.
        Item {
            id: hit
            x: dock.edge === "left" ? 0 : dock.edge === "right" ? bg.x : bg.x - 40
            y: dock.vertical ? bg.y - 40 : bg.y
            width: dock.edge === "left" ? bg.x + bg.width : dock.edge === "right" ? dock.width - bg.x : bg.width + 80
            height: dock.vertical ? bg.height + 80 : dock.height - y
        }
        // While auto-hidden, only a 2 px strip along the screen edge takes the pointer.
        Item {
            id: strip
            x: dock.edge === "right" ? dock.width - width : hit.x
            y: dock.vertical ? hit.y : dock.height - height
            width: dock.vertical ? 2 : hit.width
            height: dock.vertical ? hit.height : 2
        }

        Item {
            id: slide
            anchors.fill: parent
            property real off: dock.shown ? 0 : dock.base + 24
            Behavior on off { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            transform: Translate {
                x: dock.edge === "left" ? -slide.off : dock.edge === "right" ? slide.off : 0
                y: dock.vertical ? 0 : slide.off
            }

            Rectangle {
                id: bg
                x: dock.edge === "left" ? 6 : dock.edge === "right" ? dock.width - width - 6 : (dock.width - width) / 2
                y: dock.vertical ? (dock.height - height) / 2 : dock.height - height - 6
                width: dock.vertical ? dock.base + 14 : row.width + 16
                height: dock.vertical ? row.height + 16 : dock.base + 14
                radius: Theme.r(20)
                color: Theme.dock
                border.color: Theme.stroke
                GlassEdge {}
                Repeater {          // HUD themes: tick marks along the Dock's open edge, a longer one every fifth
                    model: Theme.hud ? Math.floor(((dock.vertical ? bg.height : bg.width) - 8) / 8) : 0
                    Rectangle {
                        required property int index
                        readonly property bool major: index % 5 === 0
                        width: dock.vertical ? (major ? 7 : 3) : 1
                        height: dock.vertical ? 1 : (major ? 7 : 3)
                        x: dock.vertical ? (dock.edge === "left" ? bg.width - width : 0) : index * 8 + 8
                        y: dock.vertical ? index * 8 + 8 : 0
                        color: Theme.a(Theme.accent, major ? 0.8 : 0.4)
                    }
                }
            }

            Grid {
                id: row
                x: dock.edge === "left" ? bg.x + 7 : dock.edge === "right" ? bg.x + bg.width - width - 7 : bg.x + (bg.width - width) / 2
                y: dock.vertical ? bg.y + (bg.height - height) / 2 : bg.y + bg.height - height - 7
                rows: dock.vertical ? -1 : 1           // one row, or one column on a side dock
                columns: dock.vertical ? 1 : -1
                spacing: dock.gap

                // Passive: sees the pointer even while an icon's MouseArea has the hover.
                HoverHandler { id: hover }

                Repeater {
                    model: dock.apps
                    delegate: DockIcon {
                        id: icon
                        required property var modelData
                        required property int index
                        size: dock.iconSize(index)
                        source: Apps.icon(modelData.entry, modelData.cls)
                        label: modelData.entry?.name ?? Apps.name(modelData.cls)
                        running: modelData.windows.length > 0
                        onClicked: dock.activate(modelData, icon)
                        onRightClicked: dock.contextMenu(modelData, icon)
                    }
                }

                // Divider before minimized windows and Trash.
                Item {
                    width: dock.vertical ? dock.base * 1.6 : 1
                    height: dock.vertical ? 1 : dock.base * 1.6
                    Rectangle {
                        x: dock.edge === "left" ? dock.base * 0.1 : dock.edge === "right" ? parent.width - width - dock.base * 0.1 : 0
                        y: dock.vertical ? 0 : parent.height - height - dock.base * 0.1
                        width: dock.vertical ? dock.base * 0.8 : 1
                        height: dock.vertical ? 1 : dock.base * 0.8
                        color: Theme.stroke
                    }
                }

                Repeater {
                    model: dock.minimized
                    delegate: DockIcon {
                        id: mini
                        required property var modelData
                        required property int index
                        size: dock.iconSize(dock.apps.length + index)
                        label: modelData.title
                        source: ""
                        onClicked: Hypr.focus(modelData)
                        onRightClicked: menu.open(mini, [{ text: I18n.tr("Close"), action: () => Hypr.close(modelData) }])
                        ScreencopyView {
                            anchors.fill: parent
                            captureSource: mini.modelData.wayland
                            live: false
                            constraintSize: Qt.size(parent.width, parent.height)
                        }
                        SymIcon {
                            anchors { right: parent.right; bottom: parent.bottom }
                            implicitSize: parent.width * 0.4
                            source: Apps.icon(Apps.forClass(Hypr.cls(mini.modelData)), Hypr.cls(mini.modelData))
                        }
                    }
                }

                DockIcon {
                    id: trash
                    size: dock.iconSize(dock.count - 1)
                    source: Quickshell.iconPath("user-trash", "user-trash-full")
                    label: I18n.tr("Trash")
                    onClicked: Quickshell.execDetached(["osprey-files", "trash:///"])
                }
            }
        }
    }
}
