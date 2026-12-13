pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd

// Choices made in the first-boot Setup Assistant, and applying them (root helper, then sign-in).
Singleton {
    id: root

    property string fullName: ""
    property string userName: ""
    property string password: ""
    property bool autologin: false
    property string timezone: "UTC"

    // A separate administrator account ("admin"): the person's account is then a standard one. Off by default;
    // always on in the Secure edition (setup-helper refuses without it there).
    readonly property bool secure: edition.text().trim() === "secure"
    FileView { id: edition; path: "/etc/osprey/edition"; blockLoading: true; printErrors: false }
    property bool separateAdmin: false
    readonly property bool adminAccount: separateAdmin || secure
    property string adminPassword: ""
    readonly property int minAdminPassword: 8

    property string theme: "osprey-dark"      // a theme id from `osprey-theme list`, or "auto"
    property var themes: []                 // osprey-theme list --json
    readonly property var current: themes.find(t => t.id === (theme === "auto" ? "osprey-dark" : theme))
    readonly property color accent: current?.colors.accent ?? "#0a84ff"
    readonly property string wallpaper: current?.wallpapers[0] ?? "/usr/share/osprey/wallpapers/default.jpg"
    property string windows: "floating"    // floating | tiling
    property string cmdKey: "super"        // super | alt
    property bool naturalScroll: true
    property var apps: []
    property bool dev: false                // Developer Tools bundle
    property string agent: "claude"         // default coding agent
    property var keys: ({})                 // API keys, moved into the keyring at first login
    property string gitName: ""
    property string gitEmail: ""
    property bool sshKey: false             // make ~/.ssh/id_ed25519

    readonly property var devBundle: ["dev-tools", "mise", "node", "uv", "docker", "lazydocker"]

    property bool working: false
    property string error: ""

    // "Ada Lovelace" -> "ada"
    function suggestName(full) {
        const first = (full.trim().split(/\s+/)[0] || "").toLowerCase().normalize("NFD").replace(/[^a-z0-9]/g, "")
        return /^[a-z]/.test(first) ? first.slice(0, 32) : (first ? "u" + first : "")
    }
    function toggleApp(id) { apps = apps.includes(id) ? apps.filter(a => a !== id) : apps.concat([id]) }
    // A ready-made set (sets.json) is all of its apps.
    function setOn(items) { return items.every(i => apps.includes(i)) }
    function toggleSet(items) { apps = setOn(items) ? apps.filter(a => !items.includes(a)) : apps.concat(items.filter(i => !apps.includes(i))) }
    // The first agent picked becomes the default; removing the default passes it to the next one.
    readonly property var agentIds: ({ "claude-code": "claude", "codex": "codex", "gemini-cli": "gemini", "opencode": "opencode" })
    function toggleAgent(id, name) {
        toggleApp(id)
        const picked = apps.filter(a => agentIds[a])
        if (apps.includes(id) && picked.length === 1) agent = name
        else if (!apps.includes(id) && agent === name) agent = picked.length ? agentIds[picked[0]] : "claude"
    }

    Process {
        running: true
        command: ["osprey-theme", "list", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { root.themes = JSON.parse(text) } catch (e) {} } }
    }

    function apply() {
        error = ""
        working = true
        helper.running = true
    }

    Process {
        id: helper
        command: ["sudo", "-n", "/usr/lib/osprey/setup-helper", "apply"]
        stdinEnabled: true
        onStarted: {
            write(JSON.stringify({
                user: { name: root.userName, fullName: root.fullName, password: root.password, autologin: root.autologin },
                admin: root.adminAccount ? { password: root.adminPassword } : null,
                timezone: root.timezone,
                prefs: { theme: root.theme, windows: root.windows, cmdKey: root.cmdKey, naturalScroll: root.naturalScroll, agent: root.agent },
                apps: (root.dev ? root.devBundle : []).concat(root.apps),
                keys: root.keys,
                git: { name: root.gitName, email: root.gitEmail, sshKey: root.sshKey },
            }) + "\n")
        }
        stdout: SplitParser {
            onRead: line => {
                let r
                try { r = JSON.parse(line) } catch (e) { return }
                if (r.error) { root.error = r.error; root.working = false }
                if (r.done) Greetd.createSession(root.userName)
            }
        }
        onExited: code => { if (code !== 0 && !root.error) { root.error = "Setup couldn't save your settings."; root.working = false } }
    }

    // Sign straight into the new account.
    Connections {
        target: Greetd
        function onAuthMessage(message, error, responseRequired, echoResponse) {
            if (responseRequired) Greetd.respond(root.password)
        }
        function onAuthFailure(message) { root.error = "Your account was created, but signing in failed: " + message; root.working = false }
        // greetd joins this argv with spaces and runs it via `sh -c "exec …"`: no nested shells or quoting.
        function onReadyToLaunch() { Greetd.launch(["systemd-cat", "-t", "hyprland", "start-hyprland"]) }
        function onError(message) { root.error = message; root.working = false }
    }
}
