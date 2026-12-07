import QtQuick
import QtQuick.Layouts
import Quickshell
import "ui"

// A grid of Osprey catalog items (osprey-get) with Get / Remove. On Web Apps, a row to make any website an app.
Page {
    id: view
    property string section
    property var items: []
    property var busy: ({})
    signal install(string id)
    signal remove(string id)
    signal refresh()

    readonly property var captions: ({
        "Apps": I18n.tr("Hand-picked apps that work well on Osprey. Search Flathub for thousands more."),
        "Editors & Terminals": I18n.tr("Code editors, IDEs, terminals and the command-line tools developers reach for."),
        "Gaming": I18n.tr("Steam and the other game launchers, emulators and Proton tools."),
        "Media & Creative": I18n.tr("Music, video, photos, drawing, 3D and recording your screen."),
        "Productivity & Chat": I18n.tr("Office, notes, email and the chat apps you use with other people."),
        "Web Apps": I18n.tr("Websites as apps: their own window, icon and place in the Dock. They open in Chromium, installed the first time."),
        "Services": I18n.tr("Things that run in the background: a private network between your devices, folder sync, cloud storage."),
        "Development": I18n.tr("Developer tools, set up the Osprey way: user installs where possible, databases in Docker."),
        "AI": I18n.tr("Coding agents, local models and AI features. Everything local runs on this computer."),
        "GPU": I18n.tr("Drivers and toolkits for GPU computing."),
        "Languages": I18n.tr("Typing in other writing systems. Turn them on and off in Settings › Keyboard."),
    })
    Caption { text: view.captions[view.section] ?? "" }

    // Web Apps: any website, under a name you choose.
    Group {
        visible: view.section === "Web Apps"
        SRow {
            label: I18n.tr("Make a website an app")
            detail: maker.error || I18n.tr("For example Google Calendar, at https://calendar.google.com")
            Field { id: siteName; implicitWidth: 150; placeholder: I18n.tr("Name") }
            Field { id: siteUrl; implicitWidth: 230; placeholder: "https://…"; onAccepted: addSite.clicked() }
            Button {
                id: addSite
                text: maker.running ? I18n.tr("Adding…") : I18n.tr("Add")
                primary: true
                enabled: !maker.running && siteName.text.trim() !== "" && siteUrl.text.trim() !== ""
                onClicked: maker.run(["osprey-get", "webapp", siteName.text.trim(), siteUrl.text.trim()])
            }
        }
    }
    Command {
        id: maker
        onDone: ok => { if (ok) { siteName.text = ""; siteUrl.text = "" } view.refresh() }
    }

    GridLayout {
        Layout.fillWidth: true
        Layout.topMargin: 6
        columns: Math.max(1, Math.floor(width / 330))
        rowSpacing: 10
        columnSpacing: 10
        Repeater {
            model: view.items
            delegate: Rectangle {
                id: card
                required property var modelData
                readonly property string doing: view.busy[modelData.id] ?? ""
                Layout.fillWidth: true
                implicitHeight: 86
                radius: Theme.r(12)
                color: Theme.group
                border.color: Theme.stroke
                HudEdge {}
                RowLayout {
                    anchors { fill: parent; margins: 12 }
                    spacing: 12
                    Icon { implicitSize: 52; name: card.modelData.icon || "application-x-executable" }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text { Layout.fillWidth: true; text: card.modelData.name; elide: Text.ElideRight; color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(14); weight: Font.DemiBold } }
                        Text { Layout.fillWidth: true; text: card.modelData.detail; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
                    }
                    Button {
                        text: card.doing === "install" ? I18n.tr("Installing…") : card.doing === "remove" ? I18n.tr("Removing…")
                            : card.modelData.installed ? I18n.tr("Remove") : I18n.tr("Get")
                        primary: !card.modelData.installed && card.doing === ""
                        destructive: card.modelData.installed && card.doing === ""
                        enabled: card.doing === ""
                        onClicked: card.modelData.installed ? view.remove(card.modelData.id) : view.install(card.modelData.id)
                    }
                }
            }
        }
    }
}
