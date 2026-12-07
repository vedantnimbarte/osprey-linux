import QtQuick
import QtQuick.Effects

// An app icon on an Osprey tile: a rounded tile tinted by the theme, a light top edge and a soft
// drop shadow, with the app's icon inside. Gives every icon the same shape, whatever the icon theme.
// HUD themes: a square outlined slot instead, and the icon recoloured in the accent (its shading kept).
Item {
    id: t
    property string source
    property real size: 48
    width: size
    height: size

    Rectangle {     // shadow (cheap: an offset, faded copy of the tile)
        visible: !Theme.hud
        anchors.fill: tile
        anchors.topMargin: t.size * 0.05
        anchors.bottomMargin: -t.size * 0.05
        radius: tile.radius
        color: "black"
        opacity: Theme.dark ? 0.35 : 0.14
    }
    Rectangle {
        id: tile
        anchors.fill: parent
        radius: Theme.hud ? 0 : t.size * 0.3
        gradient: Theme.hud ? null : tileGradient
        color: Theme.tile
        border.width: 1
        border.color: Theme.hud ? Theme.stroke : Theme.tileEdge
        Gradient {
            id: tileGradient
            GradientStop { position: 0; color: Theme.tileTop }
            GradientStop { position: 1; color: Theme.tileBottom }
        }
    }
    Image {
        anchors.centerIn: parent
        width: t.size * (Theme.hud ? 0.62 : 0.7)
        height: width
        visible: t.source !== ""
        source: t.source
        sourceSize: Qt.size(128, 128)
        smooth: true
        mipmap: true
        layer.enabled: Theme.hud
        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent; brightness: 0.15 }
    }
}
