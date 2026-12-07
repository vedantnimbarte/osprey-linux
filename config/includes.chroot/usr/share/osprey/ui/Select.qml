import QtQuick
import QtQuick.Controls.Basic

// Drop-down list. options: [[value, label], ...]; emits picked(value).
ComboBox {
    id: c
    property var options: []
    property var value
    signal picked(var v)

    model: options.map(o => o[1])
    currentIndex: Math.max(0, options.findIndex(o => o[0] === value))
    onActivated: i => c.picked(options[i][0])
    implicitWidth: Math.max(160, contentItem.implicitWidth + 40)
    implicitHeight: 26
    font { family: Theme.font; pixelSize: Theme.t(12) }

    background: Rectangle {
        radius: Theme.r(6)
        color: Theme.field
        border.color: c.visualFocus ? Theme.accent : Theme.stroke
    }
    contentItem: Text {
        leftPadding: 10
        rightPadding: 26
        text: c.displayText
        color: Theme.text
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        font: c.font
    }
    indicator: Text {
        x: c.width - width - 9
        anchors.verticalCenter: parent.verticalCenter
        text: "⌄"
        color: Theme.textDim
        font { family: Theme.font; pixelSize: Theme.t(13) }
    }
    delegate: ItemDelegate {
        id: d
        required property int index
        required property var modelData
        width: c.width - 8
        height: 26
        highlighted: c.highlightedIndex === index
        contentItem: Text {
            text: d.modelData
            color: d.highlighted ? Theme.selectedText : Theme.text
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            font: c.font
        }
        background: Rectangle { radius: Theme.r(5); color: d.highlighted ? Theme.selected : "transparent"; border.color: d.highlighted ? Theme.selectedEdge : "transparent" }
    }
    popup: Popup {
        y: c.height + 2
        width: c.width
        implicitHeight: Math.min(contentItem.implicitHeight + 8, 300)
        padding: 4
        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: c.popup.visible ? c.delegateModel : null
            currentIndex: c.highlightedIndex
        }
        background: Rectangle {
            radius: Theme.r(8)
            color: Theme.hud ? Theme.window : Theme.dark ? Theme.c.surface : "white"
            border.color: Theme.stroke
            HudEdge {}
        }
    }
}
