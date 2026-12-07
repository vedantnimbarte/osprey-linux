import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// Setup Assistant: what you'll use this computer for. Each set (sets.json; developer sets are on the next page)
// is a group of catalog apps, installed in the background after you log in.
ColumnLayout {
    id: page
    readonly property string title: I18n.tr("What Will You Use It For?")
    readonly property string subtitle: I18n.tr("Optional. Everything you pick downloads in the background after setup; ⌘⌥A adds or removes apps later.")
    readonly property bool ready: true

    property var sets: []
    property var names: ({})        // catalog id -> name
    FileView {
        path: "/usr/share/osprey/sets.json"
        onLoaded: { try { page.sets = JSON.parse(text()).filter(s => s.kind !== "develop") } catch (e) {} }
    }
    FileView {
        path: "/usr/share/osprey/catalog.json"
        onLoaded: {
            try { const n = {}; for (const i of JSON.parse(text())) n[i.id] = i.name; page.names = n } catch (e) {}
        }
    }

    spacing: 6

    Repeater {
        model: page.sets
        delegate: Choice {
            required property var modelData
            Layout.fillWidth: true
            icon: modelData.icon
            title: modelData.name
            detail: modelData.items.map(i => page.names[i] ?? i).join(", ")
            note: SetupState.setOn(modelData.items) ? "✓ Selected" : ""
            selected: SetupState.setOn(modelData.items)
            onClicked: SetupState.toggleSet(modelData.items)
        }
    }
    Item { Layout.fillHeight: true }
}
