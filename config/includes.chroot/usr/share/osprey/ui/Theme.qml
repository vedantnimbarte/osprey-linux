pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Look of Osprey's windowed apps (System Settings, App Store), matching the shell's Theme.
// `prefs` is ~/.config/osprey/settings.json, reloaded live; change it with set(), which goes through
// `osprey-settings set` so keys this app doesn't know about are kept.
Singleton {
    id: theme

    // Current theme (~/.config/osprey/theme.json, written by osprey-theme).
    readonly property var c: look.colors
    readonly property bool dark: look.dark
    readonly property string themeId: look.id
    readonly property var themeWallpapers: look.wallpapers
    function a(color, alpha) { const q = Qt.lighter(color, 1.0); return Qt.rgba(q.r, q.g, q.b, alpha) }

    readonly property color text: c.foreground
    // Accessibility › Increase contrast and Text size apply to Osprey's apps too.
    readonly property bool contrast: prefs.increaseContrast
    // HUD themes (style "hud", Arc HUD) dress the apps like the shell: square outlined controls, capital
    // headings, icons in the accent. Increase contrast turns it off. A font that runs small scales up (fontScale).
    readonly property bool hud: look.style.hud === true && !contrast
    readonly property real spread: hud ? 1.2 : 0          // letter spacing for capital labels
    readonly property string display: look.style.displayFont ?? font
    readonly property real textScale: (prefs.textScale > 0 ? prefs.textScale : 1) * (look.style.fontScale ?? 1)
    function t(px) { return Math.round(px * textScale) }
    readonly property color textDim: a(c.foreground, contrast ? 0.85 : 0.55)
    readonly property color accent: c.accent
    // Text/icons on an accent fill: white on deep accents, the theme's background on pastel ones.
    readonly property color onAccent: lum(c.accent) > 0.55 ? c.background : "white"
    // A chosen item (sidebar page, selected row, on toggle): a solid accent fill, or in HUD themes an accent
    // wash with an accent outline (selectedEdge); its text stays light (selectedText), which reads better than accent.
    readonly property color selected: hud ? a(c.accent, 0.2) : c.accent
    readonly property color selectedEdge: hud ? c.accent : "transparent"
    readonly property color selectedText: hud ? c.foreground : onAccent
    function lum(color) { const q = Qt.lighter(color, 1.0); return 0.299 * q.r + 0.587 * q.g + 0.114 * q.b }
    readonly property color red: c.red
    readonly property color green: c.green
    readonly property color window: c.background
    readonly property color sidebar: hud ? a(c.background, 0.92) : a(c.surface, contrast ? 1 : 0.86)
    readonly property color group: hud ? a(c.accent, 0.04) : dark ? a(c.foreground, 0.05) : Qt.lighter(c.surface, 1.03)
    readonly property color field: hud ? a(c.background, 0.8) : dark ? a(c.foreground, 0.08) : Qt.lighter(c.surface, 1.03)
    readonly property color track: hud ? a(c.accent, 0.15) : a(c.foreground, dark ? 0.16 : 0.12)
    readonly property color hover: hud ? a(c.accent, 0.12) : a(c.foreground, dark ? 0.08 : 0.06)
    readonly property color stroke: hud ? a(c.accent, 0.4) : a(c.foreground, contrast ? 0.45 : 0.10)

    readonly property string font: look.style.font ?? "Inter"
    function r(n) { return Math.round(n * (look.style.radius ?? 12) / 12) }
    readonly property string share: "/usr/share/osprey"
    readonly property string shareUrl: "file:///usr/share/osprey"
    readonly property string home: Quickshell.env("HOME")

    readonly property alias prefs: prefs

    // Save one setting (any JSON value). The shell and Hyprland pick it up by themselves.
    function set(key, value) {
        prefs[key] = value     // show it now; the file watcher confirms it
        Quickshell.execDetached(["osprey-settings", "set", key, JSON.stringify(value)])
    }
    // Merge into an object-valued setting, e.g. setIn("nightShift", "enabled", true).
    function setIn(key, field, value) {
        const o = Object.assign({}, prefs[key] || {})
        o[field] = value
        set(key, o)
    }
    // What the administrator turned off in /etc/osprey/policy.json (osprey-policy). The commands check it too;
    // here it's for saying so instead of offering what won't work. Missing keys are allowed.
    property var policy: ({})
    function allows(key) { return policy[key] !== false }
    FileView {
        path: "/etc/osprey/policy.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { theme.policy = JSON.parse(text()) } catch (e) { theme.policy = {} } }
        onLoadFailed: theme.policy = {}
    }

    function sh(cmd) { Quickshell.execDetached(["sh", "-c", cmd]) }
    function terminal(title, cmd) { Quickshell.execDetached(["osprey-terminal", "--title", title, "--hold", "--", "sh", "-c", cmd]) }

    FileView {
        path: theme.home + "/.config/osprey/theme.json"
        watchChanges: true
        onFileChanged: reload()
        JsonAdapter {
            id: look
            property string id: "osprey-dark"
            property bool dark: true
            property var wallpapers: []
            property var colors: ({ background: "#1c1c1e", surface: "#2c2c2e", foreground: "#f5f5f7", muted: "#8e8e93",
                                    accent: "#0a84ff", red: "#ff453a", green: "#32d74b", yellow: "#ffd60a" })
            property var style: ({ radius: 12, font: "Inter" })
        }
    }

    FileView {
        path: theme.home + "/.config/osprey/settings.json"
        watchChanges: true
        onFileChanged: reload()
        JsonAdapter {
            id: prefs
            property string theme: ""
            property string wallpaper: "default"
            property string wallpaperRotate: "off"
            property string windows: "floating"
            property string cmdKey: "super"
            property bool naturalScroll: true
            property bool tapToClick: true
            property real pointerSpeed: 0
            property int repeatRate: 40
            property int repeatDelay: 300
            property var monitors: []
            property var hotCorners: ({})
            property var nightShift: ({})
            property var focus: ({})
            property string updates: "standard"
            property string agent: "claude"
            property string aiBackend: "auto"
            property string aiModel: "claude-opus-5-5"
            property string aiLocalModel: "gemma3:4b"
            property string dictationModel: "base"
            property string dictationLanguage: "auto"
            property string agentMemory: "80%"
            property string agentCpu: ""
            property string agentNetwork: "all"
            property bool mcp: true
            property string terminal: "ptyxis"
            property var widgets: ({})       // desktop widgets (Widgets page)
            property bool desktopFiles: true // Desktop & Dock: the Desktop folder's files on the desktop
            property int dockSize: 50        // Desktop & Dock: icon size 32–80
            property real dockMagnify: 0.55  // 0 = off
            property bool dockAutohide: false
            property string dockPosition: "bottom"
            // Accessibility
            property bool reduceMotion: false
            property bool uiSounds: false     // Sound › Interface sounds (HUD themes)
            property real textScale: 1
            property bool increaseContrast: false
            property bool osk: false
            property bool autoRotate: true
            property var inputMethods: []
            property bool screenReader: false
            property real zoom: 1
            property bool zoomKeys: false
            // Keyboard shortcuts changed in Settings > Keyboard: {"copy": {"keys": "SUPER + K", "off": true}}
            property var shortcuts: ({})
            property int cursorSize: 24
            // Date & Time (read by the menu bar clock)
            property bool clock24: false
            property bool menuBarDate: true
            // Notifications per app, learned as they arrive: {"firefox": {"name", "allow", "banners", "sound"}}
            property var notifyApps: ({})
            // Files: {"view": "grid"|"list", "sort": "name"|"date"|"size"|"kind", "desc", "hidden"}
            property var files: ({})
        }
    }
}
