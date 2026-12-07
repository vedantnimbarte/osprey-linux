//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark
//@ pragma AppId osprey-welcome
// Welcome to Osprey: a short tour of what's different here (Spotlight, Mission Control, windows, the menu bar,
// themes, Files, the App Store), each page with its keys and a "Try It" that does the thing. Shown once at the
// first login (osprey-welcome --login) and from Launchpad or Spotlight any time. Quits when its window closes.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"

ShellRoot {
    id: root

    readonly property string ipc: "qs ipc -p /usr/share/osprey/shell call "
    readonly property var pages: [
        { icon: "/usr/share/osprey/branding/logo.svg", title: I18n.tr("Welcome to Osprey"),
          text: I18n.tr("A quick tour of what's different here. It takes a minute, and every page has a button to try it out."),
          keys: [] },
        { icon: "system-search-symbolic", color: "#0a84ff", title: I18n.tr("Search finds everything"),
          text: I18n.tr("Apps, files in your home folder, settings and actions. It also does maths, installs apps from the catalog, ")
              + "searches the web and asks AI.",
          keys: [["⌘", "Space"]], try: "Open Search", run: () => root.sh(root.ipc + "spotlight toggle") },
        { icon: "view-app-grid-symbolic", color: "#bf5af2", title: I18n.tr("See every window at once"),
          text: I18n.tr("Overview shows all your windows side by side. Drag one onto another desktop at the top, or add a desktop with +."),
          keys: [["⌃", "↑"], ["F3"], ["Swipe up with three fingers"]], try: "Open Overview", run: () => root.sh(root.ipc + "mission toggle") },
        { icon: "window-restore-symbolic", color: "#30d158", title: I18n.tr("Windows, your way"),
          text: I18n.tr("⌘Tab switches apps. Drag a window to a screen edge to fill half of it, or tile the whole desktop and let Osprey arrange the windows."),
          keys: [["⌘", "Tab"], ["⌃", "⌘", "T"], ["⌘", "M"]], hint: I18n.tr("Switch apps · Tile this desktop · Minimize") },
        { icon: "open-menu-symbolic", color: "#ff9f0a", title: I18n.tr("The menu bar"),
          text: I18n.tr("File, Edit, View and Window menus for every app, and ⌘C, ⌘V, ⌘Z everywhere. On the right: Wi-Fi, Bluetooth, sound ")
              + "and Quick Settings, with Do Not Disturb, Night Light, screen recording and energy mode.",
          keys: [["⌘", "C"], ["⌘", "V"], ["⌘", "Q"]], hint: I18n.tr("Copy · Paste · Quit") },
        { icon: "preferences-desktop-theme-symbolic", color: "#ff375f", title: I18n.tr("Make it yours"),
          text: I18n.tr("Eight themes colour the whole desktop, the terminal, GTK apps and your editors, and bring their own wallpapers. ")
              + "Auto switches between light and dark with the time of day.",
          keys: [["⌃", "⇧", "⌘", "Space"]], try: "Choose a Theme", run: () => root.run(["osprey-settings", "appearance"]) },
        { icon: "system-file-manager-symbolic", color: "#64d2ff", title: I18n.tr("Files"),
          text: I18n.tr("Your folders, disks and the Trash. Press Space to preview a file, drag files to copy or move them, ")
              + "and right-click for Compress, Open With and more.",
          keys: [["⌘", "⌥", "Space"]], try: "Open Files", run: () => root.run(["osprey-files"]) },
        { icon: "system-software-install-symbolic", color: "#5e5ce6", title: I18n.tr("Get more apps"),
          text: I18n.tr("Pick what you use this computer for and everything for it installs in the background. Any time later, ")
              + "⌘⌥A installs or removes apps by category, or open the App Store.",
          keys: [["⌘", "⌥", "A"]], sets: true, try: "Open the App Store", run: () => root.run(["osprey-store"]) },
        { icon: "input-keyboard-symbolic", color: "#8e8e93", title: I18n.tr("You're all set"),
          text: I18n.tr("Every shortcut is listed in System Settings › Keyboard, where you can change them too. ")
              + "Open this tour again from Apps or Search: search for “Welcome”.",
          keys: [], try: "See All Shortcuts", run: () => root.run(["osprey-settings", "keyboard"]) },
    ]
    property int page: 0
    readonly property var p: pages[page]

    // "Get more apps": the ready-made sets (osprey-get sets), and the ones started from here.
    property var sets: []
    property var started: ({})
    Process {
        running: true
        command: ["osprey-get", "sets", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { root.sets = JSON.parse(text) } catch (e) { root.sets = [] } } }
    }
    function getSet(s) {
        root.run(["osprey-get", "set", s.id])
        started = Object.assign({}, started, { [s.id]: true })
    }

    function sh(cmd) { Quickshell.execDetached(["sh", "-c", cmd]) }
    function run(argv) { Quickshell.execDetached(argv) }
    function next() { if (page < pages.length - 1) page++; else win.visible = false }
    function prev() { if (page > 0) page-- }

    IpcHandler {
        target: "welcome"
        function open(): void { root.page = 0 }
    }

    FloatingWindow {
        id: win
        visible: true
        title: I18n.tr("Welcome to Osprey")
        implicitWidth: 720
        implicitHeight: 500
        minimumSize: Qt.size(620, 460)
        color: Theme.window
        onVisibleChanged: if (!visible) Qt.quit()

        TitleDrag {}

        Item {
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => {
                if (e.key === Qt.Key_Right || e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) root.next()
                else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backspace) root.prev()
                else if (e.key === Qt.Key_Escape) win.visible = false
                else return
                e.accepted = true
            }

            WindowDots { window: win; x: 16; y: 18 }

            ColumnLayout {
                id: body
                anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 64; leftMargin: 72; rightMargin: 72 }
                spacing: 0

                // the page's picture: the Osprey logo, or a white symbol on a coloured tile
                Item {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 96
                    implicitHeight: 96
                    Image {
                        visible: root.p.icon.startsWith("/")
                        anchors.fill: parent
                        source: visible ? "file://" + root.p.icon : ""
                        sourceSize: Qt.size(192, 192)
                        fillMode: Image.PreserveAspectFit
                    }
                    AppIcon {
                        visible: !root.p.icon.startsWith("/")
                        anchors.centerIn: parent
                        size: 88
                        name: root.p.icon
                        color: root.p.color ?? Theme.accent
                    }
                }
                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 22
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: root.p.title
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.t(26); weight: Font.Bold }
                }
                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: 10
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    lineHeight: 1.15
                    text: root.p.text
                    color: Theme.textDim
                    font { family: Theme.font; pixelSize: Theme.t(14) }
                }

                // the keys: each combination as key caps, "or" between them
                Row {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 22
                    spacing: 10
                    visible: root.p.keys.length > 0
                    Repeater {
                        model: root.p.keys
                        delegate: Row {
                            id: combo
                            required property var modelData
                            required property int index
                            spacing: 4
                            Text {
                                visible: combo.index > 0 && !root.p.hint
                                anchors.verticalCenter: parent.verticalCenter
                                rightPadding: 6
                                text: "or"
                                color: Theme.textDim
                                font { family: Theme.font; pixelSize: Theme.t(12) }
                            }
                            Repeater {
                                model: combo.modelData
                                delegate: Rectangle {
                                    required property string modelData
                                    readonly property bool words: modelData.length > 6
                                    width: Math.max(30, cap.implicitWidth + 16)
                                    height: 30
                                    radius: Theme.r(7)
                                    color: words ? "transparent" : Theme.group
                                    border.color: words ? "transparent" : Theme.stroke
                                    Rectangle {        // the key's lower edge
                                        visible: !parent.words
                                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1 }
                                        height: 3
                                        radius: Theme.r(6)
                                        color: Theme.a(Theme.text, 0.06)
                                    }
                                    Text {
                                        id: cap
                                        anchors.centerIn: parent
                                        text: parent.modelData
                                        color: parent.words ? Theme.textDim : Theme.text
                                        font { family: Theme.font; pixelSize: parent.words ? 12 : 14; weight: parent.words ? Font.Normal : Font.DemiBold }
                                    }
                                }
                            }
                        }
                    }
                }
                Text {
                    visible: !!root.p.hint
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    horizontalAlignment: Text.AlignHCenter
                    text: root.p.hint ?? ""
                    color: Theme.textDim
                    font { family: Theme.font; pixelSize: Theme.t(11) }
                }
                Flow {
                    visible: !!root.p.sets
                    Layout.fillWidth: true
                    Layout.topMargin: 18
                    spacing: 8
                    Repeater {
                        model: root.sets
                        Button {
                            required property var modelData
                            text: (root.started[modelData.id] ? "✓ " : "") + modelData.name
                            enabled: !root.started[modelData.id]
                            onClicked: root.getSet(modelData)
                        }
                    }
                }
                Button {
                    visible: !!root.p.try
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 20
                    text: root.p.try ?? ""
                    onClicked: root.p.run()
                }
            }

            // ---- page dots and buttons
            RowLayout {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 20 }
                Button { text: I18n.tr("Back"); opacity: root.page > 0 ? 1 : 0; enabled: root.page > 0; onClicked: root.prev() }   // keeps its space: the dots stay put
                Item { Layout.fillWidth: true }
                Row {
                    spacing: 7
                    Repeater {
                        model: root.pages.length
                        delegate: Rectangle {
                            required property int index
                            width: 7; height: 7; radius: 3.5
                            color: index === root.page ? Theme.accent : Theme.track
                            Behavior on color { ColorAnimation { duration: 150 } }
                            MouseArea { anchors { fill: parent; margins: -4 } onClicked: root.page = parent.index }
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                Button {
                    text: root.page === 0 ? "Start the Tour" : root.page === root.pages.length - 1 ? "Done" : "Continue"
                    primary: true
                    onClicked: root.next()
                }
            }
        }
    }
}
