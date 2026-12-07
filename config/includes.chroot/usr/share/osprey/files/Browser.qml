import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Widgets
import "ui"

// One Files window, laid out like the Mac's Finder: a floating glass sidebar (window buttons, Favourites,
// Locations), a toolbar (back/forward, the folder's name, Icons/List/Columns, the ⋯ menu, search), the folder,
// and at the bottom the path bar and "N items, X available", with copy/move progress above them.
// `app` is shell.qml (the helper, clipboard, jobs, formatting).
FloatingWindow {
    id: win
    required property var modelData        // window id
    property var app
    readonly property var start: app.starts[modelData] ?? ({})

    visible: true
    title: results !== null ? "Searching “" + query + "”" : app.label(path)
    implicitWidth: 1040
    implicitHeight: 660
    minimumSize: Qt.size(680, 420)
    color: Theme.window
    onVisibleChanged: if (!visible) { app.call("watch", { win: modelData, path: "" }); app.closed(modelData) }

    // ------------------------------------------------------------ preferences (settings.json "files")
    readonly property var prefs: Theme.prefs.files ?? ({})
    readonly property string viewMode: prefs.view ?? "grid"           // grid | list | columns
    // Search results always show as a list, as in the Finder.
    readonly property string view: results !== null && viewMode === "columns" ? "list" : viewMode
    readonly property bool showHidden: !!prefs.hidden
    readonly property string sortBy: prefs.sort ?? "name"
    readonly property bool sortDesc: !!prefs.desc
    onShowHiddenChanged: reload()
    onSortByChanged: reload()
    onSortDescChanged: reload()
    function setPref(k, v) { Theme.setIn("files", k, v) }
    function sortOn(k) { if (sortBy === k) setPref("desc", !sortDesc); else { setPref("sort", k); setPref("desc", false) } }

    // ------------------------------------------------------------ state
    property string path: ""
    property var back: []
    property var fwd: []
    property var entries: []
    property var results: null              // search results (null: not searching)
    property string query: ""
    property var sel: ({})                  // path -> true
    property int cur: -1                    // keyboard position in `shown`
    property int anchor: -1                 // where a Shift-selection starts
    property string renaming: ""            // path being renamed
    property real free: 0
    property var git: null                  // {branch, changed} when this folder is in a Git repository
    property bool writable: true
    property string notice: ""
    property var pendingSelect: []
    property bool pickFirst: false          // select the first item once the folder is listed (→ in Columns)
    property string pendingRename: ""
    property var dragging: ({})
    property bool goingTo: false            // the Go to Folder sheet (⇧⌘G)
    property bool connecting: false         // the Connect to Server sheet (⌘K)
    // Tabs (⌘T): each remembers its folder and its back/forward history; the open tab's live state is
    // path/back/fwd above, copied into `tabs` when you switch away. The tab bar shows from two tabs on.
    property var tabs: [{}]
    property int tab: 0
    readonly property bool inTrash: path === app.trash
    readonly property var shown: results ?? entries
    readonly property var selected: shown.filter(e => sel[e.path])
    readonly property var flick: view === "list" ? list : view === "columns" ? lastColumn : grid
    readonly property int cols: Math.max(1, Math.floor(grid.width / grid.cellWidth))

    Component.onCompleted: {
        pendingSelect = start.select ?? []
        go(start.path || app.home, false)
    }
    Connections {
        target: win.app
        function onChanged(p) { if (p === win.path) refresh.restart() }
    }
    Timer { id: refresh; interval: 250; onTriggered: win.reload() }
    Timer { id: noticeTimer; interval: 7000; onTriggered: win.notice = "" }
    onNoticeChanged: if (notice) noticeTimer.restart()

    // ------------------------------------------------------------ navigation
    function go(p, push) {
        if (push !== false && path && p !== path) { back = back.concat([path]); fwd = [] }
        path = p
        results = null; query = ""; searchInput.text = ""
        sel = ({}); cur = -1; anchor = -1; renaming = ""; goingTo = false
        entries = []
        reload()
        app.call("watch", { win: modelData, path: p })
        pane.forceActiveFocus()
    }
    function goBack() {
        if (!back.length) return
        fwd = [path].concat(fwd)
        const p = back[back.length - 1]
        back = back.slice(0, -1)
        pendingSelect = [fwd[0]]
        go(p, false)
    }
    function goForward() {
        if (!fwd.length) return
        back = back.concat([path])
        const p = fwd[0]
        fwd = fwd.slice(1)
        go(p, false)
    }
    // ------------------------------------------------------------ tabs
    function keepTab() { const t = tabs.slice(); t[tab] = { path: path, back: back, fwd: fwd }; tabs = t }
    function newTab(p) {
        keepTab()
        tabs = tabs.concat([{ path: p, back: [], fwd: [] }])
        showTab(tabs.length - 1)
    }
    function showTab(i) {
        if (i < 0 || i >= tabs.length) return
        if (i !== tab) keepTab()
        tab = i
        const t = tabs[i]
        back = t.back; fwd = t.fwd
        go(t.path, false)
    }
    function switchTab(by) { if (tabs.length > 1) showTab((tab + by + tabs.length) % tabs.length) }
    function closeTab(i) {
        if (tabs.length <= 1) { win.visible = false; return }
        tabs = tabs.filter((_, j) => j !== i)
        if (i < tab) tab--
        else if (i === tab) { tab = Math.min(tab, tabs.length - 1); const t = tabs[tab]; back = t.back; fwd = t.fwd; go(t.path, false) }
    }
    function goUp() {
        if (inTrash || path === "/") return
        pendingSelect = [path]
        go(app.parentOf(path))
    }
    // Open folder DIR with ITEM selected (a click in an earlier column).
    function reveal(dir, item) {
        pendingSelect = [item]
        if (dir === path) selectPaths([item], true)
        else go(dir)
    }
    function reload() {
        if (!path) return
        const p = path
        app.call("list", { path: p, hidden: showHidden, sort: sortBy, desc: sortDesc }, r => {
            if (p !== win.path) return
            if (r.error) {
                if (r.missing && p !== app.home) return go(app.parentOf(p), false)     // it was deleted or unmounted
                notice = r.error
                return
            }
            entries = r.entries; free = r.free; writable = r.writable; git = r.git ?? null
            const want = pendingSelect.length ? pendingSelect : Object.keys(sel)
            const scroll = pendingSelect.length > 0
            pendingSelect = []
            if (pickFirst && entries.length) { pickFirst = false; return only(0) }
            pickFirst = false
            selectPaths(want, scroll)
            if (pendingRename && entries.some(e => e.path === pendingRename)) {
                selectPaths([pendingRename], true)
                renaming = pendingRename
            }
            pendingRename = ""
        })
    }
    function runSearch(q) {
        query = q
        if (!q) { results = null; return }
        searchTimer.restart()
    }
    Timer {
        id: searchTimer
        interval: 250
        onTriggered: {
            const q = win.query
            win.app.call("search", { path: win.path, query: q }, r => {
                if (q === win.query && q) { win.results = r.entries ?? []; win.sel = ({}); win.cur = -1 }
            })
        }
    }

    // ------------------------------------------------------------ selection
    function selectPaths(paths, scroll) {
        const s = {}
        let first = -1
        shown.forEach((e, i) => { if (paths.includes(e.path)) { s[e.path] = true; if (first < 0) first = i } })
        sel = s
        if (first >= 0) { cur = first; anchor = first; if (scroll) flick.positionViewAtIndex(first, GridView.Contain) }
        else if (cur >= shown.length) cur = -1
    }
    function only(i) { sel = { [shown[i].path]: true }; cur = i; anchor = i }
    function range(a, b) {
        const s = {}
        for (let k = Math.min(a, b); k <= Math.max(a, b); k++) s[shown[k].path] = true
        sel = s; cur = b
    }
    function toggle(i) {
        const s = Object.assign({}, sel), p = shown[i].path
        if (s[p]) delete s[p]; else s[p] = true
        sel = s; cur = i; anchor = i
    }
    // Mouse down on item I: a click on an unselected item selects it (keeping the others with Ctrl/Shift).
    function pressed(i, mods) {
        if (renaming && renaming !== shown[i].path) renaming = ""
        if (mods & Qt.ShiftModifier && anchor >= 0) range(anchor, i)
        else if (mods & Qt.ControlModifier) toggle(i)
        else if (!sel[shown[i].path]) only(i)
        pane.forceActiveFocus()
    }
    // Mouse up without a drag: a plain click leaves just that item selected.
    function clicked(i, mods) { if (!(mods & (Qt.ShiftModifier | Qt.ControlModifier))) only(i) }
    function moveCur(d, extend) {
        if (!shown.length) return
        const i = cur < 0 ? (d > 0 ? 0 : shown.length - 1) : Math.max(0, Math.min(shown.length - 1, cur + d))
        if (extend && anchor >= 0) range(anchor, i); else only(i)
        flick.positionViewAtIndex(i, GridView.Contain)
    }
    property string typed: ""
    Timer { id: typeTimer; interval: 900; onTriggered: win.typed = "" }
    function typeAhead(t) {
        typed += t.toLowerCase()
        typeTimer.restart()
        const i = shown.findIndex(e => e.name.toLowerCase().startsWith(typed))
        if (i >= 0) { only(i); flick.positionViewAtIndex(i, GridView.Contain) }
    }

    // ------------------------------------------------------------ actions
    function isArchive(e) { return !e.dir && /\.(zip|tar|tgz|tbz2|txz|tar\.(gz|bz2|xz))$/i.test(e.name) }
    function paths(list) { return (list ?? selected).map(e => e.path) }
    function openEntry(e, appId) {
        if (inTrash) { notice = "Put “" + e.name + "” back to open it."; return }
        if (e.dir) go(e.path)
        else app.call("open", { path: e.path, app: appId || "" }, r => { if (r.error) win.notice = r.error })
    }
    function openSelection() {
        const s = selected
        if (s.length === 1) return openEntry(s[0])
        for (const e of s) e.dir ? app.openWindow(e.path) : openEntry(e)
    }
    function startRename() { if (selected.length === 1 && writable && !inTrash) renaming = selected[0].path }
    function rename(e, name) {
        app.call("rename", { path: e.path, name: name }, r => {
            win.renaming = ""
            if (r.error) win.notice = r.error
            else { win.pendingSelect = [r.path]; win.reload() }
            pane.forceActiveFocus()
        })
    }
    function newFolder() {
        if (!writable || inTrash || results !== null) return
        app.call("mkdir", { path: path }, r => {
            if (r.error) win.notice = r.error
            else { win.pendingRename = r.path; win.reload() }
        })
    }
    function trashSelection() {
        if (!selected.length) return
        if (inTrash) return deleteSelection()
        const ps = paths()
        app.call("trash", { paths: ps }, r => {
            if (r.error) return win.notice = r.error
            if (r.failed.length) win.notice = "“" + app.label(r.failed[0]) + "” couldn't be moved to the Trash."
            if (r.unsupported.length)
                ask("Delete " + quoted(r.unsupported) + " immediately?",
                    "This disk has no Trash, so it can't be put there. You can't undo this.", "Delete",
                    () => remove(r.unsupported))
            win.reload()
        })
    }
    function deleteSelection() {
        if (!selected.length) return
        const ps = paths()
        ask("Delete " + quoted(ps) + " immediately?", "You can't undo this.", "Delete", () => remove(ps))
    }
    function remove(ps) { app.call("delete", { paths: ps }, r => { if (r.error) win.notice = r.error; win.reload() }) }
    function quoted(ps) { return ps.length === 1 ? "“" + app.label(ps[0]) + "”" : ps.length + " items" }
    function putBack() {
        app.call("restore", { items: selected.map(e => ({ real: e.real, orig: e.orig })) }, r => {
            if (r.error) win.notice = r.error
            win.reload()
        })
    }
    function emptyTrash() {
        ask("Empty the Trash?", "Everything in the Trash will be deleted for good. You can't undo this.", "Empty Trash",
            () => app.call("empty", {}, r => { if (r.error) win.notice = r.error; win.reload() }))
    }
    function copy(isCut) { if (selected.length && !inTrash) app.copyFiles(paths(), isCut) }
    function paste() {
        if (!writable || inTrash) return
        app.paste(path, m => { if (!m.error && m.paths.length) { win.pendingSelect = m.paths; win.reload() } })
    }
    function compress() {
        app.startJob("compress", { paths: paths() }, m => { if (!m.error) { win.pendingSelect = m.paths; win.reload() } })
    }
    function extract(e) {
        app.startJob("extract", { path: e.path }, m => { if (!m.error) { win.pendingSelect = m.paths; win.reload() } })
    }
    function quickLook() {
        const e = cur >= 0 ? shown[cur] : selected[0]
        if (e && !inTrash) app.call("preview", { path: e.path }, r => { if (r.error) win.notice = r.error })
    }
    function terminal(dir) { Quickshell.execDetached(["osprey-terminal", "--dir", dir]) }
    function dropped(drop, dest) {
        const ps = (drop.urls ?? []).map(u => String(u)).filter(u => u.startsWith("file://"))
                                    .map(u => decodeURIComponent(u.replace(/^file:\/\/[^/]*/, "")))
        if (!ps.length) return
        if (dest === app.trash) {
            drop.accept(Qt.MoveAction)
            return app.call("trash", { paths: ps }, r => { if (r.unsupported?.length) win.notice = "That disk has no Trash." })
        }
        const copying = drop.proposedAction === Qt.CopyAction
        drop.accept(copying ? Qt.CopyAction : Qt.MoveAction)
        app.transfer(ps, dest, copying ? false : null, m => {
            if (!m.error && dest === win.path) { win.pendingSelect = m.paths; win.reload() }
        })
    }
    function startDrag() {
        if (inTrash || !selected.length) return
        const d = {}
        for (const e of selected) d[e.path] = true
        dragging = d
        dragger.uris = selected.map(e => app.fileUrl(e.path)).join("\r\n") + "\r\n"
        dragger.Drag.active = true
    }
    Item {
        id: dragger
        property string uris
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
        Drag.proposedAction: Qt.MoveAction
        Drag.mimeData: ({ "text/uri-list": uris })
        Drag.onDragFinished: { Drag.active = false; win.dragging = ({}) }
    }

    // ------------------------------------------------------------ menus
    property var openWith: []
    function itemMenu(px, py) {
        const s = selected, one = s.length === 1 ? s[0] : null
        if (inTrash) return menu.show(px, py, [
            { text: I18n.tr("Put Back"), run: putBack },
            { text: I18n.tr("Delete Immediately…"), run: deleteSelection },
            "-",
            { text: I18n.tr("Empty Trash…"), run: emptyTrash },
        ])
        const show = () => menu.show(px, py, [
            { text: I18n.tr("Open"), key: "↵", run: openSelection },
            { text: I18n.tr("Open With"), visible: !!one && !one.dir && openWith.length > 0,
              sub: openWith.map((a, i) => ({ text: a.name + (i === 0 ? " (default)" : ""), run: () => openEntry(one, a.id) })) },
            { text: I18n.tr("Open in New Tab"), key: "Ctrl+T", visible: !!one && one.dir, run: () => newTab(one.path) },
            { text: I18n.tr("Open in New Window"), visible: !!one && one.dir, run: () => app.openWindow(one.path) },
            { text: I18n.tr("Show in Enclosing Folder"), visible: results !== null && !!one, run: () => reveal(app.parentOf(one.path), one.path) },
            "-",
            { text: I18n.tr("Move to Trash"), key: "Delete", run: trashSelection, visible: writable || results !== null },
            "-",
            { text: I18n.tr("Get Info"), key: "Ctrl+I", run: () => showInfo(one ?? s[0]) },
            { text: I18n.tr("Rename…"), key: "F2", visible: !!one && writable, run: startRename },
            { text: I18n.tr("Preview"), key: "Space", visible: !!one, run: quickLook },
            { text: one ? "Compress “" + one.name + "”" : "Compress " + s.length + " Items", visible: writable, run: compress },
            { text: I18n.tr("Extract Here"), visible: !!one && isArchive(one) && writable, run: () => extract(one) },
            "-",
            { text: I18n.tr("Copy"), key: "Ctrl+C", run: () => copy(false) },
            { text: I18n.tr("Cut"), key: "Ctrl+X", visible: writable, run: () => copy(true) },
            { text: I18n.tr("Copy Path"), run: () => app.call("clipset", { text: paths().join("\n") }) },
            "-",
            { text: I18n.tr("Set as Desktop Picture"), visible: !!one && one.image,
              run: () => Quickshell.execDetached(["osprey-settings", "set", "wallpaper", JSON.stringify(one.path)]) },
            { text: I18n.tr("Open in Terminal"), visible: !!one && one.dir, run: () => terminal(one.path) },
        ])
        if (one && !one.dir) app.call("apps", { path: one.path }, r => { win.openWith = r.apps ?? []; show() })
        else show()
    }
    function backgroundMenu(px, py) {
        if (inTrash) return menu.show(px, py, [{ text: I18n.tr("Empty Trash…"), run: emptyTrash, enabled: shown.length > 0 }])
        const sorts = [["name", "Name"], ["date", "Date Modified"], ["size", "Size"], ["kind", "Kind"]]
        menu.show(px, py, [
            { text: I18n.tr("New Folder"), key: "Shift+Ctrl+N", visible: writable && results === null, run: newFolder },
            { text: I18n.tr("Paste"), key: "Ctrl+V", visible: writable && results === null, run: paste },
            "-",
            { text: I18n.tr("as Icons"), key: "Ctrl+1", checked: viewMode === "grid", run: () => setPref("view", "grid") },
            { text: I18n.tr("as List"), key: "Ctrl+2", checked: viewMode === "list", run: () => setPref("view", "list") },
            { text: I18n.tr("as Columns"), key: "Ctrl+3", checked: viewMode === "columns", run: () => setPref("view", "columns") },
            { text: I18n.tr("Sort By"), sub: sorts.map(s => ({ text: s[1], checked: sortBy === s[0], run: () => setPref("sort", s[0]) }))
                                     .concat(["-", { text: I18n.tr("Descending"), checked: sortDesc, run: () => setPref("desc", !sortDesc) }]) },
            { text: I18n.tr("Show Hidden Files"), key: "Ctrl+H", checked: showHidden, run: () => setPref("hidden", !showHidden) },
            "-",
            { text: I18n.tr("Go to Folder…"), key: "Shift+Ctrl+G", run: () => goingTo = true },
            { text: I18n.tr("Connect to Server…"), key: "Ctrl+K", run: () => connecting = true },
            { text: I18n.tr("New Tab"), key: "Ctrl+T", run: () => newTab(inTrash ? app.home : path) },
            { text: I18n.tr("Open in Terminal"), visible: results === null, run: () => terminal(path) },
            { text: I18n.tr("Get Info"), visible: results === null, run: () => showInfo(null) },
        ])
    }

    // ------------------------------------------------------------ keyboard
    function key(e) {
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier, alt = e.modifiers & Qt.AltModifier
        const k = e.key, plain = !ctrl && !alt
        const one = selected.length === 1 ? selected[0] : null
        let done = true
        if (k === Qt.Key_Escape) { if (results !== null) { searchInput.text = "" } else { sel = ({}); cur = -1 } }
        else if (ctrl && (k === Qt.Key_Home) || alt && k === Qt.Key_Up) goUp()
        else if (ctrl && (k === Qt.Key_End || k === Qt.Key_Down || k === Qt.Key_O)) openSelection()
        else if (alt && k === Qt.Key_Left || k === Qt.Key_Back) goBack()
        else if (alt && k === Qt.Key_Right || k === Qt.Key_Forward) goForward()
        // Columns: ← back to the enclosing folder, → into the selected one
        else if (plain && k === Qt.Key_Left && view === "columns") goUp()
        else if (plain && k === Qt.Key_Right && view === "columns") { if (one && one.dir) { pickFirst = true; go(one.path) } }
        else if (plain && (k === Qt.Key_Left || k === Qt.Key_Right) && view === "grid") moveCur(k === Qt.Key_Left ? -1 : 1, shift)
        else if (plain && (k === Qt.Key_Up || k === Qt.Key_Down)) moveCur((k === Qt.Key_Up ? -1 : 1) * (view === "grid" ? cols : 1), shift)
        else if (!ctrl && k === Qt.Key_Home) moveCur(-shown.length, shift)
        else if (!ctrl && k === Qt.Key_End) moveCur(shown.length, shift)
        else if (k === Qt.Key_Return || k === Qt.Key_Enter) openSelection()
        else if (k === Qt.Key_F2) startRename()
        else if (k === Qt.Key_Delete) shift ? deleteSelection() : trashSelection()
        else if (k === Qt.Key_Backspace && !ctrl) goBack()
        else if (k === Qt.Key_Space && !ctrl) quickLook()
        else if (k === Qt.Key_F5 || ctrl && k === Qt.Key_R) reload()
        else if (ctrl && shift && k === Qt.Key_N) newFolder()
        else if (ctrl && shift && k === Qt.Key_G) goingTo = true
        else if (ctrl && shift && k === Qt.Key_H) go(app.home)
        else if (ctrl && shift && k === Qt.Key_D) goPlace("Desktop")
        else if (ctrl && shift && k === Qt.Key_O) goPlace("Documents")
        else if (ctrl && shift && k === Qt.Key_L) goPlace("Downloads")
        else if (ctrl && (k === Qt.Key_H || k === Qt.Key_Period || k === Qt.Key_Greater)) setPref("hidden", !showHidden)
        else if (ctrl && k === Qt.Key_N) app.openWindow(inTrash ? app.home : path)
        else if (ctrl && k === Qt.Key_T) newTab(one && one.dir ? one.path : inTrash ? app.home : path)
        else if (ctrl && k === Qt.Key_W) closeTab(tab)
        else if (ctrl && (k === Qt.Key_Tab || k === Qt.Key_Backtab)) switchTab(shift || k === Qt.Key_Backtab ? -1 : 1)
        else if (ctrl && k === Qt.Key_K) connecting = true
        else if (ctrl && k === Qt.Key_A) { const s = {}; for (const x of shown) s[x.path] = true; sel = s }
        else if (ctrl && k === Qt.Key_C) copy(false)
        else if (ctrl && k === Qt.Key_X) copy(true)
        else if (ctrl && k === Qt.Key_V) paste()
        else if (ctrl && k === Qt.Key_1) setPref("view", "grid")
        else if (ctrl && k === Qt.Key_2) setPref("view", "list")
        else if (ctrl && k === Qt.Key_3) setPref("view", "columns")
        else if (ctrl && k === Qt.Key_F) searchInput.forceActiveFocus()
        else if (ctrl && k === Qt.Key_L) goingTo = true
        else if (ctrl && k === Qt.Key_I) showInfo(selected[0] ?? null)
        else if (plain && e.text.length === 1 && e.text > " ") typeAhead(e.text)
        else done = false
        e.accepted = done
    }
    function goPlace(name) {
        const f = app.places.favourites.find(x => x.name === name)
        if (f) go(f.path)
    }

    // ------------------------------------------------------------ dialogs
    property var asking: null               // { title, text, ok, run }
    function ask(title, text, ok, run) { asking = { title: title, text: text, ok: ok, run: run } }
    property var info: null                 // the item Get Info shows (null: this folder)
    property string infoSize: ""
    function showInfo(e) {
        const x = e ?? { name: app.label(path), path: path, dir: true, kind: "Folder", mtime: 0 }
        info = x
        infoSize = x.dir ? "Calculating…" : app.size(x.size)
        if (x.dir && !inTrash) app.call("size", { path: x.path }, r => {
            if (win.info === x) win.infoSize = r.error ? "—" : app.size(r.size) + " for " + app.items(r.items)
        })
    }

    // ============================================================ layout
    TitleDrag {}       // under the toolbar and the sidebar's top, which take no clicks of their own

    // ------------------------------------------------------------ sidebar: a floating glass panel
    Rectangle {
        id: sidebar
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 8 }
        width: 200
        radius: Theme.r(14)
        color: Theme.sidebar
        border.color: Theme.stroke
        Rectangle {           // the hairline of light along the top edge, as on Osprey's other glass panels
            anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: parent.radius; rightMargin: parent.radius; topMargin: 1 }
            height: 1
            color: Theme.a("white", Theme.dark ? 0.08 : 0.6)
        }

        WindowDots { window: win; x: 14; y: 14 }
        property var collapsed: ({})        // section name -> true while hidden

        Flickable {
            anchors { fill: parent; topMargin: 40; bottomMargin: 8 }
            contentHeight: side.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ColumnLayout {
                id: side
                width: parent.width - 16
                x: 8
                spacing: 1
                Repeater {
                    model: {
                        const c = sidebar.collapsed, out = [{ head: "Favourites" }]
                        if (!c.Favourites) for (const f of win.app.places.favourites) out.push(f)
                        out.push({ head: "Locations" })
                        if (!c.Locations) {
                            out.push({ name: "Computer", path: "/", icon: "drive-harddisk-system-symbolic" })
                            for (const v of win.app.places.volumes) out.push(v)
                            out.push({ name: "Trash", path: win.app.trash, icon: win.app.places.trash ? "user-trash-full-symbolic" : "user-trash-symbolic" })
                        }
                        return out
                    }
                    delegate: Item {
                        id: place
                        required property var modelData
                        readonly property bool head: !!modelData.head
                        readonly property bool on: !head && !!modelData.path && win.path === modelData.path && win.results === null
                        Layout.fillWidth: true
                        implicitHeight: head ? 30 : 28

                        // section header: click to hide or show the section (the chevron shows on hover)
                        Text {
                            visible: place.head
                            anchors { left: parent.left; leftMargin: 8; bottom: parent.bottom; bottomMargin: 6 }
                            text: place.modelData.head ?? ""
                            color: Theme.textDim
                            font { family: Theme.font; pixelSize: Theme.t(11); weight: Font.DemiBold }
                        }
                        Text {
                            visible: place.head && placeMouse.containsMouse
                            anchors { right: parent.right; rightMargin: 8; bottom: parent.bottom; bottomMargin: 5 }
                            text: sidebar.collapsed[place.modelData.head] ? "›" : "⌄"
                            color: Theme.textDim
                            font { family: Theme.font; pixelSize: Theme.t(13) }
                        }

                        Rectangle {
                            visible: !place.head
                            anchors.fill: parent
                            radius: Theme.r(7)
                            color: drop.containsDrag ? Theme.a(Theme.accent, 0.25)
                                 : place.on ? Theme.a(Theme.text, Theme.dark ? 0.13 : 0.09)
                                 : placeMouse.containsMouse ? Theme.a(Theme.text, 0.05) : "transparent"
                        }
                        RowLayout {
                            visible: !place.head
                            anchors { fill: parent; leftMargin: 8; rightMargin: 6 }
                            spacing: 8
                            Icon { implicitSize: 16; name: place.modelData.icon ?? "folder-symbolic"; color: Theme.accent }
                            Text {
                                Layout.fillWidth: true
                                text: place.modelData.name ?? ""
                                color: Theme.text
                                elide: Text.ElideRight
                                font { family: Theme.font; pixelSize: Theme.t(13) }
                            }
                        }
                        MouseArea {
                            id: placeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                const p = place.modelData
                                if (p.head) {
                                    const c = Object.assign({}, sidebar.collapsed)
                                    c[p.head] = !c[p.head]
                                    return sidebar.collapsed = c
                                }
                                if (p.path) return win.go(p.path)
                                win.app.call("mount", { id: p.id }, r => r.error ? win.notice = r.error : win.go(r.path))
                            }
                        }
                        Rectangle {        // eject
                            visible: !!place.modelData.eject
                            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                            width: 20; height: 20; radius: 10
                            color: ejectMouse.containsMouse ? Theme.track : "transparent"
                            Icon { anchors.centerIn: parent; implicitSize: 14; name: "media-eject-symbolic"; color: Theme.textDim }
                            MouseArea {
                                id: ejectMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    const v = place.modelData
                                    if (win.app.inside(win.path, v.path)) win.go(win.app.home)
                                    win.app.call("eject", { path: v.path }, r => { if (r.error) win.notice = r.error })
                                }
                            }
                        }
                        DropArea {
                            id: drop
                            anchors.fill: parent
                            enabled: !place.head && !!place.modelData.path && place.modelData.path !== "/"
                            keys: ["text/uri-list"]
                            onDropped: d => win.dropped(d, place.modelData.path)
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ main
    ColumnLayout {
        anchors { left: sidebar.right; leftMargin: 6; right: parent.right; top: parent.top; bottom: parent.bottom }
        spacing: 0

        // ---- toolbar: ‹ › Folder name ··· [Icons|List|Columns] (⋯) (search)
        Item {
            Layout.fillWidth: true
            implicitHeight: 52
            RowLayout {
                anchors { fill: parent; leftMargin: 10; rightMargin: 12 }
                spacing: 10
                Capsule {
                    IconButton { icon: "go-previous-symbolic"; enabled: win.back.length > 0; onClicked: win.goBack() }
                    IconButton { icon: "go-next-symbolic"; enabled: win.fwd.length > 0; onClicked: win.goForward() }
                }
                Text {
                    Layout.fillWidth: true
                    text: win.title
                    color: Theme.text
                    elide: Text.ElideMiddle
                    font { family: Theme.font; pixelSize: Theme.t(15); weight: Font.Bold }
                }
                Capsule {
                    Repeater {
                        model: [["grid", "view-grid-symbolic"], ["list", "view-list-symbolic"], ["columns", "view-column-symbolic"]]
                        delegate: IconButton {
                            required property var modelData
                            icon: modelData[1]
                            on: win.viewMode === modelData[0]
                            onClicked: win.setPref("view", modelData[0])
                        }
                    }
                }
                Capsule {
                    IconButton {
                        id: more
                        icon: "view-more-horizontal-symbolic"
                        onClicked: { const p = more.mapToItem(win.contentItem, 0, more.height + 4); win.backgroundMenu(p.x, p.y) }
                    }
                }
                // search: a magnifier that opens into a field (⌘F); looks in this folder and everything in it
                Rectangle {
                    id: searchBox
                    readonly property bool open: searchInput.activeFocus || searchInput.text !== ""
                    visible: !win.inTrash
                    Layout.preferredWidth: open ? 200 : 32
                    implicitHeight: 30
                    radius: Theme.hud ? 0 : 15
                    color: open ? Theme.field : Theme.a(Theme.text, Theme.dark ? 0.07 : 0.05)
                    border.color: searchInput.activeFocus ? Theme.accent : Theme.hud ? Theme.stroke : Theme.a(Theme.text, 0.06)
                    Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.prefs.reduceMotion ? 0 : 160; easing.type: Easing.OutCubic } }
                    Icon { x: 9; anchors.verticalCenter: parent.verticalCenter; implicitSize: 14; name: "edit-find-symbolic"; color: searchBox.open ? Theme.textDim : Theme.text }
                    MouseArea { anchors.fill: parent; visible: !searchBox.open; onClicked: searchInput.forceActiveFocus() }
                    TextInput {
                        id: searchInput
                        anchors { fill: parent; leftMargin: 30; rightMargin: 10 }
                        visible: searchBox.open
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        selectionColor: Theme.accent
                        selectByMouse: true
                        clip: true
                        font { family: Theme.font; pixelSize: Theme.t(12) }
                        onTextChanged: win.runSearch(text.trim())
                        Keys.onEscapePressed: { text = ""; pane.forceActiveFocus() }
                        Keys.onDownPressed: { pane.forceActiveFocus(); win.moveCur(1, false) }
                        Keys.onReturnPressed: { pane.forceActiveFocus(); if (win.shown.length) win.only(0) }
                        Text {
                            visible: !searchInput.text
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.tr("Search")
                            color: Theme.textDim
                            font: searchInput.font
                        }
                    }
                }
            }
        }

        // ---- tabs (from two on): equal widths, × on the one you point at, + for another
        RowLayout {
            visible: win.tabs.length > 1
            Layout.fillWidth: true
            Layout.rightMargin: 12
            Layout.bottomMargin: 6
            spacing: 4
            Repeater {
                model: win.tabs.length
                delegate: Rectangle {
                    id: tabItem
                    required property int index
                    readonly property bool on: index === win.tab
                    readonly property string where: on ? win.path : (win.tabs[index].path ?? "")
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 28
                    radius: Theme.r(7)
                    color: on ? Theme.a(Theme.text, Theme.dark ? 0.12 : 0.08) : tabHover.hovered ? Theme.hover : "transparent"
                    border.color: on ? Theme.stroke : "transparent"
                    HoverHandler { id: tabHover }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: m => m.button === Qt.MiddleButton ? win.closeTab(tabItem.index) : win.showTab(tabItem.index)
                    }
                    Text {
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 26; rightMargin: 26 }
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideMiddle
                        text: win.app.label(tabItem.where)
                        color: tabItem.on ? Theme.text : Theme.textDim
                        font { family: Theme.font; pixelSize: Theme.t(12); weight: tabItem.on ? Font.DemiBold : Font.Normal }
                    }
                    Text {
                        visible: tabHover.hovered
                        anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
                        text: "×"
                        color: Theme.textDim
                        font { family: Theme.font; pixelSize: Theme.t(15) }
                        MouseArea { anchors { fill: parent; margins: -5 } onClicked: win.closeTab(tabItem.index) }
                    }
                }
            }
            IconButton { icon: "list-add-symbolic"; onClicked: win.newTab(win.inTrash ? win.app.home : win.path) }
        }

        // ---- Trash: what it is, and Empty
        Rectangle {
            visible: win.inTrash
            Layout.fillWidth: true
            implicitHeight: 38
            radius: Theme.r(9)
            color: Theme.a(Theme.text, 0.04)
            RowLayout {
                anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("Items stay in the Trash, ready to put back, until you empty it.")
                    color: Theme.textDim
                    elide: Text.ElideRight
                    font { family: Theme.font; pixelSize: Theme.t(12) }
                }
                Button { text: I18n.tr("Empty"); enabled: win.shown.length > 0; onClicked: win.emptyTrash() }
            }
        }

        // ---- list columns
        Item {
            visible: win.view === "list"
            Layout.fillWidth: true
            implicitHeight: 28
            RowLayout {
                anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
                spacing: 0
                Repeater {
                    model: [["name", "Name", -1], ["date", win.inTrash ? "Date Deleted" : "Date Modified", 180], ["size", "Size", 90], ["kind", "Kind", 150]]
                    delegate: Item {
                        id: colHead
                        required property var modelData
                        readonly property bool on: win.sortBy === modelData[0]
                        Layout.fillWidth: modelData[2] < 0
                        Layout.preferredWidth: modelData[2] < 0 ? 100 : modelData[2]
                        implicitHeight: 28
                        Rectangle { visible: colHead.modelData[0] !== "name"; width: 1; height: 14; anchors.verticalCenter: parent.verticalCenter; color: Theme.stroke }
                        Text {
                            id: colLabel
                            anchors { left: parent.left; leftMargin: colHead.modelData[0] === "name" ? 26 : 8; verticalCenter: parent.verticalCenter }
                            text: colHead.modelData[1]
                            color: colHead.on ? Theme.text : Theme.textDim
                            font { family: Theme.font; pixelSize: Theme.t(11); weight: colHead.on ? Font.DemiBold : Font.Normal }
                        }
                        Text {
                            visible: colHead.on
                            anchors { left: colLabel.right; leftMargin: 5; verticalCenter: parent.verticalCenter }
                            text: win.sortDesc ? "⌄" : "⌃"
                            color: Theme.textDim
                            font { family: Theme.font; pixelSize: Theme.t(11) }
                        }
                        MouseArea { anchors.fill: parent; onClicked: win.sortOn(colHead.modelData[0]) }
                    }
                }
            }
            Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Theme.stroke }
        }

        // ---- the folder
        FocusScope {
            id: pane
            Layout.fillWidth: true
            Layout.fillHeight: true
            focus: true
            Keys.onPressed: e => win.key(e)

            // Icons and List: click empty space to deselect, drag it for a selection band, right-click for the folder menu.
            MouseArea {
                id: bg
                anchors.fill: parent
                visible: win.view !== "columns"
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.BackButton | Qt.ForwardButton
                property point from
                property var base: ({})
                property bool banding: false
                onPressed: m => {
                    pane.forceActiveFocus()
                    win.renaming = ""
                    if (m.button === Qt.BackButton) return win.goBack()
                    if (m.button === Qt.ForwardButton) return win.goForward()
                    if (!(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) { win.sel = ({}); win.cur = -1 }
                    if (m.button === Qt.RightButton) {
                        const p = mapToItem(win.contentItem, m.x, m.y)
                        return win.backgroundMenu(p.x, p.y)
                    }
                    base = win.sel
                    from = mapToItem(win.flick.contentItem, m.x, m.y)
                    band.x2 = from.x; band.y2 = from.y
                    banding = true
                }
                property point last                 // where the pointer is, for scrolling at the edges
                onPositionChanged: m => {
                    if (!banding) return
                    last = Qt.point(m.x, m.y)
                    bandTo(m.x, m.y)
                }
                // Dragging the band near the top or bottom edge scrolls, faster the further past it you go.
                Timer {
                    interval: 30
                    repeat: true
                    running: bg.banding && (bg.last.y < 30 || bg.last.y > bg.height - 30)
                    onTriggered: {
                        const f = win.flick, dy = bg.last.y < 30 ? bg.last.y - 30 : bg.last.y - (bg.height - 30)
                        const top = f.originY, bottom = Math.max(top, f.originY + f.contentHeight - f.height)
                        f.contentY = Math.max(top, Math.min(bottom, f.contentY + Math.max(-40, Math.min(40, dy / 2))))
                        bg.bandTo(bg.last.x, bg.last.y)
                    }
                }
                function bandTo(mx, my) {
                    const p = mapToItem(win.flick.contentItem, mx, my)
                    band.x2 = p.x; band.y2 = p.y
                    const x1 = Math.min(from.x, p.x), x2 = Math.max(from.x, p.x), y1 = Math.min(from.y, p.y), y2 = Math.max(from.y, p.y)
                    const s = Object.assign({}, base)
                    const icons = win.view === "grid", cw = grid.cellWidth, ch = grid.cellHeight
                    win.shown.forEach((e, i) => {
                        const ix = icons ? (i % win.cols) * cw + 14 : 0, iy = icons ? Math.floor(i / win.cols) * ch + 4 : i * list.row
                        const iw = icons ? cw - 28 : list.width, ih = icons ? ch - 8 : list.row
                        if (ix < x2 && ix + iw > x1 && iy < y2 && iy + ih > y1) s[e.path] = true
                    })
                    win.sel = s
                }
                onReleased: banding = false
                onWheel: w => win.scroll(win.flick, w)

                DropArea {
                    anchors.fill: parent
                    enabled: win.writable && !win.inTrash && win.results === null
                    keys: ["text/uri-list"]
                    onDropped: d => win.dropped(d, win.path)
                }

                // ---- icons
                GridView {
                    id: grid
                    visible: win.view === "grid"
                    anchors { fill: parent; leftMargin: 10; rightMargin: 18 }
                    topMargin: 8
                    bottomMargin: 12
                    clip: true
                    interactive: false
                    cellWidth: width / Math.max(1, Math.floor(width / 110))
                    cellHeight: 118
                    model: visible ? win.shown : []
                    ScrollBar.vertical: ScrollBar {}
                    delegate: Item {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property bool on: !!win.sel[modelData.path]
                        width: grid.cellWidth
                        height: grid.cellHeight
                        opacity: win.app.cut.includes(modelData.path) ? 0.5 : 1

                        Rectangle {
                            id: iconBox
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 4
                            width: 78; height: 72
                            radius: Theme.r(8)
                            color: tileDrop.containsDrag ? Theme.a(Theme.accent, 0.25) : tile.on ? Theme.a(Theme.text, Theme.dark ? 0.13 : 0.08) : "transparent"
                            Thumb { anchors.centerIn: parent; size: 64; entry: tile.modelData }
                        }
                        Rectangle {
                            visible: win.renaming !== tile.modelData.path
                            anchors { horizontalCenter: parent.horizontalCenter; top: iconBox.bottom; topMargin: 4 }
                            width: Math.min(tile.width - 8, name.contentWidth + 10)
                            height: name.contentHeight + 2
                            radius: Theme.r(4)
                            color: tile.on ? Theme.selected : "transparent"
                            border.color: tile.on ? Theme.selectedEdge : "transparent"
                            Text {
                                id: name
                                anchors.centerIn: parent
                                width: tile.width - 16
                                text: tile.modelData.name
                                color: tile.on ? Theme.selectedText : Theme.text
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                maximumLineCount: 2
                                elide: Text.ElideRight
                                font { family: Theme.font; pixelSize: Theme.t(12); italic: tile.modelData.link }
                            }
                        }
                        Loader {
                            active: win.renaming === tile.modelData.path
                            anchors { horizontalCenter: parent.horizontalCenter; top: iconBox.bottom; topMargin: 3 }
                            width: tile.width - 8
                            sourceComponent: RenameBox { entry: tile.modelData; center: true }
                        }
                        ItemMouse { anchors.fill: parent; index: tile.index; entry: tile.modelData }
                        DropArea {
                            id: tileDrop
                            anchors.fill: parent
                            enabled: tile.modelData.dir && !win.inTrash && !win.dragging[tile.modelData.path]
                            keys: ["text/uri-list"]
                            onDropped: d => win.dropped(d, tile.modelData.path)
                        }
                    }
                }

                // ---- list: stripes edge to edge, selection inset with round corners
                ListView {
                    id: list
                    readonly property int row: 26
                    visible: win.view === "list"
                    anchors.fill: parent
                    clip: true
                    interactive: false
                    bottomMargin: 6
                    model: visible ? win.shown : []
                    ScrollBar.vertical: ScrollBar {}
                    delegate: Item {
                        id: rowItem
                        required property var modelData
                        required property int index
                        readonly property bool on: !!win.sel[modelData.path]
                        width: list.width
                        height: list.row
                        opacity: win.app.cut.includes(modelData.path) ? 0.5 : 1
                        Rectangle { anchors.fill: parent; color: rowItem.index % 2 ? Theme.a(Theme.text, Theme.dark ? 0.035 : 0.03) : "transparent" }
                        Rectangle {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                            radius: Theme.r(6)
                            color: rowDrop.containsDrag ? Theme.a(Theme.accent, 0.25) : rowItem.on ? Theme.selected : "transparent"
                            border.color: rowItem.on ? Theme.selectedEdge : "transparent"
                        }
                        RowLayout {
                            anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
                            spacing: 0
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 100
                                implicitHeight: list.row
                                Thumb { x: 2; anchors.verticalCenter: parent.verticalCenter; size: 18; entry: rowItem.modelData }
                                Text {
                                    visible: win.renaming !== rowItem.modelData.path
                                    anchors { left: parent.left; leftMargin: 26; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    text: rowItem.modelData.name
                                    color: rowItem.on ? Theme.selectedText : Theme.text
                                    elide: Text.ElideMiddle
                                    font { family: Theme.font; pixelSize: Theme.t(13); italic: rowItem.modelData.link }
                                }
                                Loader {
                                    active: win.renaming === rowItem.modelData.path
                                    anchors { left: parent.left; leftMargin: 22; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    sourceComponent: RenameBox { entry: rowItem.modelData }
                                }
                            }
                            Repeater {
                                model: [[180, win.app.when(rowItem.modelData.mtime)],
                                        [90, rowItem.modelData.dir ? "—" : win.app.size(rowItem.modelData.size)],
                                        [150, win.results !== null ? win.app.label(win.app.parentOf(rowItem.modelData.path)) : rowItem.modelData.kind]]
                                delegate: Text {
                                    required property var modelData
                                    Layout.preferredWidth: modelData[0]
                                    leftPadding: 8
                                    text: modelData[1]
                                    color: rowItem.on ? Theme.selectedText : Theme.textDim
                                    elide: Text.ElideRight
                                    font { family: Theme.font; pixelSize: Theme.t(12) }
                                }
                            }
                        }
                        ItemMouse { anchors.fill: parent; index: rowItem.index; entry: rowItem.modelData }
                        DropArea {
                            id: rowDrop
                            anchors.fill: parent
                            enabled: rowItem.modelData.dir && !win.inTrash && !win.dragging[rowItem.modelData.path]
                            keys: ["text/uri-list"]
                            onDropped: d => win.dropped(d, rowItem.modelData.path)
                        }
                    }
                }

                Rectangle {            // the selection band, in the view's content coordinates
                    id: band
                    property real x2
                    property real y2
                    parent: win.flick.contentItem
                    visible: bg.banding && (Math.abs(x2 - bg.from.x) > 3 || Math.abs(y2 - bg.from.y) > 3)
                    x: Math.min(bg.from.x, x2); y: Math.min(bg.from.y, y2)
                    width: Math.abs(x2 - bg.from.x); height: Math.abs(y2 - bg.from.y)
                    z: 10
                    color: Theme.a(Theme.accent, 0.15)
                    border.color: Theme.a(Theme.accent, 0.6)
                }
            }

            // ---- columns: one per folder from Home (or /) down to this one, then what's selected:
            // the selected folder's contents, or a preview of the selected file.
            Flickable {
                id: columns
                visible: win.view === "columns"
                anchors.fill: parent
                clip: true
                interactive: false
                contentWidth: colRow.width
                contentHeight: height
                contentX: Math.max(0, contentWidth - width)      // the deepest column stays in view
                readonly property var dirs: {
                    const p = win.path, h = win.app.home
                    if (!p || p === win.app.trash) return [p]
                    const base = win.app.inside(p, h) ? h : "/"
                    const out = [base]
                    let at = base === "/" ? "" : base
                    for (const part of p.slice(at.length).split("/").filter(x => x)) { at += "/" + part; out.push(at) }
                    return out
                }
                readonly property var one: win.selected.length === 1 ? win.selected[0] : null
                function follow() { contentX = Qt.binding(() => Math.max(0, contentWidth - width)) }   // after a wheel scroll
                onDirsChanged: follow()
                onOneChanged: follow()
                MouseArea {        // horizontal wheel or Shift+wheel moves along the columns
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    onWheel: w => {
                        const d = w.angleDelta.x || (w.modifiers & Qt.ShiftModifier ? w.angleDelta.y : 0)
                        if (!d) return w.accepted = false
                        columns.contentX = Math.max(0, Math.min(columns.contentWidth - columns.width, columns.contentX - d / 2))
                    }
                }
                Row {
                    id: colRow
                    height: columns.height
                    Repeater {
                        model: columns.dirs.slice(0, -1)
                        delegate: DirColumn {
                            required property var modelData
                            required property int index
                            dir: modelData
                            chosen: columns.dirs[index + 1]
                        }
                    }
                    // the folder itself: selection, keys and menus work here as in the other views
                    Rectangle {
                        width: 250
                        height: colRow.height
                        color: "transparent"
                        Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Theme.stroke }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onPressed: m => {
                                pane.forceActiveFocus(); win.sel = ({}); win.cur = -1
                                if (m.button === Qt.RightButton) { const p = mapToItem(win.contentItem, m.x, m.y); win.backgroundMenu(p.x, p.y) }
                            }
                            onWheel: w => win.scroll(lastColumn, w)
                        }
                        DropArea {
                            anchors.fill: parent
                            enabled: win.writable && !win.inTrash
                            keys: ["text/uri-list"]
                            onDropped: d => win.dropped(d, win.path)
                        }
                        ListView {
                            id: lastColumn
                            anchors { fill: parent; topMargin: 4; rightMargin: 1 }
                            clip: true
                            interactive: false
                            model: columns.visible ? win.shown : []
                            ScrollBar.vertical: ScrollBar {}
                            delegate: ColumnRow {
                                required property var modelData
                                required property int index
                                entry: modelData
                                on: !!win.sel[modelData.path]
                                active: true
                                ItemMouse { anchors.fill: parent; index: parent.index; entry: parent.entry }
                                DropArea {
                                    anchors.fill: parent
                                    enabled: parent.entry.dir && !win.inTrash && !win.dragging[parent.entry.path]
                                    keys: ["text/uri-list"]
                                    onDropped: d => win.dropped(d, parent.entry.path)
                                }
                            }
                        }
                    }
                    Loader {
                        active: !!columns.one && columns.one.dir && !win.inTrash
                        width: active ? implicitWidth : 0      // an unloaded Loader keeps its old width
                        sourceComponent: DirColumn { dir: columns.one.path; chosen: "" }
                    }
                    Loader {
                        active: !!columns.one && !columns.one.dir
                        width: active ? implicitWidth : 0
                        sourceComponent: Preview { entry: columns.one }
                    }
                }
            }

            Text {
                visible: win.shown.length === 0 && win.view !== "columns"
                anchors.centerIn: parent
                text: win.results !== null ? (searchTimer.running ? "Searching…" : "Nothing called “" + win.query + "” here")
                    : win.inTrash ? "The Trash is empty" : "This folder is empty"
                color: Theme.textDim
                font { family: Theme.font; pixelSize: Theme.t(13) }
            }
        }

        // ---- jobs: progress of copies and moves (every window shows all of them)
        Repeater {
            model: win.app.jobs
            delegate: Rectangle {
                id: job
                required property var modelData
                Layout.fillWidth: true
                implicitHeight: 46
                color: modelData.error ? Theme.a(Theme.red, 0.1) : "transparent"
                Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Theme.stroke }
                readonly property string verb: ({ copy: "Copying", move: "Moving", compress: "Compressing", extract: "Extracting" })[modelData.op] ?? "Working on"
                RowLayout {
                    anchors { fill: parent; leftMargin: 16; rightMargin: 10 }
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 5
                        Text {
                            Layout.fillWidth: true
                            elide: Text.ElideMiddle
                            color: job.modelData.error ? Theme.red : Theme.text
                            font { family: Theme.font; pixelSize: Theme.t(12) }
                            text: job.modelData.error ? job.modelData.error
                                : job.verb + (job.modelData.name ? " “" + job.modelData.name + "”" : "…") + (job.modelData.dest ? " to " + job.modelData.dest : "")
                        }
                        RowLayout {
                            visible: !job.modelData.error
                            spacing: 10
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 5
                                radius: 2.5
                                color: Theme.track
                                Rectangle {
                                    width: parent.width * (job.modelData.total ? Math.min(1, job.modelData.done / job.modelData.total) : 0)
                                    height: parent.height
                                    radius: 2.5
                                    color: Theme.accent
                                }
                            }
                            Text {
                                visible: !!job.modelData.total
                                text: win.app.size(job.modelData.done) + " of " + win.app.size(job.modelData.total)
                                color: Theme.textDim
                                font { family: Theme.font; pixelSize: Theme.t(11) }
                            }
                        }
                    }
                    IconButton {
                        icon: "window-close-symbolic"
                        onClicked: job.modelData.error ? win.app.dismiss(job.modelData.job) : win.app.cancel(job.modelData.job)
                    }
                }
            }
        }

        // ---- path bar: where this folder is; click a folder to go there, or drop files on it
        Item {
            Layout.fillWidth: true
            implicitHeight: 26
            Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Theme.stroke }
            Flickable {
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                contentWidth: crumbs.width
                contentX: Math.max(0, contentWidth - width)
                interactive: false
                clip: true
                Row {
                    id: crumbs
                    height: parent.height
                    Repeater {
                        model: {
                            const p = win.path, h = win.app.home
                            if (!p) return []
                            if (p === win.app.trash) return [{ name: "Trash", path: p, icon: "user-trash-symbolic" }]
                            const out = []
                            let base = "", rest = p
                            if (win.app.inside(p, h)) { out.push({ name: "Home", path: h, icon: "user-home-symbolic" }); base = h; rest = p.slice(h.length) }
                            else out.push({ name: "Computer", path: "/", icon: "drive-harddisk-system-symbolic" })
                            for (const part of rest.split("/").filter(x => x)) { base = base + "/" + part; out.push({ name: part, path: base, icon: "folder-symbolic" }) }
                            const one = win.selected.length === 1 ? win.selected[0] : null
                            if (one && win.results === null) out.push({ name: one.name, path: "", icon: "", entry: one })
                            return out
                        }
                        delegate: Row {
                            id: crumb
                            required property var modelData
                            required property int index
                            height: crumbs.height
                            spacing: 0
                            Text {
                                visible: crumb.index > 0
                                anchors.verticalCenter: parent.verticalCenter
                                text: "›"
                                color: Theme.textDim
                                leftPadding: 5; rightPadding: 5
                                font { family: Theme.font; pixelSize: Theme.t(12) }
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: crumbRow.implicitWidth + 8
                                height: 20
                                radius: Theme.r(5)
                                color: crumbDrop.containsDrag ? Theme.a(Theme.accent, 0.25) : crumbMouse.containsMouse && crumb.modelData.path ? Theme.hover : "transparent"
                                Row {
                                    id: crumbRow
                                    anchors.centerIn: parent
                                    spacing: 4
                                    Icon { visible: !!crumb.modelData.icon; anchors.verticalCenter: parent.verticalCenter; implicitSize: 12; name: crumb.modelData.icon; color: Theme.accent }
                                    Thumb { visible: !!crumb.modelData.entry; anchors.verticalCenter: parent.verticalCenter; size: 13; entry: crumb.modelData.entry ?? null }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: crumb.modelData.name
                                        color: Theme.textDim
                                        font { family: Theme.font; pixelSize: Theme.t(11) }
                                    }
                                }
                                MouseArea { id: crumbMouse; anchors.fill: parent; hoverEnabled: true; onClicked: if (crumb.modelData.path) win.go(crumb.modelData.path) }
                                DropArea {
                                    id: crumbDrop
                                    anchors.fill: parent
                                    enabled: !!crumb.modelData.path && crumb.modelData.path !== win.app.trash
                                    keys: ["text/uri-list"]
                                    onDropped: d => win.dropped(d, crumb.modelData.path)
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- status bar
        Item {
            Layout.fillWidth: true
            implicitHeight: 24
            Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Theme.stroke }
            Text {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 24)
                elide: Text.ElideRight
                color: win.notice ? Theme.red : Theme.textDim
                font { family: Theme.font; pixelSize: Theme.t(11); weight: win.notice ? Font.DemiBold : Font.Normal }
                text: win.notice ? win.notice
                    : (win.selected.length ? win.selected.length + " of " + win.app.items(win.shown.length) + " selected" : win.app.items(win.shown.length))
                      + (win.free && !win.inTrash && win.results === null ? ", " + win.app.size(win.free) + " available" : "")
                      + (!win.writable && !win.inTrash ? " (read-only)" : "")
                      + (win.git && win.results === null ? "   ·   ⎇ " + win.git.branch
                         + (win.git.changed ? ", " + win.git.changed + " " + I18n.tr("changed") : ", " + I18n.tr("no changes")) : "")
            }
        }
    }

    PopMenu { id: menu; parent: win.contentItem }

    function scroll(f, w) {
        const dy = w.pixelDelta.y !== 0 ? w.pixelDelta.y : w.angleDelta.y / 2
        if (!dy) { w.accepted = false; return }
        const top = f.originY - f.topMargin, bottom = Math.max(top, f.originY + f.contentHeight + f.bottomMargin - f.height)
        f.contentY = Math.max(top, Math.min(bottom, f.contentY - dy))
    }

    // ------------------------------------------------------------ Go to Folder: a sheet under the toolbar
    Rectangle {
        anchors.fill: parent
        visible: win.goingTo
        color: Qt.rgba(0, 0, 0, 0.18)
        z: 50
        MouseArea { anchors.fill: parent; onClicked: { win.goingTo = false; pane.forceActiveFocus() } }
        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: sidebar.width / 2; top: parent.top; topMargin: 52 }
            width: 440
            height: goCol.implicitHeight + 32
            radius: Theme.r(12)
            color: Theme.dark ? Theme.c.surface : "white"
            border.color: Theme.stroke
            MouseArea { anchors.fill: parent }
            ColumnLayout {
                id: goCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                spacing: 10
                Text { text: I18n.tr("Go to Folder"); color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold } }
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Theme.r(7)
                    color: Theme.field
                    border.color: Theme.accent
                    TextInput {
                        id: location
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.text
                        selectionColor: Theme.accent
                        selectByMouse: true
                        clip: true
                        font { family: Theme.font; pixelSize: Theme.t(13) }
                        Connections {
                            target: win
                            function onGoingToChanged() {
                                if (!win.goingTo) return
                                location.text = win.inTrash ? "trash:///" : win.path.replace(win.app.home, "~")
                                location.selectAll(); location.forceActiveFocus()
                            }
                        }
                        function submit() {
                            const t = text.trim().replace(/^~(?=\/|$)/, win.app.home)
                            win.app.call("resolve", { path: t.startsWith("/") || t.startsWith("trash:") ? t : win.path + "/" + t }, r => {
                                if (r.select) win.pendingSelect = [r.select]
                                win.go(r.path)
                            })
                        }
                        Keys.onEscapePressed: { win.goingTo = false; pane.forceActiveFocus() }
                        Keys.onReturnPressed: submit()
                        Keys.onEnterPressed: submit()
                    }
                }
                RowLayout {
                    Text { Layout.fillWidth: true; text: I18n.tr("A folder or a file. ~ is your home folder."); color: Theme.textDim; elide: Text.ElideRight; font { family: Theme.font; pixelSize: Theme.t(11) } }
                    Button { text: I18n.tr("Cancel"); onClicked: { win.goingTo = false; pane.forceActiveFocus() } }
                    Button { text: I18n.tr("Go"); primary: true; onClicked: location.submit() }
                }
            }
        }
    }

    // ------------------------------------------------------------ Connect to Server (⌘K): smb, sftp, ftp, WebDAV
    // The helper mounts it with GIO; a password or a question (an unknown host key) comes back here to ask.
    property var server: ({})               // the last reply: { need, message, user, anonymous, domain, choices, refused, error }
    property bool mounting: false
    function connectTo(extra) {
        const uri = serverAddress.text.trim().replace(/^\\\\([^\\]+)\\?/, "smb://$1/").replace(/\\/g, "/")
        if (!uri) return
        mounting = true
        app.call("connect", Object.assign({ uri: /^[a-z]+:\/\//.test(uri) ? uri : "smb://" + uri }, extra || {}), r => {
            win.mounting = false
            if (r.path) { win.server = ({}); win.connecting = false; return win.go(r.path) }
            win.server = r
            if (r.need === "password") { serverUser.text = serverUser.text || r.user; serverPassword.text = ""; serverPassword.input.forceActiveFocus() }
        })
    }
    onConnectingChanged: if (connecting) { server = ({}); serverAddress.input.forceActiveFocus(); serverAddress.input.selectAll() }
    Rectangle {
        anchors.fill: parent
        visible: win.connecting
        color: Qt.rgba(0, 0, 0, 0.18)
        z: 50
        MouseArea { anchors.fill: parent; onClicked: { win.connecting = false; pane.forceActiveFocus() } }
        Rectangle {
            anchors { horizontalCenter: parent.horizontalCenter; horizontalCenterOffset: sidebar.width / 2; top: parent.top; topMargin: 52 }
            width: 460
            height: serverCol.implicitHeight + 32
            radius: Theme.r(12)
            color: Theme.dark ? Theme.c.surface : "white"
            border.color: Theme.stroke
            MouseArea { anchors.fill: parent }
            ColumnLayout {
                id: serverCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                spacing: 10
                Text { text: I18n.tr("Connect to Server"); color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold } }
                Field {
                    id: serverAddress
                    Layout.fillWidth: true
                    placeholder: "smb://nas.local/share"
                    input.onAccepted: win.connectTo()
                    Keys.onEscapePressed: { win.connecting = false; pane.forceActiveFocus() }
                }
                Text {
                    Layout.fillWidth: true
                    visible: !win.server.need
                    wrapMode: Text.Wrap
                    text: win.server.error ? win.server.error
                        : I18n.tr("Windows and NAS shares (smb://), SSH (sftp://), FTP (ftp://) and WebDAV (davs://). The server appears under Locations until you eject it.")
                    color: win.server.error ? Theme.red : Theme.textDim
                    font { family: Theme.font; pixelSize: Theme.t(11) }
                }
                // the server wants a name and password
                ColumnLayout {
                    visible: win.server.need === "password"
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: win.server.refused ? I18n.tr("The name or password wasn't accepted. Try again.") : (win.server.message ?? "")
                        color: win.server.refused ? Theme.red : Theme.textDim
                        font { family: Theme.font; pixelSize: Theme.t(11) }
                    }
                    Field { id: serverUser; Layout.fillWidth: true; placeholder: I18n.tr("Name") }
                    Field { id: serverDomain; Layout.fillWidth: true; visible: !!win.server.domain; placeholder: I18n.tr("Domain (Workgroup)") }
                    Field {
                        id: serverPassword
                        Layout.fillWidth: true
                        echoMode: TextInput.Password
                        placeholder: I18n.tr("Password")
                        input.onAccepted: win.connectTo({ user: serverUser.text, domain: serverDomain.text, password: serverPassword.text })
                    }
                }
                // the server asks a question (e.g. an SSH server this computer hasn't seen before)
                ColumnLayout {
                    visible: win.server.need === "question"
                    Layout.fillWidth: true
                    spacing: 6
                    Text { Layout.fillWidth: true; wrapMode: Text.Wrap; text: win.server.message ?? ""; color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(11) } }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: win.server.choices ?? []
                            delegate: Button {
                                required property string modelData
                                required property int index
                                text: modelData
                                onClicked: win.connectTo({ answer: index })
                            }
                        }
                    }
                }
                RowLayout {
                    Item { Layout.fillWidth: true }
                    Button {
                        visible: win.server.need === "password" && !!win.server.anonymous
                        text: I18n.tr("Connect as Guest")
                        onClicked: win.connectTo({ anonymous: true })
                    }
                    Button { text: I18n.tr("Cancel"); onClicked: { win.connecting = false; pane.forceActiveFocus() } }
                    Button {
                        text: win.mounting ? I18n.tr("Connecting…") : I18n.tr("Connect")
                        primary: true
                        enabled: !win.mounting && serverAddress.text.trim() !== ""
                        onClicked: win.server.need === "password"
                            ? win.connectTo({ user: serverUser.text, domain: serverDomain.text, password: serverPassword.text })
                            : win.connectTo()
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ confirm sheet
    Rectangle {
        anchors.fill: parent
        visible: win.asking !== null
        color: Qt.rgba(0, 0, 0, 0.25)
        z: 50
        MouseArea { anchors.fill: parent; onClicked: win.asking = null }
        Rectangle {
            anchors.centerIn: parent
            width: 380
            height: askCol.implicitHeight + 36
            radius: Theme.r(12)
            color: Theme.dark ? Theme.c.surface : "white"
            border.color: Theme.stroke
            MouseArea { anchors.fill: parent }
            focus: win.asking !== null
            onFocusChanged: if (focus) forceActiveFocus()
            Keys.onEscapePressed: { win.asking = null; pane.forceActiveFocus() }
            Keys.onReturnPressed: askOk.clicked()
            ColumnLayout {
                id: askCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: win.asking?.title ?? ""
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.t(14); weight: Font.DemiBold }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: win.asking?.text ?? ""
                    color: Theme.textDim
                    font { family: Theme.font; pixelSize: Theme.t(12) }
                }
                RowLayout {
                    Layout.topMargin: 6
                    Item { Layout.fillWidth: true }
                    Button { text: I18n.tr("Cancel"); onClicked: { win.asking = null; pane.forceActiveFocus() } }
                    Button {
                        id: askOk
                        text: win.asking?.ok ?? "OK"
                        destructive: true
                        onClicked: { const run = win.asking?.run; win.asking = null; pane.forceActiveFocus(); if (run) run() }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ Get Info
    Rectangle {
        anchors.fill: parent
        visible: win.info !== null
        color: Qt.rgba(0, 0, 0, 0.25)
        z: 50
        MouseArea { anchors.fill: parent; onClicked: { win.info = null; pane.forceActiveFocus() } }
        Rectangle {
            anchors.centerIn: parent
            width: 400
            height: infoCol.implicitHeight + 36
            radius: Theme.r(12)
            color: Theme.dark ? Theme.c.surface : "white"
            border.color: Theme.stroke
            MouseArea { anchors.fill: parent }
            focus: win.info !== null
            Keys.onEscapePressed: { win.info = null; pane.forceActiveFocus() }
            ColumnLayout {
                id: infoCol
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                spacing: 10
                RowLayout {
                    spacing: 12
                    Thumb { size: 48; entry: win.info ?? { icons: ["folder"], dir: true, path: "" } }
                    Text {
                        Layout.fillWidth: true
                        wrapMode: Text.WrapAnywhere
                        text: win.info?.name ?? ""
                        color: Theme.text
                        font { family: Theme.font; pixelSize: Theme.t(15); weight: Font.DemiBold }
                    }
                }
                InfoRows { entry: win.info; size: win.infoSize }
                RowLayout {
                    Item { Layout.fillWidth: true }
                    Button { text: I18n.tr("Done"); primary: true; onClicked: { win.info = null; pane.forceActiveFocus() } }
                }
            }
        }
    }

    // ============================================================ pieces
    // A rounded group of toolbar buttons (back/forward, the view switch).
    component Capsule: Rectangle {
        default property alias buttons: capRow.data
        implicitWidth: capRow.implicitWidth + 4
        implicitHeight: 30
        radius: Theme.hud ? 0 : 15             // HUD themes: square, accent outline
        color: Theme.a(Theme.text, Theme.dark ? 0.07 : 0.05)
        border.color: Theme.hud ? Theme.stroke : Theme.a(Theme.text, 0.06)
        Row { id: capRow; anchors.centerIn: parent; spacing: 0 }
    }

    // Kind, size, where, modified: Get Info and the Columns preview.
    component InfoRows: ColumnLayout {
        id: ir
        property var entry
        property string size
        spacing: 6
        Repeater {
            model: !ir.entry ? [] : [
                ["Kind", ir.entry.kind],
                ["Size", ir.size],
                [win.inTrash ? "Was in" : "Where", win.inTrash ? win.app.parentOf(ir.entry.orig ?? "") : win.app.parentOf(ir.entry.path).replace(win.app.home, "~")],
                [win.inTrash ? "Deleted" : "Modified", win.app.when(ir.entry.mtime)],
            ].filter(r => r[1])
            delegate: RowLayout {
                id: infoRow
                required property var modelData
                spacing: 12
                Text { Layout.preferredWidth: 64; text: infoRow.modelData[0]; color: Theme.textDim; horizontalAlignment: Text.AlignRight; font { family: Theme.font; pixelSize: Theme.t(12) } }
                Text { Layout.fillWidth: true; text: infoRow.modelData[1]; color: Theme.text; wrapMode: Text.WrapAnywhere; font { family: Theme.font; pixelSize: Theme.t(12) } }
            }
        }
    }

    // A row in Columns view: icon, name, and › for folders.
    component ColumnRow: Item {
        id: cr
        property var entry
        property bool on: false
        property bool active: false        // the column you're working in: accent; earlier columns: grey
        width: ListView.view ? ListView.view.width : 250
        height: 24
        opacity: win.app.cut.includes(entry.path) ? 0.5 : 1
        Rectangle {
            anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
            radius: Theme.r(5)
            color: !cr.on ? "transparent" : cr.active ? Theme.selected : Theme.a(Theme.text, Theme.dark ? 0.16 : 0.1)
            border.color: cr.on && cr.active ? Theme.selectedEdge : "transparent"
        }
        Thumb { x: 12; anchors.verticalCenter: parent.verticalCenter; size: 16; entry: cr.entry }
        Text {
            visible: win.renaming !== cr.entry.path
            anchors { left: parent.left; leftMargin: 34; right: chev.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
            text: cr.entry.name
            color: cr.on && cr.active ? Theme.selectedText : Theme.text
            elide: Text.ElideMiddle
            font { family: Theme.font; pixelSize: Theme.t(13); italic: cr.entry.link }
        }
        Loader {
            active: win.renaming === cr.entry.path
            anchors { left: parent.left; leftMargin: 30; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            sourceComponent: RenameBox { entry: cr.entry }
        }
        Text {
            id: chev
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            text: cr.entry.dir ? "›" : ""
            color: cr.on && cr.active ? Theme.selectedText : Theme.textDim
            font { family: Theme.font; pixelSize: Theme.t(14) }
        }
    }

    // An earlier column (or the selected folder's contents): its own listing; clicking an item opens its folder there.
    component DirColumn: Rectangle {
        id: dc
        property string dir
        property string chosen              // the item highlighted: the next column's folder
        property var items: []
        implicitWidth: 230
        width: implicitWidth
        height: colRow.height
        color: "transparent"
        function fetch() {
            const d = dir
            win.app.call("list", { path: d, hidden: win.showHidden, sort: win.sortBy, desc: win.sortDesc }, r => { if (d === dc.dir) dc.items = r.entries ?? [] })
        }
        onDirChanged: fetch()
        Component.onCompleted: fetch()
        Connections {
            target: win.app
            function onChanged(p) { if (p === dc.dir) dc.fetch() }
        }
        Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Theme.stroke }
        ListView {
            id: dcList
            anchors { fill: parent; topMargin: 4; rightMargin: 1 }
            clip: true
            interactive: false
            model: dc.items
            ScrollBar.vertical: ScrollBar {}
            currentIndex: dc.items.findIndex(e => e.path === dc.chosen)
            onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)
            delegate: ColumnRow {
                required property var modelData
                entry: modelData
                on: modelData.path === dc.chosen
                MouseArea {
                    anchors.fill: parent
                    onClicked: win.reveal(dc.dir, parent.entry.path)
                    onDoubleClicked: if (!parent.entry.dir) win.openEntry(parent.entry)
                }
                DropArea {
                    anchors.fill: parent
                    enabled: parent.entry.dir
                    keys: ["text/uri-list"]
                    onDropped: d => win.dropped(d, parent.entry.path)
                }
            }
        }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; onWheel: w => win.scroll(dcList, w) }
    }

    // The Columns preview of the selected file: a big picture or icon, its name and details.
    component Preview: Item {
        id: pv
        property var entry
        implicitWidth: 300
        width: implicitWidth
        height: colRow.height
        ColumnLayout {
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22; topMargin: 26 }
            spacing: 12
            Thumb { Layout.alignment: Qt.AlignHCenter; size: 150; entry: pv.entry }
            Text {
                Layout.fillWidth: true
                Layout.topMargin: 4
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WrapAnywhere
                maximumLineCount: 3
                elide: Text.ElideRight
                text: pv.entry?.name ?? ""
                color: Theme.text
                font { family: Theme.font; pixelSize: Theme.t(14); weight: Font.DemiBold }
            }
            InfoRows { Layout.fillWidth: true; entry: pv.entry; size: pv.entry ? win.app.size(pv.entry.size) : "" }
        }
    }

    // An item's icon: the picture itself for images, a cached thumbnail for videos and documents,
    // else the icon for its type (or the folder's own icon: Documents, Downloads…).
    component Thumb: Item {
        id: th
        property var entry
        property int size: 56
        implicitWidth: size
        implicitHeight: size
        readonly property string pic: !entry || entry.size > 40e6 ? "" : entry.image ? entry.path : (entry.thumb ?? "")
        Rectangle {          // pictures get a thin white mount, like prints
            visible: img.visible && th.size >= 48 && th.entry.type !== "image/svg+xml"
            anchors.centerIn: img
            width: img.paintedWidth + 6
            height: img.paintedHeight + 6
            radius: 2
            color: "white"
            border.color: Theme.a("black", 0.12)
        }
        IconImage {
            anchors.fill: parent
            visible: img.status !== Image.Ready
            source: !th.entry ? "" : th.entry.dir ? Quickshell.iconPath(win.app.folderIcon(th.entry.path), "folder")
                                                  : win.app.icon(th.entry.icons ?? ["text-x-generic"])
            // HUD themes: folder and file icons in the accent (pictures' previews keep their colours).
            layer.enabled: Theme.hud
            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent; brightness: 0.15 }
        }
        Image {
            id: img
            anchors.fill: parent
            visible: status === Image.Ready
            source: th.pic && th.size >= 32 ? win.app.fileUrl(th.pic) : ""
            sourceSize: Qt.size(th.size * 2, th.size * 2)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: true
        }
    }

    // Clicks, double-clicks, right-clicks and drags on an item (icon, list row or column row).
    component ItemMouse: MouseArea {
        id: im
        property int index
        property var entry
        property point down
        property real lastClick: 0
        property bool moved: false
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: m => {
            down = Qt.point(m.x, m.y); moved = false
            if (m.button === Qt.RightButton) {
                if (!win.sel[entry.path]) win.only(index)
                const p = mapToItem(win.contentItem, m.x, m.y)
                return win.itemMenu(p.x, p.y)
            }
            win.pressed(index, m.modifiers)
        }
        onPositionChanged: m => {
            if (!pressed || moved || !(m.buttons & Qt.LeftButton)) return
            if (Math.abs(m.x - down.x) + Math.abs(m.y - down.y) > 8) { moved = true; win.startDrag() }
        }
        onReleased: m => {
            if (m.button !== Qt.LeftButton || moved) return
            // Double-click timed here (as TitleDrag does): the test VMs don't always report doubleClicked.
            const now = Date.now()
            if (now - lastClick < 400) { lastClick = 0; return win.openEntry(entry) }
            lastClick = now
            win.clicked(index, m.modifiers)
        }
    }

    // Inline rename: the name without its extension is selected; Return or clicking away renames, Escape doesn't.
    component RenameBox: Rectangle {
        id: rb
        property var entry
        property bool center: false
        property bool finished: false
        implicitHeight: input.contentHeight + 6
        radius: Theme.r(4)
        color: Theme.field
        border.color: Theme.accent
        function finish(ok) {
            if (finished) return
            finished = true
            if (ok && input.text !== entry.name && input.text.trim()) win.rename(entry, input.text)
            else { win.renaming = ""; pane.forceActiveFocus() }
        }
        TextInput {
            id: input
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 4; rightMargin: 4 }
            text: rb.entry.name
            color: Theme.text
            selectionColor: Theme.accent
            selectedTextColor: Theme.onAccent
            selectByMouse: true
            wrapMode: rb.center ? TextInput.WrapAnywhere : TextInput.NoWrap
            horizontalAlignment: rb.center ? TextInput.AlignHCenter : TextInput.AlignLeft
            clip: !rb.center
            font { family: Theme.font; pixelSize: Theme.t(12) }
            Component.onCompleted: {
                forceActiveFocus()
                const dot = rb.entry.dir ? -1 : text.lastIndexOf(".")
                select(0, dot > 0 ? dot : text.length)
            }
            Keys.onReturnPressed: rb.finish(true)
            Keys.onEnterPressed: rb.finish(true)
            Keys.onEscapePressed: rb.finish(false)
            onActiveFocusChanged: if (!activeFocus) rb.finish(true)
        }
    }

    component IconButton: Rectangle {
        id: tb
        property string icon
        property bool on: false
        property bool enabled: true
        signal clicked()
        implicitWidth: 34
        implicitHeight: 26
        radius: 13
        opacity: enabled ? 1 : 0.35
        color: on ? Theme.a(Theme.text, Theme.dark ? 0.16 : 0.11) : tbMouse.containsMouse && enabled ? Theme.a(Theme.text, 0.06) : "transparent"
        Icon { anchors.centerIn: parent; implicitSize: 16; name: tb.icon; color: Theme.text }
        MouseArea { id: tbMouse; anchors.fill: parent; hoverEnabled: true; enabled: tb.enabled; onClicked: tb.clicked() }
    }
}
