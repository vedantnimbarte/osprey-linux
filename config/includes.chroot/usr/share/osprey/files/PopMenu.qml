import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "ui"

// Right-click menu. show(x, y, items) in the parent's coordinates; items are
// { text, run, key, checked, enabled, visible, sub: [items] } or "-" for a separator. One level of submenus,
// drawn inside the same popup so a click on them doesn't count as a click outside the menu.
Popup {
    id: m
    property var items: []
    property var subItems: []
    property real subY: 0
    padding: 0
    margins: 6
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onClosed: subItems = []

    function clean(list) {
        const out = []
        for (const i of list) {
            if (!i || (i !== "-" && i.visible === false)) continue
            if (i === "-" && (!out.length || out[out.length - 1] === "-")) continue
            out.push(i)
        }
        while (out.length && out[out.length - 1] === "-") out.pop()
        return out
    }
    function show(px, py, list) {
        items = clean(list)
        subItems = []
        if (!items.length) return
        x = px; y = py
        open()
    }
    function pick(i) {
        if (i.enabled === false || i.sub) return
        m.close()
        i.run()
    }

    background: Item {}
    contentItem: Item {
        implicitWidth: mainBox.width + (m.subItems.length ? subBox.width - 4 : 0)
        implicitHeight: Math.max(mainBox.height, m.subItems.length ? subBox.y + subBox.height : 0)
        Box {
            id: mainBox
            model: m.items
            onRowHovered: (row, item) => {
                if (item.sub) { m.subY = row.mapToItem(mainBox, 0, 0).y - 5; m.subItems = m.clean(item.sub) }
                else m.subItems = []
            }
        }
        Box {
            id: subBox
            visible: m.subItems.length > 0
            x: mainBox.width - 4
            y: m.subY
            model: m.subItems
        }
    }

    component Box: Rectangle {
        id: box
        property var model: []
        signal rowHovered(Item row, var item)
        width: col.implicitWidth + 10
        height: col.implicitHeight + 10
        radius: Theme.r(9)
        color: Theme.dark ? Theme.c.surface : "white"
        border.color: Theme.stroke
        ColumnLayout {
            id: col
            x: 5; y: 5
            width: box.width - 10
            spacing: 0
            Repeater {
                model: box.model
                delegate: MenuRow { id: r; onHoveredChanged: if (hovered) box.rowHovered(r, modelData) }
            }
        }
    }

    component MenuRow: Item {
        id: row
        required property var modelData
        readonly property bool sep: modelData === "-"
        readonly property bool on: !sep && modelData.enabled !== false
        readonly property bool hovered: hover.hovered
        Layout.fillWidth: true
        Layout.minimumWidth: 200
        implicitWidth: sep ? 0 : label.implicitWidth + keyText.implicitWidth + 64
        implicitHeight: sep ? 9 : 24
        Rectangle {
            visible: row.sep
            anchors { verticalCenter: parent.verticalCenter; left: parent.left; right: parent.right; leftMargin: 8; rightMargin: 8 }
            height: 1
            color: Theme.stroke
        }
        Rectangle {
            visible: !row.sep
            anchors.fill: parent
            radius: Theme.r(5)
            color: row.hovered && row.on ? Theme.selected : "transparent"
            border.color: row.hovered && row.on ? Theme.selectedEdge : "transparent"
        }
        Text {
            visible: !row.sep && !!row.modelData.checked
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "✓"
            color: row.hovered && row.on ? Theme.selectedText : Theme.text
            font { family: Theme.font; pixelSize: Theme.t(12) }
        }
        Text {
            id: label
            visible: !row.sep
            x: 24
            anchors.verticalCenter: parent.verticalCenter
            text: row.sep ? "" : row.modelData.text
            color: row.hovered && row.on ? Theme.selectedText : row.on ? Theme.text : Theme.textDim
            font { family: Theme.font; pixelSize: Theme.t(13) }
        }
        Text {
            id: keyText
            visible: !row.sep
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            text: row.sep ? "" : row.modelData.sub ? "›" : (row.modelData.key ?? "")
            color: row.hovered && row.on ? Theme.selectedText : Theme.textDim
            font { family: Theme.font; pixelSize: row.sep || !row.modelData.sub ? 12 : 15 }
        }
        HoverHandler { id: hover; enabled: !row.sep }
        TapHandler { enabled: row.on; onTapped: m.pick(row.modelData) }
    }
}
