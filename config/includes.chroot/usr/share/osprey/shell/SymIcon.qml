import QtQuick
import QtQuick.Effects
import Quickshell.Widgets

// A monochrome ("symbolic") icon recoloured to `color`, so it reads in both light and dark mode.
// Full-colour icons (anything without "symbolic" in its name) are left as they are, except in HUD themes,
// which recolour them in the accent too (keeping their shading). Photos: set hudTint false.
IconImage {
    id: icon
    property color color: Theme.hud ? Theme.accent : Theme.text
    property bool hudTint: true
    readonly property bool symbolic: String(source).indexOf("symbolic") >= 0
    layer.enabled: symbolic || (Theme.hud && hudTint)
    layer.effect: MultiEffect {
        colorization: 1.0
        colorizationColor: icon.symbolic ? icon.color : Theme.accent
        brightness: icon.symbolic ? 1.0 : 0.15
    }
}
