import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

// Control Center toggle: round icon (blue when on), title and status line.
// Clicking the icon toggles; clicking the rest opens details (e.g. the Wi-Fi list).
Rectangle {
    id: t
    property string icon
    property string title
    property string subtitle
    property bool on: false
    signal toggled()
    signal opened()

    implicitHeight: 52
    radius: Theme.r(12)
    color: Theme.tile
    border.color: Theme.hud ? Theme.stroke : "transparent"

    MouseArea { anchors.fill: parent; onClicked: t.opened() }

    RowLayout {
        anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
        spacing: 8
        Rectangle {
            implicitWidth: 32; implicitHeight: 32; radius: Theme.hud ? 0 : 16
            color: t.on ? Theme.selected : Theme.hover
            border.color: t.on ? Theme.selectedEdge : "transparent"
            SymIcon { anchors.centerIn: parent; implicitSize: 16; source: t.icon; color: t.on ? Theme.selectedText : Theme.text }
            MouseArea { anchors.fill: parent; onClicked: t.toggled() }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Text {
                Layout.fillWidth: true
                text: t.title
                color: Theme.text
                elide: Text.ElideRight
                font { family: Theme.font; pixelSize: Theme.t(12); weight: Font.DemiBold; capitalization: Theme.hud ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.spread / 3 }
            }
            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: t.subtitle
                color: Theme.textDim
                elide: Text.ElideRight
                font { family: Theme.font; pixelSize: Theme.t(11) }
            }
        }
    }
}
