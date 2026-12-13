import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"

// Accessibility: motion, text size, contrast, the Orca screen reader, Sticky Keys and Slow Keys, zoom and pointer size.
// Hyprland reads reduceMotion, zoom and cursorSize (osprey.lua); GTK apps get the matching gsettings.
Page {
    id: page
    title: I18n.tr("Accessibility")

    readonly property var p: Theme.prefs
    property bool orcaRunning: false

    function gset(schema, key, value) { Quickshell.execDetached(["gsettings", "set", schema, key, String(value)]) }

    Process { id: orcaProbe; running: true; command: ["pgrep", "-x", "orca"]; onExited: code => page.orcaRunning = code === 0 }
    Timer { id: reprobe; interval: 1500; onTriggered: orcaProbe.running = true }

    // Sticky Keys and Slow Keys are system-wide (keyd, through settings-root): the state is the first line
    // of /etc/keyd/osprey-a11y.conf, "# osprey-a11y sticky=on|off slow=MS".
    property string keyd: ""
    readonly property bool sticky: /sticky=on/.test(keyd)
    readonly property int slow: Number((/slow=(\d+)/.exec(keyd) || [0, 0])[1])
    Process {
        id: keydProbe
        running: true
        command: ["sh", "-c", "head -1 /etc/keyd/osprey-a11y.conf 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: page.keyd = text }
    }
    Command { id: keydHelper; onDone: keydProbe.running = true }

    function screenReader(on) {
        Theme.set("screenReader", on)
        gset("org.gnome.desktop.a11y.applications", "screen-reader-enabled", on)
        // Same name as Orca's own login item in /etc/xdg/autostart, so this file wins either way.
        const file = Theme.home + "/.config/autostart/orca-autostart.desktop"
        const entry = "[Desktop Entry]\nType=Application\nName=Orca Screen Reader\nExec=orca --replace\nNoDisplay=true\n" + (on ? "" : "Hidden=true\n")
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$(dirname "$1")" && printf %s "$2" > "$1"; if [ "$3" = on ]; then setsid orca --replace >/dev/null 2>&1 & else pkill -x orca; fi',
                                 "sh", file, entry, on ? "on" : "off"])
        reprobe.restart()
    }

    Header { text: I18n.tr("Vision") }
    Group {
        SRow {
            label: I18n.tr("Screen reader")
            icon: "audio-speakers-symbolic"
            detail: I18n.tr("Orca reads out what's on the screen and lets you use the computer with the keyboard. Starts at login while on.")
                    + (page.orcaRunning ? " Running now." : "")
            Toggle { checked: page.p.screenReader || page.orcaRunning; onToggled: on => page.screenReader(on) }
        }
        SRow {
            label: I18n.tr("Text size")
            detail: I18n.tr("Text in apps and the desktop.")
            Segmented {
                options: [[1, "Default"], [1.15, "Large"], [1.3, "Larger"], [1.5, "Largest"]]
                value: page.p.textScale
                onPicked: v => { Theme.set("textScale", v); page.gset("org.gnome.desktop.interface", "text-scaling-factor", v) }
            }
        }
        SRow {
            label: I18n.tr("Increase contrast")
            detail: I18n.tr("Stronger colours and outlines in apps.")
            Toggle {
                checked: page.p.increaseContrast
                onToggled: on => {
                    Theme.set("increaseContrast", on)
                    page.gset("org.gnome.desktop.a11y.interface", "high-contrast", on)       // GTK 4 apps
                    page.gset("org.gnome.desktop.interface", "gtk-theme",                     // GTK 3 apps
                              on ? (Theme.dark ? "HighContrastInverse" : "HighContrast") : (Theme.dark ? "Adwaita-dark" : "Adwaita"))
                }
            }
        }
        SRow {
            label: I18n.tr("Pointer size")
            Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Normal"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
            SliderControl {
                from: 24; to: 96; stepSize: 8
                value: page.p.cursorSize
                onReleased: v => {
                    const n = Math.round(v)
                    Theme.set("cursorSize", n)
                    Quickshell.execDetached(["hyprctl", "setcursor", "Bibata-Modern-Classic", String(n)])
                    page.gset("org.gnome.desktop.interface", "cursor-size", n)
                }
            }
            Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Large"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
        }
    }

    Header { text: I18n.tr("Keyboard") }
    Group {
        SRow {
            label: I18n.tr("Sticky Keys")
            detail: I18n.tr("Press a modifier key such as Shift or ⌘, then the other key, instead of holding them together. Press it twice to keep it down; once more to let go.")
            Toggle { checked: page.sticky; enabled: !keydHelper.running; onToggled: on => keydHelper.root(["sticky-keys", on ? "on" : "off"]) }
        }
        SRow {
            label: I18n.tr("Slow Keys")
            detail: I18n.tr("A key counts only once it has been held down for a moment, so brief accidental presses are ignored.")
            Segmented {
                options: [[0, I18n.tr("Off")], [300, I18n.tr("Short")], [600, I18n.tr("Medium")], [1000, I18n.tr("Long")]]
                value: page.slow
                onPicked: v => { if (v !== page.slow && !keydHelper.running) keydHelper.root(["slow-keys", v ? String(v) : "off"]) }
            }
        }
    }
    Caption { visible: keydHelper.error !== ""; text: keydHelper.error; color: Theme.red }
    Caption { text: I18n.tr("Sticky Keys and Slow Keys work on every keyboard, for every account and on the login screen. Holding Backspace, Escape and Enter together turns them off until the computer restarts. Bounce Keys isn't available.") }

    Header { text: I18n.tr("Touch") }
    Group {
        SRow {
            label: I18n.tr("On-screen keyboard")
            icon: "input-keyboard-symbolic"
            detail: I18n.tr("A keyboard on the screen, for tablets and touchscreens. The keyboard button in the menu bar shows and hides it.")
            Toggle {
                checked: page.p.osk
                onToggled: on => {
                    Theme.set("osk", on)
                    Theme.sh(on ? "pgrep -x wvkbd-mobintl || setsid osprey-osk --hidden >/dev/null 2>&1 &" : "pkill -x wvkbd-mobintl")
                }
            }
        }
    }

    Header { text: I18n.tr("Zoom") }
    Group {
        SRow {
            label: I18n.tr("Zoom")
            detail: page.p.zoom > 1 ? "Magnified " + page.p.zoom + "×, following the pointer." : "Off"
            Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Off"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
            SliderControl { from: 1; to: 4; stepSize: 0.25; value: page.p.zoom; onReleased: v => Theme.set("zoom", Math.round(v * 4) / 4) }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "4×"; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
        }
        SRow {
            label: I18n.tr("Use keyboard shortcuts to zoom")
            detail: I18n.tr("Zoom in and out from the keyboard. The keys are listed under Keyboard › Keyboard Shortcuts.")
            Toggle { checked: page.p.zoomKeys; onToggled: on => Theme.set("zoomKeys", on) }
        }
    }

    Header { text: I18n.tr("Motion") }
    Group {
        SRow {
            label: I18n.tr("Reduce motion")
            detail: I18n.tr("Windows, desktops and menus appear without animating.")
            Toggle {
                checked: page.p.reduceMotion
                onToggled: on => { Theme.set("reduceMotion", on); page.gset("org.gnome.desktop.interface", "enable-animations", !on) }
            }
        }
    }
}
