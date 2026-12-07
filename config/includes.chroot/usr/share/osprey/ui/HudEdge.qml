import QtQuick

// HUD themes: brackets on two corners of a box and angled marks on the other two, as on the shell's panels.
// Put it inside the box's Rectangle, before its content. Draws nothing in other themes.
Item {
    anchors.fill: parent
    visible: Theme.hud
    Repeater {
        model: [[0, 0], [1, 1]]
        Item {
            required property var modelData
            width: 12; height: 12
            x: modelData[0] ? parent.width - width : 0
            y: modelData[1] ? parent.height - height : 0
            Rectangle { width: parent.width; height: 2; y: parent.modelData[1] ? parent.height - 2 : 0; color: Theme.accent }
            Rectangle { width: 2; height: parent.height; x: parent.modelData[0] ? parent.width - 2 : 0; color: Theme.accent }
        }
    }
    Repeater {
        model: [[1, 0], [0, 1]]
        Rectangle {
            required property var modelData
            width: 10; height: 2
            color: Theme.accent
            rotation: 45
            antialiasing: true
            x: modelData[0] ? parent.width - width + 2 : -2
            y: modelData[1] ? parent.height - 5 : 3
        }
    }
}
