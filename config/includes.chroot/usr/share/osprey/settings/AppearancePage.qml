import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import "ui"

// Themes (colours, window style and wallpapers for the shell, windows and apps), and the wallpaper.
Page {
    id: page
    title: I18n.tr("Appearance")

    property var themes: []          // osprey-theme list --json
    property string status: ""
    readonly property string chosen: Theme.prefs.theme || Theme.themeId
    function reload() { lister.running = true }
    Component.onCompleted: reload()

    Process {
        id: lister
        command: ["osprey-theme", "list", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { page.themes = JSON.parse(text) } catch (e) {} } }
    }
    Process {
        id: installer
        property string url
        command: ["osprey-theme", "install", url]
        stdout: StdioCollector { onStreamFinished: if (text.trim()) page.status = text.trim() }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) page.status = text.trim().replace(/^osprey-theme: /, "") }
        onExited: code => { if (code === 0) { urlField.text = ""; page.reload() } }
    }
    Process { id: remover; onExited: page.reload() }

    // Theme preview: its wallpaper, a mini window in its colours, and its palette.
    component Card: Column {
        id: card
        required property string tid
        required property string name
        property var colors: ({})
        property string picture: ""
        property bool removable: false
        spacing: 5
        Rectangle {
            width: 158; height: 98; radius: Theme.r(10); clip: true
            color: card.colors.background ?? "black"
            border { width: page.chosen === card.tid ? 3 : 1; color: page.chosen === card.tid ? Theme.accent : Theme.stroke }
            Image {
                anchors { fill: parent; margins: parent.border.width }
                visible: card.picture !== ""
                source: card.picture ? "file://" + card.picture : ""
                sourceSize: Qt.size(316, 196)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Rectangle {      // mini window
                x: 22; y: 20; width: 86; height: 52; radius: 6
                color: card.colors.surface ?? "#2c2c2e"
                border.color: card.colors.muted ?? "transparent"
                Rectangle { x: 8; y: 9; width: 38; height: 6; radius: 3; color: card.colors.accent ?? "#0a84ff" }
                Rectangle { x: 8; y: 21; width: 62; height: 4; radius: 2; color: card.colors.foreground ?? "white"; opacity: 0.6 }
                Rectangle { x: 8; y: 30; width: 48; height: 4; radius: 2; color: card.colors.foreground ?? "white"; opacity: 0.35 }
            }
            Row {           // palette
                anchors { right: parent.right; bottom: parent.bottom; margins: 8 }
                spacing: 3
                Repeater {
                    model: ["red", "yellow", "green", "blue", "magenta"]
                    delegate: Rectangle { required property string modelData; width: 9; height: 9; radius: 4.5; color: card.colors[modelData] ?? "gray" }
                }
            }
            MouseArea { anchors.fill: parent; onClicked: Theme.set("theme", card.tid) }
        }
        Row {
            spacing: 6
            Text { text: card.name; color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(11) } }
            Text {
                visible: card.removable
                text: I18n.tr("Remove")
                color: Theme.red
                font { family: Theme.font; pixelSize: Theme.t(11) }
                MouseArea { anchors.fill: parent; onClicked: { remover.command = ["osprey-theme", "remove", card.tid]; remover.running = true } }
            }
        }
    }

    Header { text: I18n.tr("Theme") }
    Group {
        Flow {
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 14
            Card {      // Auto: Osprey Light by day, Osprey Dark at night
                tid: "auto"; name: "Auto"
                colors: { const d = page.themes.find(t => t.id === "osprey-dark"); return d ? d.colors : {} }
                picture: { const l = page.themes.find(t => t.id === "osprey-light"); return l?.wallpapers[0] ?? "" }
            }
            Repeater {
                model: page.themes
                delegate: Card {
                    required property var modelData
                    tid: modelData.id; name: modelData.name; colors: modelData.colors
                    picture: modelData.wallpapers[0] ?? ""; removable: modelData.user
                }
            }
        }
    }
    Caption { text: I18n.tr("A theme sets the colours, corners, gaps and blur of the desktop and windows, and colours the terminal, GTK apps, Neovim, btop, VS Code and Zed. Auto uses Osprey Light by day and Osprey Dark from 7 PM. Pick one quickly with ⌃⇧⌘Space.") }

    // The login screen's look is for every account: settings-root writes /etc/osprey/login-theme.json.
    property string loginTheme: ""
    FileView {
        id: loginFile
        path: "/etc/osprey/login-theme.json"
        printErrors: false
        onLoaded: { try { page.loginTheme = JSON.parse(text()).id ?? "" } catch (e) { page.loginTheme = "" } }
        onLoadFailed: page.loginTheme = ""
    }
    Command { id: loginHelper; onDone: loginFile.reload() }
    Group {
        SRow {
            label: I18n.tr("Use on the login screen")
            detail: loginHelper.error || I18n.tr("Shows this theme when the computer starts, for every account. Themes that come with Osprey only.")
            Toggle {
                checked: page.loginTheme !== "" && page.loginTheme === page.chosen
                enabled: !loginHelper.running && page.chosen !== "auto" && !(page.themes.find(t => t.id === page.chosen)?.user ?? true)
                onToggled: on => loginHelper.root(["login-theme", on ? page.chosen : "off"])
            }
        }
    }

    Header { text: I18n.tr("More Themes") }
    Group {
        SRow {
            label: I18n.tr("Install from a git repository")
            detail: page.status || "A repository with theme.json at the top (see /usr/share/osprey/themes/README.md)."
            Field { id: urlField; implicitWidth: 260; placeholder: "https://github.com/…"; onAccepted: install.clicked() }
            Button {
                id: install
                text: installer.running ? "Installing…" : "Install"
                enabled: !installer.running && urlField.text.trim() !== ""
                onClicked: { page.status = ""; installer.url = urlField.text.trim(); installer.running = true }
            }
        }
    }

    Header { text: I18n.tr("Wallpaper") }
    Group {
        Flow {
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 12
            Repeater {
                model: Theme.themeWallpapers
                delegate: Rectangle {
                    required property string modelData
                    width: 150; height: 92; radius: Theme.r(8)
                    color: "transparent"
                    border { width: Theme.prefs.wallpaper === modelData ? 3 : 0; color: Theme.accent }
                    Image {
                        anchors { fill: parent; margins: 3 }
                        source: "file://" + parent.modelData
                        sourceSize: Qt.size(300, 184)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    MouseArea { anchors.fill: parent; onClicked: Theme.set("wallpaper", parent.modelData) }
                }
            }
            Column {
                readonly property bool own: Theme.prefs.wallpaper.startsWith("/") && !Theme.themeWallpapers.includes(Theme.prefs.wallpaper)
                spacing: 4
                Rectangle {
                    width: 150; height: 92; radius: Theme.r(8)
                    color: Theme.hover
                    border { width: parent.own ? 3 : 0; color: Theme.accent }
                    Image {
                        visible: parent.parent.own
                        anchors { fill: parent; margins: 3 }
                        source: visible ? "file://" + Theme.prefs.wallpaper : ""
                        sourceSize: Qt.size(300, 184)
                        fillMode: Image.PreserveAspectCrop
                    }
                    Text {
                        visible: !parent.parent.own
                        anchors.centerIn: parent
                        text: I18n.tr("Choose…")
                        color: Theme.text
                        font { family: Theme.font; pixelSize: Theme.t(12) }
                    }
                    MouseArea { anchors.fill: parent; onClicked: picker.open() }
                }
                Text { text: I18n.tr("Your picture (kept when you change theme)"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
            }
        }
        SRow {
            label: I18n.tr("Change automatically")
            detail: I18n.tr("Cycles through this theme's wallpapers. ⌃⌥⌘Space shows the next one now.")
            Segmented {
                options: [["off", "Off"], ["15m", "15 min"], ["1h", "Hourly"], ["1d", "Daily"]]
                value: Theme.prefs.wallpaperRotate
                onPicked: v => Theme.set("wallpaperRotate", v)
            }
        }
    }

    FileDialog {
        id: picker
        title: I18n.tr("Choose a Wallpaper")
        currentFolder: "file://" + Theme.home + "/Pictures"
        nameFilters: ["Images (*.jpg *.jpeg *.png *.webp)"]
        onAccepted: Theme.set("wallpaper", decodeURIComponent(String(selectedFile).replace(/^file:\/\//, "")))
    }
}
