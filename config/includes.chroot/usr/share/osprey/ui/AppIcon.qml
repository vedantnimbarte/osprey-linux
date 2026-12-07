import QtQuick

// macOS Settings-style icon: a white symbol on a coloured rounded square. HUD themes: an accent symbol in a
// square outline instead (the colour stays underneath, covered).
Rectangle {
    property string name
    property int size: 22
    implicitWidth: size
    implicitHeight: size
    radius: Theme.hud ? 0 : size * 0.26
    Rectangle {
        visible: Theme.hud
        anchors.fill: parent
        color: Qt.tint(Theme.window, Theme.a(Theme.accent, 0.12))
        border.color: Theme.stroke
    }
    Icon {
        anchors.centerIn: parent
        implicitSize: Math.round(parent.size * 0.66)
        name: parent.name
        color: Theme.hud ? Theme.accent : "white"
    }
}
