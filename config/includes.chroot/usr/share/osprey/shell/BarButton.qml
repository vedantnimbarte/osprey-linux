import QtQuick
import QtQuick.Shapes
import Quickshell.Widgets

// A clickable menu-bar item: text and/or icon, highlighted while its menu is open.
Item {
    id: btn
    property string text
    property string icon            // image path/url
    property int iconSize: 16
    property bool bold: false
    property string family: Theme.font
    property bool tab: false            // HUD themes: an angled tab behind it (the app name)
    property bool highlighted: false
    readonly property bool hovered: mouse.containsMouse
    signal clicked(var mouse)
    signal entered()

    implicitWidth: row.implicitWidth + 16
    implicitHeight: Theme.barHeight

    Rectangle {
        anchors { fill: parent; topMargin: 3; bottomMargin: 3 }
        radius: Theme.r(6)
        color: btn.highlighted ? Theme.hover : "transparent"
        border.color: btn.highlighted && Theme.hud ? Theme.stroke : "transparent"
    }
    Shape {
        id: tabShape
        visible: Theme.hud && btn.tab
        anchors { fill: parent; topMargin: 4; bottomMargin: 4 }
        ShapePath {
            fillColor: Theme.selected
            strokeColor: Theme.accent
            strokeWidth: 1
            startX: 7; startY: 0
            PathLine { x: tabShape.width; y: 0 }
            PathLine { x: tabShape.width - 7; y: tabShape.height }
            PathLine { x: 0; y: tabShape.height }
            PathLine { x: 7; y: 0 }
        }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        SymIcon {
            visible: btn.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            implicitSize: btn.iconSize
            source: btn.icon
        }
        Text {
            visible: btn.text !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: btn.text
            color: btn.tab && Theme.hud ? Theme.accent : Theme.text
            font { family: btn.family; pixelSize: Theme.fontSize; weight: btn.bold ? Font.Bold : Font.Medium; capitalization: Theme.hud ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.spread }
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: m => btn.clicked(m)
        onEntered: btn.entered()
    }
}
