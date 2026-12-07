import QtQuick

// Rounded dialog button; `primary` is the blue default button.
Rectangle {
    id: btn
    property string text
    property bool primary: false
    signal clicked()
    implicitWidth: label.implicitWidth + 28
    implicitHeight: 28
    radius: Theme.r(7)
    color: primary ? (mouse.pressed ? Qt.darker(Theme.selected, 1.2) : Theme.selected) : (mouse.pressed ? Theme.hover : Theme.tile)
    border.color: Theme.hud ? (primary ? Theme.selectedEdge : Theme.stroke) : "transparent"
    Text {
        id: label
        anchors.centerIn: parent
        text: btn.text
        color: btn.primary && Theme.hud ? Theme.selectedText : Theme.text
        font { family: Theme.font; pixelSize: Theme.t(13); weight: btn.primary ? Font.DemiBold : Font.Normal; capitalization: Theme.hud ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.spread }
    }
    MouseArea { id: mouse; anchors.fill: parent; onClicked: btn.clicked() }
}
