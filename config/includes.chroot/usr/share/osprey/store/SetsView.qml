import QtQuick
import QtQuick.Layouts
import Quickshell
import "ui"

// Ready-made sets (osprey-get sets): everything a kind of use needs, installed together with one password.
Page {
    id: view
    title: I18n.tr("Sets")
    property var sets: []
    property var catalog: []
    property var busy: ({})
    signal install(var set)

    function state(s) { // [installed, of, busy]
        let have = 0, doing = 0
        for (const id of s.items) {
            if (catalog.find(i => i.id === id)?.installed) have++
            if (busy[id]) doing++
        }
        return [have, s.items.length, doing]
    }

    Caption { text: I18n.tr("Pick what you use this computer for; everything in a set installs in the background. Or choose apps one by one from the categories.") }

    GridLayout {
        Layout.fillWidth: true
        Layout.topMargin: 6
        columns: Math.max(1, Math.floor(width / 330))
        rowSpacing: 10
        columnSpacing: 10
        Repeater {
            model: view.sets
            delegate: Rectangle {
                id: card
                required property var modelData
                readonly property var st: view.state(modelData)
                Layout.fillWidth: true
                implicitHeight: Math.max(96, col.implicitHeight + 24)
                radius: Theme.r(12)
                color: Theme.group
                border.color: Theme.stroke
                HudEdge {}
                RowLayout {
                    anchors { fill: parent; margins: 12 }
                    spacing: 12
                    Icon { Layout.alignment: Qt.AlignTop; implicitSize: 44; name: card.modelData.icon || "applications-other" }
                    ColumnLayout {
                        id: col
                        Layout.fillWidth: true
                        spacing: 3
                        Text { Layout.fillWidth: true; text: card.modelData.name; color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(14); weight: Font.DemiBold } }
                        Text {
                            Layout.fillWidth: true
                            text: card.modelData.names.join(", ")
                            wrapMode: Text.Wrap
                            color: Theme.textDim
                            font { family: Theme.font; pixelSize: Theme.t(11) }
                        }
                        Text {
                            visible: card.st[0] > 0 && card.st[0] < card.st[1]
                            text: I18n.tr("%1 of %2 installed").arg(card.st[0]).arg(card.st[1])
                            color: Theme.textDim
                            font { family: Theme.font; pixelSize: Theme.t(11) }
                        }
                    }
                    Button {
                        Layout.alignment: Qt.AlignTop
                        text: card.st[2] > 0 ? I18n.tr("Installing…") : card.st[0] === card.st[1] ? I18n.tr("Installed") : I18n.tr("Get all")
                        primary: card.st[2] === 0 && card.st[0] < card.st[1]
                        enabled: card.st[2] === 0 && card.st[0] < card.st[1]
                        onClicked: view.install(card.modelData)
                    }
                }
            }
        }
    }
}
