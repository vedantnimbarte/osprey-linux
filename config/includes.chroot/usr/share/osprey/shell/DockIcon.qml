import QtQuick

// One dock tile: icon, running dot, name label on hover, bounce while launching.
// The tile is a fixed-depth slot; the icon sits on the screen-edge side and grows away from it.
Item {
    id: tile
    property real size: Theme.dockIcon
    property string source
    property string label
    property bool running: false
    readonly property string edge: Theme.dockEdge       // bottom | left | right
    readonly property bool vertical: edge !== "bottom"
    property real hop: 0                                // bounce distance, away from the edge
    default property alias overlay: face.data     // extra content drawn over the icon
    signal clicked()
    signal rightClicked()

    function bounce() { bounceAnim.restart() }

    width: vertical ? Theme.dockIcon * 1.6 : size
    height: vertical ? size : Theme.dockIcon * 1.6

    Item {
        id: face
        width: tile.size
        height: tile.size
        x: tile.edge === "left" ? 0 : tile.edge === "right" ? tile.width - width : 0
        y: tile.vertical ? 0 : tile.height - height
        transform: Translate {
            x: tile.edge === "left" ? tile.hop : tile.edge === "right" ? -tile.hop : 0
            y: tile.vertical ? 0 : -tile.hop
        }

        AppTile {
            visible: tile.source !== ""
            size: tile.size
            source: tile.source
        }
    }

    SequentialAnimation {
        id: bounceAnim
        loops: 2
        NumberAnimation { target: tile; property: "hop"; to: Theme.dockIcon * 0.4; duration: 280; easing.type: Easing.OutQuad }
        NumberAnimation { target: tile; property: "hop"; to: 0; duration: 280; easing.type: Easing.InQuad }
    }

    Rectangle {
        visible: tile.running
        x: tile.edge === "left" ? -6 : tile.edge === "right" ? tile.width + 2 : (tile.width - width) / 2
        y: tile.vertical ? (tile.height - height) / 2 : tile.height + 2
        // A dot, or in HUD themes a short accent line.
        width: Theme.hud && !tile.vertical ? tile.size * 0.5 : 4
        height: Theme.hud && tile.vertical ? tile.size * 0.5 : Theme.hud ? 2 : 4
        radius: Theme.hud ? 0 : 2
        color: Theme.hud ? Theme.accent : Theme.text
        opacity: Theme.hud ? 1 : 0.8
    }

    Rectangle {
        visible: mouse.containsMouse && tile.label !== ""
        x: tile.edge === "left" ? face.x + face.width + 8 : tile.edge === "right" ? face.x - width - 8 : face.x + (face.width - width) / 2
        y: tile.vertical ? face.y + (face.height - height) / 2 : face.y - height - 8
        width: name.width + 18
        height: 24
        radius: Theme.r(7)
        color: Theme.panel
        border.color: Theme.stroke
        Text {
            id: name
            anchors.centerIn: parent
            width: Math.min(implicitWidth, 220)     // long window titles, mostly beside a side dock
            elide: Text.ElideRight
            text: tile.label
            color: Theme.text
            font { family: Theme.font; pixelSize: Theme.t(12); capitalization: Theme.hud ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.spread }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: face
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: m => m.button === Qt.RightButton ? tile.rightClicked() : tile.clicked()
    }
}
