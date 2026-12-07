//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark
//@ pragma AppId osprey-store
// Osprey App Store: the Osprey catalog (osprey-get: apps, developer tools, AI, GPU) and Flathub.
// Started by `osprey-store [SEARCH]`; quits when its window closes.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"

ShellRoot {
    id: root

    readonly property var sections: [
        { id: "Apps", title: I18n.tr("Apps"), icon: "applications-other-symbolic", color: "#0a84ff" },
        { id: "Development", title: I18n.tr("Develop"), icon: "applications-engineering-symbolic", color: "#30b0c7" },
        { id: "AI", title: I18n.tr("AI"), icon: "starred-symbolic", color: "#bf5af2" },
        { id: "GPU", title: I18n.tr("GPU"), icon: "video-display-symbolic", color: "#30d158" },
        { id: "Languages", title: I18n.tr("Languages"), icon: "preferences-desktop-locale-symbolic", color: "#ff9f0a" },
        { sep: true },
        { id: "flathub", title: I18n.tr("Flathub"), icon: "system-search-symbolic", color: "#ff9f0a" },
        { id: "installed", title: I18n.tr("Installed"), icon: "emblem-ok-symbolic", color: "#8e8e93" },
        { id: "updates", title: I18n.tr("Updates"), icon: "software-update-available-symbolic", color: "#ff375f" },
    ].filter(s => s.id !== "flathub" || Theme.allows("flathub"))   // the administrator can turn Flathub off
    property string section: Quickshell.env("OSPREY_STORE_SEARCH") && Theme.allows("flathub") ? "flathub" : "Apps"
    property string search: Quickshell.env("OSPREY_STORE_SEARCH") || ""

    // Osprey catalog with installed state (osprey-get list --json), refreshed while installs run.
    property var catalog: []
    property var busy: ({})          // id -> true while installing
    Process {
        id: listProc
        running: true
        command: ["osprey-get", "list", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.catalog = JSON.parse(text) } catch (e) { return }
                const b = Object.assign({}, root.busy)
                for (const i of root.catalog) if (i.installed) delete b[i.id]
                root.busy = b
            }
        }
    }
    Timer { interval: 4000; repeat: true; running: Object.keys(root.busy).length > 0; onTriggered: listProc.running = true }
    function install(id) {
        const b = Object.assign({}, busy); b[id] = true; busy = b
        Quickshell.execDetached(["osprey-get", "install", id])
    }

    IpcHandler {
        target: "store"
        function open(q: string): void { if (q) { root.search = q; root.section = "flathub" } }
    }

    FloatingWindow {
        id: win
        visible: true
        title: I18n.tr("App Store")
        implicitWidth: 1000
        implicitHeight: 680
        minimumSize: Qt.size(760, 480)
        color: Theme.window
        onVisibleChanged: if (!visible) Qt.quit()

        TitleDrag {}                                 // sidebar top: under the window buttons and search
        TitleDrag { z: 1; anchors.leftMargin: 210 }  // page header: over the scrolling page, which takes clicks

        RowLayout {
            anchors.fill: parent
            spacing: 0

            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 210
                color: Theme.sidebar
                Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Theme.stroke }
                ColumnLayout {
                    anchors { fill: parent; margins: 10; topMargin: 14 }
                    spacing: 2
                    WindowDots { window: win; Layout.leftMargin: 4; Layout.bottomMargin: 10 }
                    Field {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 8
                        placeholder: I18n.tr("Search Flathub")
                        text: root.search
                        onAccepted: t => { root.search = t.trim(); root.section = "flathub" }
                    }
                    Repeater {
                        model: root.sections
                        delegate: Item {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: modelData.sep ? 12 : 30
                            Rectangle {
                                visible: !modelData.sep
                                anchors.fill: parent
                                radius: 6
                                color: root.section === modelData.id ? Theme.selected : (m.containsMouse ? Theme.hover : "transparent")
                                border.color: root.section === modelData.id ? Theme.selectedEdge : "transparent"
                            }
                            RowLayout {
                                visible: !modelData.sep
                                anchors { fill: parent; leftMargin: 8 }
                                spacing: 9
                                AppIcon { name: modelData.icon ?? ""; color: modelData.color ?? "gray"; size: 20 }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title ?? ""
                                    color: root.section === modelData.id ? Theme.selectedText : Theme.text
                                    font { family: Theme.font; pixelSize: Theme.t(13) }
                                }
                            }
                            MouseArea { id: m; anchors.fill: parent; enabled: !modelData.sep; hoverEnabled: true; onClicked: root.section = modelData.id }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }

            Loader {
                Layout.fillWidth: true
                Layout.fillHeight: true
                sourceComponent: root.section === "updates" ? updatesView : root.section === "flathub" || root.section === "installed" ? flathub : catalogView
            }
        }
    }

    Component {
        id: catalogView
        CatalogView { items: root.catalog.filter(i => i.category === root.section); busy: root.busy; onInstall: id => root.install(id); title: root.sections.find(s => s.id === root.section)?.title ?? "" }
    }
    Component {
        id: flathub
        FlathubView { search: root.search; installedOnly: root.section === "installed" }
    }
    Component {
        id: updatesView
        UpdatesView {}
    }
}
