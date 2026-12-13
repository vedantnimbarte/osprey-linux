import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import "logic.js" as Logic

// Spotlight (Cmd+Space): apps, calculator, system actions, installs, files in ~, web search, Ask AI.
// Ask mode (Cmd+Shift+Space, Cmd+Shift+6, or a query starting with "?"): ask Claude or a local model,
// optionally about the selected text or a screenshot.
// Clipboard mode (⌥⌘V): earlier copies (osprey-clip). Emoji mode (⌃⌘Space): emoji & symbols, typed into the app.
PanelWindow {
    id: spot

    visible: false
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "osprey-spotlight"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive   // surface only exists while visible

    property string query: ""
    property var files: []
    property var meaning: []           // documents found by meaning (osprey-index), when that's set up
    property bool hasIndex: false
    property int current: 0

    property string mode: "search"      // search | ask | clipboard | emoji | install
    // Install mode (⌘⌥A): where you are in the menu: [] the start, ["install"] categories, ["install", category]
    // its apps, ["sets"] ready-made sets, ["remove"] what you installed. Backspace or Escape go back up.
    property var path: []
    property var sets: []               // osprey-get sets --json
    property var clips: []              // osprey-clip list --json
    property var emojiAll: []           // parsed once from Unicode's emoji-test.txt
    readonly property int emojiCols: 12
    property string context: ""         // selected text attached to the question
    property string image: ""           // screenshot attached to the question
    property var catalog: []
    property var installed: ({})
    property var themes: []             // osprey-theme list --json
    readonly property string currentTheme: Theme.chosenTheme

    readonly property bool answering: Ai.busy || Ai.answer !== "" || Ai.error !== ""
    readonly property var textTasks: [
        ["explain", "Explain", "help-about"], ["rewrite", "Rewrite", "document-edit"],
        ["fix", "Fix Spelling and Grammar", "tools-check-spelling"], ["summarize", "Summarize", "view-list-text"],
        ["translate", "Translate to English", "preferences-desktop-locale"]]
    readonly property var imageTasks: [
        ["describe", "Describe This", "image-x-generic"], ["ocr", "Copy the Text", "edit-copy"],
        ["debug", "Explain This Error", "dialog-warning"]]

    readonly property bool live: Apps.byId("osprey-install") !== null
    readonly property var actions: [
        { title: I18n.tr("Lock Screen"), icon: "system-lock-screen", run: () => Session.lock() },
        { title: I18n.tr("Sleep"), icon: "system-suspend", run: () => Session.sleep() },
        { title: I18n.tr("Restart"), icon: "system-reboot", run: () => Session.ask("restart") },
        { title: I18n.tr("Shut Down"), icon: "system-shutdown", run: () => Session.ask("shutdown") },
        { title: I18n.tr("Log Out"), icon: "system-log-out", run: () => Session.ask("logout") },
        { title: I18n.tr("Overview"), icon: "preferences-system-windows", run: () => mission() },
        { title: I18n.tr("Tile This Desktop"), icon: "view-grid", run: () => Hypr.lua("osprey.toggle_tiling()") },
        { title: I18n.tr("Next Wallpaper"), icon: "preferences-desktop-wallpaper", run: () => Quickshell.execDetached(["osprey-theme", "wallpaper", "next"]) },
        { title: I18n.tr("Software Update"), icon: "system-software-update", run: () => Quickshell.execDetached(["osprey-terminal", "--title", "Software Update", "--", "osprey-update"]) },
        { title: I18n.tr("Ask AI"), icon: "starred", keep: true, run: () => spot.open("ask") },
        { title: I18n.tr("New Agent Session"), icon: "utilities-terminal", run: () => Quickshell.execDetached(["osprey-agent", "--here"]) },
        { title: I18n.tr("Undo Last Agent Session"), icon: "edit-undo", run: () => Quickshell.execDetached(["osprey-terminal", "--hold", "--title", "Undo Agent Session", "--", "osprey-agent", "undo"]) },
        { title: I18n.tr("API Keys"), icon: "dialog-password", run: () => Quickshell.execDetached(["osprey-terminal", "--title", "API Keys", "--", "osprey-agent", "keys"]) },
        { title: I18n.tr("AI Doctor"), icon: "utilities-system-monitor", run: () => Quickshell.execDetached(["osprey-terminal", "--hold", "--title", "AI Doctor", "--", "osprey-doctor"]) },
        { title: I18n.tr("About This Computer"), icon: "help-about", run: () => About.show() },
        { title: I18n.tr("Report a Problem"), icon: "dialog-warning", run: () => Quickshell.execDetached(["osprey-report"]) },
        { title: I18n.tr("App Store"), icon: "system-software-install", run: () => Quickshell.execDetached(["osprey-store"]) },
        { title: I18n.tr("Screenshot and Recording"), icon: "camera-photo", run: () => Hypr.sh(Theme.ipc + "capture toggle") },
        { title: I18n.tr("Clipboard History"), icon: "edit-paste", keep: true, run: () => spot.open("clipboard") },
        { title: I18n.tr("Emoji & Symbols"), icon: "face-smile", keep: true, run: () => spot.open("emoji") },
        { title: I18n.tr("Pick a Colour"), icon: "color-select", run: () => Quickshell.execDetached(["sh", "-c", "sleep 0.2; osprey-colorpick"]) },
    ]
    // System Settings pages, found by name or by a few words people search for.
    readonly property var settingsPages: [
        ["wifi", "Wi-Fi", "network internet wireless", "network-wireless"], ["bluetooth", "Bluetooth", "headphones mouse pair", "bluetooth"],
        ["phone", "Phone", "android iphone kde connect airdrop localsend", "phone"], ["appearance", "Appearance", "theme themes dark light mode wallpaper background colors hud sci-fi", "preferences-desktop-theme"],
        ["desktop", "Desktop & Dock", "hot corners windows tiling dock size magnification hide position", "user-desktop"], ["widgets", "Widgets", "desktop clock calendar weather world timers alarms music playing battery monitor notes backups updates ask", "view-grid"], ["displays", "Displays", "monitor resolution scale night light shift", "video-display"],
        ["sound", "Sound", "volume speakers microphone output input interface sounds", "audio-volume-high"], ["focus", "Focus", "do not disturb notifications", "notifications-disabled"],
        ["keyboard", "Keyboard", "shortcuts layout repeat command key", "input-keyboard"], ["trackpad", "Trackpad & Mouse", "scroll tap pointer speed", "input-touchpad"],
        ["password", "Fingerprint & Password", "touch id login", "dialog-password"], ["printers", "Printers & Scanners", "print scan", "printer"],
        ["ai", "AI Settings", "claude ollama agents model api keys dictation", "starred"], ["developer", "Developer", "git github ssh key signing commits dotfiles chezmoi ports debug ptrace perf developer mode", "utilities-terminal"],
        ["backup", "Backups", "backup restore external disk time machine", "document-open-recent"],
        ["snapshots", "Snapshots", "restore rollback system", "drive-harddisk"], ["update", "Software Update", "upgrade atomic", "system-software-update"],
        ["network", "Network", "vpn wireguard openvpn proxy ethernet wired", "network-vpn"], ["accessibility", "Accessibility", "zoom magnifier screen reader orca contrast larger text reduce motion cursor size", "preferences-desktop-accessibility"],
        ["battery", "Battery", "charge limit energy power saving health", "battery"], ["notifications", "Notifications", "banners alerts sounds apps", "preferences-desktop-notification"],
        ["users", "Users", "accounts add user admin automatic login", "system-users"], ["firewall", "Firewall", "ufw ports block incoming security", "security-high"],
        ["sharing", "Sharing", "screen sharing remote desktop vnc control remote login ssh", "preferences-system-sharing"],
        ["privacy", "Privacy", "location camera microphone screen sharing permissions flatpak", "preferences-system-privacy"],
        ["datetime", "Date & Time", "time zone clock 24-hour ntp", "preferences-system-time"], ["language", "Language & Region", "locale formats region", "preferences-desktop-locale"],
        ["defaults", "Default Apps", "browser mail default application open with", "preferences-desktop-default-applications"], ["login", "Login Items", "startup autostart", "system-run"],
    ]
    signal mission()

    function open(m) {
        Ai.stop()
        Ai.answer = ""; Ai.error = ""; Ai.source = ""
        mode = m
        path = []
        context = ""; image = ""
        query = ""; input.text = ""
        current = 0
        if (!visible) Theme.sound("open")
        visible = true
        if (m === "search") { installedProc.running = true; indexProbe.running = true; themeProc.running = true }
        if (m === "clipboard") { clips = []; clipProc.running = true }
        if (m === "emoji" && !emojiAll.length) emojiProc.running = true
        if (m === "install") { installedProc.running = true; setsProc.running = true }
    }
    function close() { visible = false; Ai.stop() }
    function toggle() { if (visible) close(); else open("search") }
    function askSelection() { primary.running = true }   // opens Ask with the selected text attached
    function askImage(path) { open("ask"); image = path }
    function askNow(task) { Ai.ask(query.trim().replace(/^\?\s*/, ""), context, image, task || ""); current = 0 }

    // Focus the field once the surface exists (doing it in toggle() is too early).
    onVisibleChanged: if (visible) Qt.callLater(() => input.forceActiveFocus())

    function installRows(q) {
        const name = q.replace(/^(install|get)\s+/, "")
        if (name.length < 2) return []
        return catalog
            .map(i => ({ i, s: Math.max(Logic.score(name, i.name), Logic.score(name, i.id) * 0.9) * (q !== name ? 1.2 : 0.7) }))
            .filter(x => x.s > 0)
            .sort((a, b) => b.s - a.s)
            .slice(0, 3)
            .map(x => installed[x.i.id]
                ? { title: x.i.name, subtitle: I18n.tr("Installed · ") + x.i.detail, icon: x.i.icon, kind: "Installed", run: () => {} }
                : { title: I18n.tr("Install ") + x.i.name, subtitle: x.i.detail, icon: x.i.icon, kind: "Install",
                    run: () => Quickshell.execDetached(["osprey-get", "install", x.i.id]) })
    }

    // ------------------------------------------------------------------ install menu (⌘⌥A)
    // The catalog's categories by the names the App Store shows.
    readonly property var categoryTitles: ({
        "Editors & Terminals": I18n.tr("Code & Terminal"), "Gaming": I18n.tr("Games"), "Media & Creative": I18n.tr("Creative"),
        "Productivity & Chat": I18n.tr("Work & Chat"), "Development": I18n.tr("Develop") })
    readonly property var categoryIcons: ({
        "Apps": "applications-other", "Editors & Terminals": "utilities-terminal", "Gaming": "applications-games",
        "Media & Creative": "applications-graphics", "Productivity & Chat": "applications-office", "Web Apps": "web-browser",
        "Services": "network-server", "Development": "applications-development", "AI": "starred", "GPU": "video-display",
        "Languages": "preferences-desktop-locale" })
    function go(p) { path = p; query = ""; input.text = ""; current = 0 }
    function back() { if (path.length) go(path.slice(0, -1)); else close() }
    function appRow(i) {
        return installed[i.id]
            ? { title: i.name, subtitle: I18n.tr("Installed · Enter removes it"), icon: i.icon, kind: "Remove",
                run: () => Quickshell.execDetached(["osprey-get", "remove", i.id]) }
            : { title: i.name, subtitle: i.detail, icon: i.icon, kind: "Install",
                run: () => Quickshell.execDetached(["osprey-get", "install", i.id]) }
    }
    function installMenu(q) {
        const hit = t => !q || Logic.score(q, t) > 0
        const byScore = list => list.map(i => ({ i, s: Logic.score(q, i.name) })).filter(x => x.s > 0).sort((a, b) => b.s - a.s).map(x => x.i)
        if (path.length === 0) {
            if (q) return byScore(catalog).slice(0, 30).map(appRow)     // type a name straight away
            return [
                { title: I18n.tr("Install an App"), subtitle: I18n.tr("By category: games, creative, code, web apps…"), icon: "system-software-install", kind: "Menu", keep: true, run: () => go(["install"]) },
                { title: I18n.tr("Install a Set"), subtitle: I18n.tr("Everything for gaming, creative work, web development…"), icon: "view-app-grid", kind: "Menu", keep: true, run: () => go(["sets"]) },
                { title: I18n.tr("Remove an App"), subtitle: I18n.tr("Apps from the catalog that you installed"), icon: "user-trash", kind: "Menu", keep: true, run: () => go(["remove"]) },
                { title: I18n.tr("Open the App Store"), subtitle: I18n.tr("The same apps, with Flathub and updates"), icon: "system-software-install", kind: "App Store", run: () => Quickshell.execDetached(["osprey-store"]) },
            ]
        }
        if (path[0] === "install" && path.length === 1) {
            const cats = [...new Set(catalog.map(i => i.category))]
            return cats.filter(c => hit(categoryTitles[c] ?? c)).map(c => ({
                title: categoryTitles[c] ?? c, subtitle: catalog.filter(i => i.category === c).map(i => i.name).slice(0, 5).join(", ") + "…",
                icon: categoryIcons[c] ?? "applications-other", kind: "Category", keep: true, run: () => go(["install", c]) }))
        }
        if (path[0] === "install") {
            const apps = catalog.filter(i => i.category === path[1])
            return (q ? byScore(apps) : apps).map(appRow)
        }
        if (path[0] === "sets")
            return sets.filter(x => hit(x.name)).map(x => ({ title: x.name, subtitle: x.names.join(", "), icon: x.icon, kind: "Set",
                                                            run: () => Quickshell.execDetached(["osprey-get", "set", x.id]) }))
        const mine = catalog.filter(i => installed[i.id])                        // remove
        return (q ? byScore(mine) : mine).map(appRow)
    }

    // Results: [{ title, subtitle, icon, kind, run, keep }]
    readonly property var results: {
        const q = query.trim().toLowerCase()
        if (mode === "install") return installMenu(q)
        if (mode === "clipboard")
            return clips.map((c, n) => ({ c, n }))
                .filter(x => !q || x.c.text.toLowerCase().includes(q))
                .slice(0, 60)
                .map(x => ({ title: x.c.text.trim().replace(/\s+/g, " ").slice(0, 120), subtitle: ago(x.c.time), icon: "edit-paste", kind: "Clipboard",
                             run: () => Quickshell.execDetached(["sh", "-c", "osprey-clip copy " + x.n + " && sleep 0.2 && hyprctl eval 'osprey.cmd(\"V\")'"]) }))
        if (mode === "emoji") {
            const recent = q ? [] : emojiRecent.recent.map(e => emojiAll.find(x => x.e === e)).filter(Boolean)
            return recent.concat(Logic.emojiFind(emojiAll, q).filter(x => !recent.includes(x))).slice(0, 600)
                .map(x => ({ title: x.n, glyph: x.e, subtitle: x.g, kind: "Emoji", run: () => typeEmoji(x.e) }))
        }
        if (mode === "ask") {
            if (answering) return []
            const out = []
            if (q) out.push({ title: I18n.tr("Ask “%1”", query.trim()), subtitle: "", icon: "starred", kind: "AI", keep: true, run: () => askNow("") })
            for (const t of (image ? imageTasks : context ? textTasks : []))
                out.push({ title: t[1], subtitle: q ? "with your note" : "", icon: t[2], kind: "AI", keep: true, run: () => askNow(t[0]) })
            return out
        }
        if (!q) return []
        if (q.startsWith("?"))
            return [{ title: I18n.tr("Ask “%1”", query.trim().slice(1).trim()), subtitle: "", icon: "starred", kind: "AI", keep: true,
                      run: () => { mode = "ask"; askNow("") } }]
        const out = []
        const value = Logic.calc(query)
        if (value !== null)
            out.push({ title: "= " + value, subtitle: query.trim() + "   (Enter copies)", icon: "accessories-calculator", kind: "Calculator",
                       run: () => Quickshell.clipboardText = String(value) })

        const apps = Apps.all
            .map(e => ({ e, s: Math.max(Logic.score(q, e.name), Logic.score(q, e.genericName) * 0.8, Logic.score(q, String(e.keywords ?? "")) * 0.6) }))
            .filter(x => x.s > 0)
            .sort((a, b) => b.s - a.s)
            .slice(0, 7)
        for (const a of apps)
            out.push({ title: a.e.name, subtitle: a.e.genericName || a.e.comment, icon: a.e.icon, kind: "Application", run: () => Apps.launch(a.e) })

        for (const a of actions.filter(a => Logic.score(q, a.title) > 0).slice(0, 3))
            out.push({ title: a.title, subtitle: "", icon: a.icon, kind: "System", run: a.run, keep: a.keep })

        // Themes: "theme" lists them all (⌃⇧⌘Space opens Spotlight with it), or match one by name.
        const tq = q.replace(/^themes?\b\s*/, "")
        for (const t of (themes.concat([{ id: "auto", name: "Auto" }]))
                 .filter(t => tq !== q ? (!tq || Logic.score(tq, t.name) > 0) : q.length >= 3 && Logic.score(q, t.name) > 0)
                 .slice(0, tq !== q ? 12 : 2))
            out.push({ title: t.name + (t.id === currentTheme ? "  ✓" : ""), subtitle: t.id === "auto" ? "Osprey Light by day, Osprey Dark at night" : "",
                       icon: "preferences-desktop-theme", kind: "Theme", run: () => Quickshell.execDetached(["osprey-theme", "set", t.id]) })

        for (const p of settingsPages.filter(p => Logic.score(q, p[1]) > 0 || (q.length >= 3 && p[2].split(" ").some(w => w.startsWith(q)))).slice(0, 2))
            out.push({ title: p[1], subtitle: I18n.tr("System Settings"), icon: p[3], kind: "Settings", run: () => Quickshell.execDetached(["osprey-settings", p[0]]) })

        for (const r of installRows(q)) out.push(r)

        for (const f of files)
            out.push({ title: f.split("/").pop(), subtitle: f.replace(Quickshell.env("HOME"), "~"), icon: "text-x-generic", kind: "File",
                       run: () => Quickshell.execDetached(["xdg-open", f]) })
        for (const d of meaning.filter(d => !files.includes(d.path)))
            out.push({ title: d.path.split("/").pop(), subtitle: d.snippet, icon: "x-office-document", kind: "Document",
                       run: () => Quickshell.execDetached(["xdg-open", d.path]) })

        out.push({ title: I18n.tr("Ask AI “%1”", query.trim()), subtitle: "", icon: "starred", kind: "AI", keep: true,
                   run: () => { mode = "ask"; askNow("") } })
        out.push({ title: I18n.tr("Search the web for “%1”", query.trim()), subtitle: "", icon: "web-browser", kind: "Web",
                   run: () => Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(query.trim())]) })
        return out
    }

    function ago(t) {
        const s = Date.now() / 1000 - t
        return s < 60 ? "Just now" : s < 3600 ? Math.round(s / 60) + " min ago" : s < 86400 ? Math.round(s / 3600) + " h ago" : Math.round(s / 86400) + " days ago"
    }
    // Typed into the app that had focus once Spotlight has closed (wtype, so the clipboard is left alone).
    function typeEmoji(e) {
        emojiRecent.recent = [e].concat(emojiRecent.recent.filter(x => x !== e)).slice(0, emojiCols * 2)
        Quickshell.execDetached(["sh", "-c", 'sleep 0.15 && wtype -- "$1"', "sh", e])
    }

    function run(i) {
        const r = results[i]
        if (!r) {
            if (mode === "ask" && !answering && (query.trim() || context || image)) askNow("")
            return
        }
        if (!r.keep) visible = false
        r.run()
    }

    function copyAnswer() { Quickshell.clipboardText = Ai.answer; close() }
    function replaceSelection() {
        Quickshell.clipboardText = Ai.answer
        close()
        paste.restart()
    }
    Timer { id: paste; interval: 200; onTriggered: Hypr.cmd("V") }   // Cmd+V into the app that had the selection

    IpcHandler {
        target: "spotlight"
        function toggle(): void { spot.toggle() }
        function install(): void { if (spot.visible && spot.mode === "install") spot.close(); else spot.open("install") }
        function ask(): void { spot.askSelection() }
        function askImage(path: string): void { spot.askImage(path) }
        // Voice commands: a question (asked right away), or a search.
        function askText(q: string): void { spot.open("ask"); input.text = q; spot.askNow("") }
        function search(q: string): void { spot.open("search"); input.text = q }
        // The Ask Osprey widget: Ask mode with the start of a question typed in, not sent yet.
        function askWith(q: string): void { spot.open("ask"); input.text = q }
        function clipboard(): void { spot.open("clipboard") }
        function emoji(): void { spot.open("emoji") }
    }

    Process {
        id: clipProc
        command: ["osprey-clip", "list", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { spot.clips = JSON.parse(text) } catch (e) { spot.clips = [] } } }
    }
    Process {      // package unicode-data
        id: emojiProc
        command: ["cat", "/usr/share/unicode/emoji/emoji-test.txt"]
        stdout: StdioCollector { onStreamFinished: spot.emojiAll = Logic.parseEmoji(text) }
    }
    FileView {      // recently used emoji, shown first
        path: Quickshell.env("HOME") + "/.local/share/osprey/emoji.json"
        onAdapterUpdated: writeAdapter()
        JsonAdapter {
            id: emojiRecent
            property list<string> recent: []
        }
    }

    Process {
        id: primary
        command: ["wl-paste", "--primary", "--no-newline"]
        stdout: StdioCollector {
            onStreamFinished: {
                spot.open("ask")
                spot.context = text.length > 20000 ? text.slice(0, 20000) : text
            }
        }
    }
    Process {
        id: setsProc
        command: ["osprey-get", "sets", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { spot.sets = JSON.parse(text) } catch (e) {} } }
    }
    Process {
        id: installedProc
        command: ["osprey-get", "list", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const items = JSON.parse(text)
                    spot.catalog = items
                    const m = {}
                    for (const i of items) m[i.id] = i.installed
                    spot.installed = m
                } catch (e) {}
            }
        }
    }

    Process {
        id: themeProc
        command: ["osprey-theme", "list", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { spot.themes = JSON.parse(text) } catch (e) {} } }
    }

    // Search by meaning: a slower, smarter search once the query looks like a description.
    Process {
        id: indexProbe
        command: ["test", "-f", Quickshell.env("HOME") + "/.local/share/osprey/index.npy"]
        onExited: code => spot.hasIndex = code === 0
    }
    Timer {
        id: meaningDebounce
        interval: 450
        onTriggered: {
            meaningProc.running = false
            const q = spot.query.trim()
            if (spot.hasIndex && spot.mode === "search" && q.length >= 8 && q.includes(" ") && !q.startsWith("?")) meaningProc.running = true
        }
    }
    Process {
        id: meaningProc
        command: ["osprey-index", "search", spot.query.trim(), "--json", "-n", "4"]
        stdout: StdioCollector { onStreamFinished: { try { spot.meaning = JSON.parse(text).filter(d => d.score > 0.3) } catch (e) { spot.meaning = [] } } }
    }

    // File search in ~ (fd), debounced, newest query wins.
    Timer {
        id: debounce
        interval: 150
        onTriggered: {
            finder.running = false
            if (spot.mode === "search" && spot.query.trim().length >= 2 && !spot.query.trim().startsWith("?")) finder.running = true
        }
    }
    Process {
        id: finder
        command: ["fdfind", "--ignore-case", "--max-results", "6", "--max-depth", "5", "--type", "f", "--", spot.query.trim(), Quickshell.env("HOME")]
        stdout: StdioCollector { onStreamFinished: spot.files = text.split("\n").filter(Boolean) }
    }

    // Click outside closes.
    MouseArea { anchors.fill: parent; onClicked: spot.close() }

    Rectangle {
        id: box
        x: (parent.width - width) / 2
        y: parent.height * 0.2
        width: 680
        height: search.height + attach.height + (spot.results.length ? (spot.mode === "emoji" ? grid.height : list.height) + 8 : 0) + (spot.answering ? answerView.height + 12 : 0)
        radius: Theme.r(14)
        color: Theme.panel
        border.color: Theme.stroke
        transform: HudReveal { open: spot.visible }
        GlassEdge {}
        MouseArea { anchors.fill: parent }    // swallow clicks inside

        Item {
            id: search
            width: parent.width
            height: 54
            SymIcon {
                x: 18
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: 22
                source: Quickshell.iconPath(({ ask: "starred-symbolic", clipboard: "edit-paste-symbolic", emoji: "face-smile-symbolic",
                                               install: "system-software-install-symbolic" })[spot.mode] ?? "system-search-symbolic", "edit-find")
                opacity: spot.mode === "ask" ? 0.9 : 0.6
            }
            TextInput {
                id: input
                anchors { left: parent.left; leftMargin: 52; right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                color: Theme.text
                selectionColor: Theme.accent
                font { family: Theme.font; pixelSize: Theme.t(22) }
                clip: true
                onTextChanged: { spot.query = text; spot.current = 0; spot.files = []; spot.meaning = []; debounce.restart(); meaningDebounce.restart() }
                Keys.onEscapePressed: spot.mode === "install" ? spot.back() : spot.close()
                Keys.onReturnPressed: e => spot.answering && !Ai.busy && Ai.answer ? spot.copyAnswer() : spot.run(spot.current)
                Keys.onEnterPressed: e => spot.answering && !Ai.busy && Ai.answer ? spot.copyAnswer() : spot.run(spot.current)
                Keys.onUpPressed: spot.current = Math.max(0, spot.current - (spot.mode === "emoji" ? spot.emojiCols : 1))
                Keys.onDownPressed: spot.current = Math.min(spot.results.length - 1, spot.current + (spot.mode === "emoji" ? spot.emojiCols : 1))
                Keys.onTabPressed: spot.current = (spot.current + 1) % Math.max(1, spot.results.length)
                Keys.onPressed: e => {
                    // Backspace in an empty field removes the attachment.
                    if (e.key === Qt.Key_Backspace && !input.text && (spot.context || spot.image)) { spot.context = ""; spot.image = ""; e.accepted = true }
                    // …and in the install menu goes back up a level.
                    else if (e.key === Qt.Key_Backspace && !input.text && spot.mode === "install" && spot.path.length) { spot.back(); e.accepted = true }
                }
                Text {
                    visible: !input.text
                    anchors.verticalCenter: parent.verticalCenter
                    text: spot.mode === "ask" ? (spot.context || spot.image ? "Ask about this, or pick an action" : "Ask anything")
                        : spot.mode === "clipboard" ? (spot.clips.length ? "Search earlier copies" : "Nothing copied yet")
                        : spot.mode === "emoji" ? "Search emoji"
                        : spot.mode === "install" ? (spot.path[0] === "install" && spot.path.length > 1 ? (spot.categoryTitles[spot.path[1]] ?? spot.path[1])
                                                     : spot.path[0] === "install" ? "Choose a category" : spot.path[0] === "sets" ? "Choose a set"
                                                     : spot.path[0] === "remove" ? "Remove an app" : "Install or remove apps, or type a name")
                        : "Search"
                    color: Theme.textDim
                    font: input.font
                }
            }
        }

        // Attached selection or screenshot.
        Item {
            id: attach
            anchors.top: search.bottom
            width: parent.width
            height: spot.context || spot.image ? 40 : 0
            visible: height > 0
            Rectangle {
                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                width: Math.min(chipRow.implicitWidth + 20, parent.width - 28)
                height: 30
                radius: Theme.r(8)
                color: Theme.tile
                RowLayout {
                    id: chipRow
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    spacing: 8
                    Image {
                        visible: spot.image !== ""
                        source: spot.image ? "file://" + spot.image : ""
                        sourceSize: Qt.size(40, 22)
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: 40
                        fillMode: Image.PreserveAspectFit
                    }
                    Text {
                        Layout.maximumWidth: 560
                        text: spot.image ? "Screenshot" : "“" + spot.context.replace(/\s+/g, " ").slice(0, 90) + (spot.context.length > 90 ? "…" : "") + "”"
                        elide: Text.ElideRight
                        color: Theme.textDim
                        font { family: Theme.font; pixelSize: Theme.t(12) }
                    }
                }
            }
        }

        Rectangle {
            visible: spot.results.length > 0 || spot.answering
            anchors.top: attach.bottom
            width: parent.width; height: 1
            color: Theme.stroke
        }

        ListView {
            id: list
            visible: spot.results.length > 0 && spot.mode !== "emoji"
            anchors { top: attach.bottom; topMargin: 4; left: parent.left; right: parent.right; margins: 6 }
            height: Math.min(contentHeight, 420)
            interactive: contentHeight > height
            clip: true
            model: spot.results
            currentIndex: spot.current
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: list.width
                height: 40
                radius: Theme.r(8)
                color: index === spot.current ? Theme.selected : (rowMouse.containsMouse ? Theme.hover : "transparent")
                border.color: index === spot.current ? Theme.selectedEdge : "transparent"
                Text {      // HUD: a chevron marks the chosen row
                    visible: Theme.hud && index === spot.current
                    anchors { left: parent.left; leftMargin: 2; verticalCenter: parent.verticalCenter }
                    text: "›"
                    color: Theme.accent
                    font { family: Theme.display; pixelSize: Theme.t(16) }
                }
                RowLayout {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 12 }
                    spacing: 10
                    Item {      // apps on an Osprey tile; actions, files and settings as plain icons
                        implicitWidth: 28; implicitHeight: 28
                        AppTile {
                            visible: modelData.kind === "Application"
                            size: 28
                            source: visible ? Quickshell.iconPath(modelData.icon || "", "application-x-executable") : ""
                        }
                        SymIcon {
                            visible: modelData.kind !== "Application"
                            anchors.centerIn: parent
                            implicitSize: 26
                            source: visible ? Quickshell.iconPath(modelData.icon || "", "application-x-executable") : ""
                        }
                    }
                    Text {
                        text: modelData.title
                        color: Theme.text
                        elide: Text.ElideRight
                        Layout.maximumWidth: 380
                        font { family: Theme.font; pixelSize: Theme.t(14) }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.subtitle || ""
                        color: Theme.textDim
                        elide: Text.ElideMiddle
                        font { family: Theme.font; pixelSize: Theme.t(12) }
                    }
                    Text {
                        text: modelData.kind
                        color: Theme.textDim
                        font { family: Theme.font; pixelSize: Theme.t(11) }
                    }
                }
                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: spot.run(index)
                }
            }
        }

        // Emoji: a grid; the name of the selected one shows under it.
        GridView {
            id: grid
            visible: spot.mode === "emoji" && spot.results.length > 0
            anchors { top: attach.bottom; topMargin: 6; left: parent.left; right: parent.right; margins: 10 }
            cellWidth: Math.floor(width / spot.emojiCols)
            cellHeight: 50
            height: Math.min(contentHeight, 6 * cellHeight + 26)
            clip: true
            model: visible ? spot.results : []
            currentIndex: spot.current
            onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)
            footer: Item {
                width: grid.width; height: 26
                Text {
                    anchors.centerIn: parent
                    text: spot.results[spot.current]?.title ?? ""
                    color: Theme.textDim
                    font { family: Theme.font; pixelSize: Theme.t(12) }
                }
            }
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: grid.cellWidth; height: grid.cellHeight
                radius: Theme.r(8)
                color: index === spot.current ? Theme.accent : (cellMouse.containsMouse ? Theme.hover : "transparent")
                Text {
                    anchors.centerIn: parent
                    text: modelData.glyph
                    font { family: "Noto Color Emoji"; pixelSize: Theme.t(28) }
                }
                MouseArea {
                    id: cellMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: spot.current = index
                    onClicked: spot.run(index)
                }
            }
        }

        // The answer, streamed in.
        ColumnLayout {
            id: answerView
            visible: spot.answering
            anchors { top: attach.bottom; topMargin: 12; left: parent.left; right: parent.right; leftMargin: 20; rightMargin: 20 }
            height: implicitHeight + 16
            spacing: 10

            Text {
                text: Ai.busy && !Ai.answer ? "Thinking…" : Ai.source
                color: Theme.textDim
                font { family: Theme.font; pixelSize: Theme.t(11); weight: Font.DemiBold }
            }
            Flickable {
                Layout.fillWidth: true
                implicitHeight: Math.min(answerText.implicitHeight, 380)
                contentHeight: answerText.implicitHeight
                clip: true
                visible: Ai.answer !== ""
                onContentHeightChanged: if (Ai.busy) contentY = Math.max(0, contentHeight - height)
                TextEdit {
                    id: answerText
                    width: parent.width
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.MarkdownText
                    text: Ai.answer
                    color: Theme.text
                    selectionColor: Theme.accent
                    font { family: Theme.font; pixelSize: Theme.t(14) }
                }
            }
            Text {
                visible: Ai.error !== ""
                Layout.fillWidth: true
                text: Ai.error
                wrapMode: Text.Wrap
                color: Theme.red
                font { family: Theme.font; pixelSize: Theme.t(13) }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                PushButton { visible: Ai.needsSetup; text: I18n.tr("API Keys"); onClicked: { spot.close(); Quickshell.execDetached(["osprey-terminal", "--title", "API Keys", "--", "osprey-agent", "keys"]) } }
                PushButton { visible: Ai.needsSetup; text: I18n.tr("Install Local AI"); onClicked: { spot.close(); Quickshell.execDetached(["osprey-get", "install", "ollama"]) } }
                PushButton { visible: Ai.busy; text: I18n.tr("Stop"); onClicked: Ai.stop() }
                Item { Layout.fillWidth: true }
                PushButton { visible: !Ai.busy && Ai.answer !== "" && spot.context !== ""; text: I18n.tr("Replace Selection"); onClicked: spot.replaceSelection() }
                PushButton { visible: !Ai.busy && Ai.answer !== ""; text: I18n.tr("Copy"); primary: true; onClicked: spot.copyAnswer() }
            }
        }
    }
}
