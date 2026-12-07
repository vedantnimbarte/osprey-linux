import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets

// An icon by theme name. Symbolic icons are recoloured to `color` so they read in light and dark; in HUD
// themes colour icons are recoloured in the accent too (keeping their shading), unless hudTint is false.
IconImage {
    id: icon
    property string name
    property color color: Theme.hud ? Theme.accent : Theme.text
    property bool hudTint: true
    readonly property bool symbolic: name.indexOf("symbolic") >= 0
    implicitSize: 16
    source: name.startsWith("/") ? "file://" + name : Quickshell.iconPath(name, "application-x-executable")
    layer.enabled: symbolic || (Theme.hud && hudTint)
    layer.effect: MultiEffect {
        colorization: 1.0
        colorizationColor: icon.symbolic ? icon.color : Theme.accent
        brightness: icon.symbolic ? 1.0 : 0.15
    }
}
