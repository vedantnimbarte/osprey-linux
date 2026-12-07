import QtQuick

// Osprey signature: a hairline of light along the top of a glass panel, fading out toward the corners.
// HUD themes draw instead: scanlines, a faint inner glow, brackets on two corners and angled marks on the
// other two. Put it inside the panel's background Rectangle, before the panel's content.
Item {
    id: edge
    anchors.fill: parent
    readonly property real inset: (parent.radius ?? 12) + 2

    Rectangle {
        visible: !Theme.hud
        anchors { top: parent.top; topMargin: 1; left: parent.left; right: parent.right; leftMargin: edge.inset; rightMargin: edge.inset }
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.5; color: Theme.edge }
            GradientStop { position: 1; color: "transparent" }
        }
    }

    Loader {
        anchors.fill: parent
        active: Theme.hud
        sourceComponent: Item {
            Image {
                anchors { fill: parent; margins: 1 }
                source: Theme.shareUrl + "/hud/scanline.png"
                fillMode: Image.Tile
                smooth: false
            }
            Rectangle {
                anchors { fill: parent; margins: 1 }
                color: "transparent"
                border { color: Theme.glow; width: 3 }
            }
            // Brackets: top left and bottom right.
            Repeater {
                model: [[0, 0], [1, 1]]
                Item {
                    required property var modelData
                    width: 14; height: 14
                    x: modelData[0] ? parent.width - width : 0
                    y: modelData[1] ? parent.height - height : 0
                    Rectangle { width: parent.width; height: 2; y: parent.modelData[1] ? parent.height - 2 : 0; color: Theme.accent }
                    Rectangle { width: 2; height: parent.height; x: parent.modelData[0] ? parent.width - 2 : 0; color: Theme.accent }
                }
            }
            // Angled marks: top right and bottom left, like a cut corner.
            Repeater {
                model: [[1, 0], [0, 1]]
                Rectangle {
                    required property var modelData
                    width: 12; height: 2
                    color: Theme.accent
                    rotation: 45
                    antialiasing: true
                    x: modelData[0] ? parent.width - width + 2 : -2
                    y: modelData[1] ? parent.height - 6 : 4
                }
            }
        }
    }
}
