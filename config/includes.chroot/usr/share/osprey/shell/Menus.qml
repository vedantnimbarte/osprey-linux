pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Contents of the menu bar menus. App menus send the standard shortcut to the
// focused app (Cmd+C -> Ctrl+C...), so File/Edit/View work in every app.
Singleton {
    readonly property var active: Hyprland.activeToplevel
    readonly property bool hasApp: !!active && Hypr.isNormal(active)
    readonly property string appName: hasApp ? Apps.name(Hypr.cls(active)) : "Desktop"
    readonly property bool tiled: Hypr.tiled[Hyprland.focusedWorkspace?.id] ?? Theme.tilingDefault

    function key(k, shift) { return () => Hypr.cmd(k, shift) }

    // ------------------------------------------------------------ the app's own menus
    // Qt/KDE apps export their menus over D-Bus (osprey-appmenu); then the menu bar shows them
    // instead of the generic File/Edit/View.
    property var appMenus: []
    readonly property int activePid: hasApp ? (active?.lastIpcObject?.pid ?? 0) : 0
    onActivePidChanged: refreshAppMenus()
    function refreshAppMenus() { if (activePid > 0) registry.reload(); else appMenus = [] }
    FileView {
        id: registry
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/osprey-appmenu.json"
        printErrors: false
        onLoaded: {
            let known = false
            try { known = !!JSON.parse(text())[String(activePid)] } catch (e) {}
            if (!known) { appMenus = []; return }
            layoutProc.command = ["osprey-appmenu", "layout", String(activePid)]
            layoutProc.running = true
        }
        onLoadFailed: appMenus = []
    }
    Process {
        id: layoutProc
        stdout: StdioCollector { onStreamFinished: { try { appMenus = JSON.parse(text) } catch (e) { appMenus = [] } } }
    }
    function clickAppMenu(id) { Quickshell.execDetached(["osprey-appmenu", "click", String(activePid), String(id)]) }
    // A submenu opens beside its title (Menu.qml); one inside that is shown inline, indented under its title.
    function appMenuItems(menu, indent, deep) {
        const out = []
        for (const c of (menu.children ?? [])) {
            if (c.sep) { out.push({ sep: true }); continue }
            if (c.children && !deep) {
                out.push({ text: c.label, enabled: c.enabled !== false, sub: appMenuItems(c, "", true) })
                continue
            }
            if (c.children) {
                out.push({ text: (indent ?? "") + c.label, enabled: false })
                for (const i of appMenuItems(c, (indent ?? "") + "    ", true)) out.push(i)
                continue
            }
            const id = c.id
            out.push({ text: (indent ?? "") + c.label, hint: c.shortcut ?? "", enabled: c.enabled !== false, checked: c.checked === true,
                       action: () => clickAppMenu(id) })
        }
        return out
    }
    // Titles for the menu bar: [title, () => items].
    readonly property var titles: {
        const std = [["File", () => fileMenu()], ["Edit", () => editMenu()], ["View", () => viewMenu()],
                     ["Window", () => windowMenu()], ["Help", () => helpMenu()]]
        if (!appMenus.length) return std
        const mine = appMenus.filter(m => !m.sep && m.label).map(m => [m.label, () => appMenuItems(m)])
        const has = l => mine.some(m => m[0] === l)
        if (!has("Window")) mine.push(std[3])
        if (!has("Help")) mine.push(std[4])
        return mine
    }

    function ospreyMenu() {
        return [
            { text: I18n.tr("About This Computer"), action: () => About.show() },
            { sep: true },
            { text: I18n.tr("System Settings…"), action: () => Quickshell.execDetached(["osprey-settings"]) },
            { text: I18n.tr("App Store…"), action: () => Quickshell.execDetached(["osprey-store"]) },
            { text: Updates.count > 0 ? "Software Update… (" + Updates.count + ")" : Updates.staged ? "Restart to Update…" : "Software Update…",
              action: () => Quickshell.execDetached(["osprey-settings", "update"]) },
            { sep: true },
            { text: I18n.tr("Game Mode"), enabled: Apps.byId("steam") !== null, action: () => Quickshell.execDetached(["osprey-session", "switch", "game"]) },
            { sep: true },
            { text: I18n.tr("Force Quit ") + appName, hint: "⌥⌘⎋", enabled: hasApp, action: () => Hypr.dispatch("hl.dsp.window.kill()") },
            { sep: true },
            { text: I18n.tr("Sleep"), action: () => Session.sleep() },
            Session.canHibernate ? { text: I18n.tr("Hibernate"), action: () => Session.hibernate() } : null,
            { text: I18n.tr("Restart…"), action: () => Session.ask("restart") },
            { text: I18n.tr("Shut Down…"), action: () => Session.ask("shutdown") },
            { sep: true },
            { text: I18n.tr("Lock Screen"), hint: I18n.tr("⌃⌘Q"), action: () => Session.lock() },
            { text: I18n.tr("Switch User…"), hint: I18n.tr("⌃⇧⌘Q"), action: () => Quickshell.execDetached(["osprey-session", "switch-user"]) },
            { text: I18n.tr("Log Out…"), hint: I18n.tr("⇧⌘Q"), action: () => Session.ask("logout") },
        ].filter(i => i)
    }

    function appMenu() {
        return [
            { text: I18n.tr("Hide ") + appName, hint: I18n.tr("⌘H"), enabled: hasApp, action: () => Hypr.lua("osprey.hide_app()") },
            { sep: true },
            { text: I18n.tr("Quit ") + appName, hint: I18n.tr("⌘Q"), enabled: hasApp, action: () => Hypr.lua("osprey.quit_app()") },
        ]
    }

    function fileMenu() {
        return [
            { text: I18n.tr("New Window"), hint: I18n.tr("⌘N"), enabled: hasApp, action: key("N") },
            { text: I18n.tr("New Tab"), hint: I18n.tr("⌘T"), enabled: hasApp, action: key("T") },
            { text: I18n.tr("Open…"), hint: I18n.tr("⌘O"), enabled: hasApp, action: key("O") },
            { sep: true },
            { text: I18n.tr("Save"), hint: I18n.tr("⌘S"), enabled: hasApp, action: key("S") },
            { text: I18n.tr("Save As…"), hint: I18n.tr("⇧⌘S"), enabled: hasApp, action: key("S", true) },
            { text: I18n.tr("Print…"), hint: I18n.tr("⌘P"), enabled: hasApp, action: key("P") },
            { sep: true },
            { text: I18n.tr("Close"), hint: I18n.tr("⌘W"), enabled: hasApp, action: () => Hypr.lua("osprey.close()") },
        ]
    }

    function editMenu() {
        return [
            { text: I18n.tr("Undo"), hint: I18n.tr("⌘Z"), enabled: hasApp, action: key("Z") },
            { text: I18n.tr("Redo"), hint: I18n.tr("⇧⌘Z"), enabled: hasApp, action: key("Z", true) },
            { sep: true },
            { text: I18n.tr("Cut"), hint: I18n.tr("⌘X"), enabled: hasApp, action: key("X") },
            { text: I18n.tr("Copy"), hint: I18n.tr("⌘C"), enabled: hasApp, action: key("C") },
            { text: I18n.tr("Paste"), hint: I18n.tr("⌘V"), enabled: hasApp, action: key("V") },
            { text: I18n.tr("Select All"), hint: I18n.tr("⌘A"), enabled: hasApp, action: key("A") },
            { sep: true },
            { text: I18n.tr("Find…"), hint: I18n.tr("⌘F"), enabled: hasApp, action: key("F") },
        ]
    }

    function viewMenu() {
        return [
            { text: I18n.tr("Zoom In"), hint: "⌘+", enabled: hasApp, action: key("equal") },
            { text: I18n.tr("Zoom Out"), hint: "⌘−", enabled: hasApp, action: key("minus") },
            { text: I18n.tr("Actual Size"), hint: "⌘0", enabled: hasApp, action: key("0") },
            { sep: true },
            { text: I18n.tr("Reload"), hint: I18n.tr("⌘R"), enabled: hasApp, action: key("R") },
            { sep: true },
            { text: (active?.lastIpcObject?.fullscreen ?? 0) >= 2 ? "Exit Full Screen" : "Enter Full Screen", hint: I18n.tr("⌃⌘F"), enabled: hasApp,
              action: () => Hypr.dispatch('hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" })') },
        ]
    }

    // The menu bar's desktop menu: the desktops of the bar's screen (a monitor name), then New / Remove.
    function desktopMenu(screen) {
        const ds = Hypr.desktopsOn(screen), cur = Hypr.desktopOn(screen)?.id
        return ds.map(d => ({ text: Hypr.desktopName(d), checked: d.id === cur, hint: d.n <= 9 ? "⌃" + d.n : "",
                              action: () => Hypr.workspace(d.id) }))
            .concat([
                { sep: true },
                { text: I18n.tr("New Desktop"), action: () => Hypr.newDesktop(screen) },
                { text: I18n.tr("Remove This Desktop"), enabled: ds.length > 1, action: () => Hypr.removeDesktop(cur) },
                { sep: true },
                { text: I18n.tr("Overview"), hint: "⌃↑", action: () => Quickshell.execDetached(["qs", "ipc", "-p", "/usr/share/osprey/shell", "call", "mission", "toggle"]) },
            ])
    }

    function windowMenu() {
        const list = [
            { text: I18n.tr("Minimize"), hint: I18n.tr("⌘M"), enabled: hasApp, action: () => Hypr.lua("osprey.minimize()") },
            { text: I18n.tr("Zoom"), enabled: hasApp, action: () => Hypr.lua('osprey.snap("up")') },
            { sep: true },
            { text: I18n.tr("Tile Window to Left"), hint: "⌥⌘←", enabled: hasApp, action: () => Hypr.lua('osprey.snap("left")') },
            { text: I18n.tr("Tile Window to Right"), hint: "⌥⌘→", enabled: hasApp, action: () => Hypr.lua('osprey.snap("right")') },
            { text: I18n.tr("Center"), hint: "⌥⌘↓", enabled: hasApp, action: () => Hypr.lua('osprey.snap("down")') },
            { text: I18n.tr("Fill"), hint: "⌥⌘↩", enabled: hasApp, action: () => Hypr.lua('osprey.snap("fill")') },
            { sep: true },
            { text: I18n.tr("Top Left Quarter"), hint: I18n.tr("⌥⌘U"), enabled: hasApp, action: () => Hypr.lua('osprey.snap("tl")') },
            { text: I18n.tr("Top Right Quarter"), hint: I18n.tr("⌥⌘I"), enabled: hasApp, action: () => Hypr.lua('osprey.snap("tr")') },
            { text: I18n.tr("Bottom Left Quarter"), hint: I18n.tr("⌥⌘J"), enabled: hasApp, action: () => Hypr.lua('osprey.snap("bl")') },
            { text: I18n.tr("Bottom Right Quarter"), hint: I18n.tr("⌥⌘K"), enabled: hasApp, action: () => Hypr.lua('osprey.snap("br")') },
            { text: I18n.tr("Left Third"), hint: I18n.tr("⌥⌘D"), enabled: hasApp, action: () => Hypr.lua('osprey.snap("l3")') },
            { text: I18n.tr("Center Third"), hint: I18n.tr("⌥⌘F"), enabled: hasApp, action: () => Hypr.lua('osprey.snap("c3")') },
            { text: I18n.tr("Right Third"), hint: I18n.tr("⌥⌘G"), enabled: hasApp, action: () => Hypr.lua('osprey.snap("r3")') },
            { text: I18n.tr("Left Two Thirds"), hint: I18n.tr("⌥⌘E"), enabled: hasApp, action: () => Hypr.lua('osprey.snap("l23")') },
            { text: I18n.tr("Right Two Thirds"), hint: I18n.tr("⌥⌘T"), enabled: hasApp, action: () => Hypr.lua('osprey.snap("r23")') },
            { sep: true },
            { text: I18n.tr("Tile This Desktop"), hint: I18n.tr("⌃⌘T"), checked: tiled, action: () => Hypr.lua("osprey.toggle_tiling()") },
            { text: I18n.tr("Overview"), hint: "⌃↑", action: () => Hypr.sh(Theme.ipc + "mission toggle") },
            { sep: true },
        ]
        // The desktops of the window's screen, numbered by position, like the menu bar and ⌃⇧1…9.
        for (const d of Hypr.desktopsOn(active?.monitor?.name).filter(d => d.id !== (active?.workspace?.id ?? Hypr.desktop?.id)))
            list.push({ text: I18n.tr("Move to Desktop %1", d.n), hint: d.n <= 9 ? "⌃⇧" + d.n : "", enabled: hasApp, action: () => Hypr.moveTo(active, d.id) })
        list.push({ text: I18n.tr("Move to New Desktop"), enabled: hasApp, action: () => Hypr.moveToNewDesktop(active) })
        return list
    }

    function helpMenu() {
        return [
            { text: I18n.tr("Search"), hint: I18n.tr("⌘Space"), action: () => Hypr.sh(Theme.ipc + "spotlight toggle") },
            { text: I18n.tr("Keyboard Shortcuts"), action: () => Quickshell.execDetached(["osprey-settings", "keyboard"]) },
            { text: I18n.tr("Welcome Tour"), action: () => Quickshell.execDetached(["osprey-welcome"]) },
            { sep: true },
            { text: I18n.tr("Report a Problem…"), action: () => Quickshell.execDetached(["osprey-report"]) },
        ]
    }
}
