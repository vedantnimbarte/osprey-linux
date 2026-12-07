import QtQuick
import QtQuick.Layouts

// A rounded box of settings rows (SRow), like a macOS Settings section.
Rectangle {
    default property alias rows: col.data
    Layout.fillWidth: true
    implicitHeight: col.implicitHeight
    radius: Theme.r(10)
    color: Theme.group
    border.color: Theme.stroke
    HudEdge {}
    ColumnLayout {
        id: col
        width: parent.width
        spacing: 0
    }
}
