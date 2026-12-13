//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark
//@ pragma AppId osprey-settings
// Osprey System Settings. Started by `osprey-settings [PAGE]` (one window; a second call switches page).
// Quits when the window closes, so it costs nothing while you're not using it.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"

ShellRoot {
    id: root

    readonly property var pages: [
        { id: "wifi", title: I18n.tr("Wi-Fi"), icon: "network-wireless-symbolic", color: "#0a84ff" },
        { id: "bluetooth", title: I18n.tr("Bluetooth"), icon: "bluetooth-active-symbolic", color: "#0a84ff" },
        { id: "network", title: I18n.tr("Network"), icon: "network-wired-symbolic", color: "#0a84ff" },
        { id: "phone", title: I18n.tr("Phone"), icon: "phone-symbolic", color: "#30d158" },
        { id: "internet", title: I18n.tr("Internet Accounts"), icon: "x-office-address-book-symbolic", color: "#0a84ff" },
        { id: "sharing", title: I18n.tr("Sharing"), icon: "preferences-system-sharing-symbolic", color: "#0a84ff" },
        { sep: true },
        { id: "appearance", title: I18n.tr("Appearance"), icon: "applications-graphics-symbolic", color: "#5e5ce6" },
        { id: "accessibility", title: I18n.tr("Accessibility"), icon: "preferences-desktop-accessibility-symbolic", color: "#0a84ff" },
        { id: "desktop", title: I18n.tr("Desktop & Dock"), icon: "user-desktop-symbolic", color: "#48484a" },
        { id: "widgets", title: I18n.tr("Widgets"), icon: "view-grid-symbolic", color: "#0a84ff" },
        { id: "displays", title: I18n.tr("Displays"), icon: "video-display-symbolic", color: "#0a84ff" },
        { id: "battery", title: I18n.tr("Battery"), icon: "battery-full-symbolic", color: "#30d158" },
        { id: "sound", title: I18n.tr("Sound"), icon: "audio-volume-high-symbolic", color: "#ff375f" },
        { sep: true },
        { id: "notifications", title: I18n.tr("Notifications"), icon: "preferences-system-notifications-symbolic", color: "#ff453a" },
        { id: "focus", title: I18n.tr("Focus"), icon: "weather-clear-night-symbolic", color: "#5e5ce6" },
        { sep: true },
        { id: "keyboard", title: I18n.tr("Keyboard"), icon: "input-keyboard-symbolic", color: "#8e8e93" },
        { id: "trackpad", title: I18n.tr("Trackpad & Mouse"), icon: "input-touchpad-symbolic", color: "#8e8e93" },
        { id: "printers", title: I18n.tr("Printers & Scanners"), icon: "printer-symbolic", color: "#8e8e93" },
        { sep: true },
        { id: "users", title: I18n.tr("Users"), icon: "system-users-symbolic", color: "#0a84ff" },
        { id: "password", title: I18n.tr("Fingerprint & Password"), icon: "dialog-password-symbolic", color: "#ff453a" },
        { id: "privacy", title: I18n.tr("Privacy"), icon: "changes-prevent-symbolic", color: "#0a84ff" },
        { id: "firewall", title: I18n.tr("Firewall"), icon: "security-high-symbolic", color: "#0a84ff" },
        { id: "usb", title: I18n.tr("USB Devices"), icon: "drive-removable-media-symbolic", color: "#ff9f0a" },
        { sep: true },
        { id: "datetime", title: I18n.tr("Date & Time"), icon: "preferences-system-time-symbolic", color: "#8e8e93" },
        { id: "language", title: I18n.tr("Language & Region"), icon: "preferences-desktop-locale-symbolic", color: "#0a84ff" },
        { id: "defaults", title: I18n.tr("Default Apps"), icon: "applications-system-symbolic", color: "#8e8e93" },
        { id: "login", title: I18n.tr("Login Items"), icon: "system-run-symbolic", color: "#8e8e93" },
        { sep: true },
        { id: "ai", title: I18n.tr("AI"), icon: "starred-symbolic", color: "#bf5af2" },
        { id: "developer", title: I18n.tr("Developer"), icon: "utilities-terminal-symbolic", color: "#48484a" },
        { id: "backup", title: I18n.tr("Backups"), icon: "document-open-recent-symbolic", color: "#30b0c7" },
        { id: "snapshots", title: I18n.tr("Snapshots"), icon: "drive-harddisk-symbolic", color: "#ff9f0a" },
        { id: "update", title: I18n.tr("Software Update"), icon: "system-software-update-symbolic", color: "#8e8e93" },
        { id: "about", title: I18n.tr("About"), icon: "help-about-symbolic", color: "#8e8e93" },
    ].filter(p => p.id !== "usb" || root.usbguard)
    readonly property var pageIds: pages.filter(p => !p.sep).map(p => p.id)
    // USB Devices only where USBGuard runs (Secure edition, or policy "usb": "block-new").
    property bool usbguard: false
    Process { running: true; command: ["systemctl", "is-active", "-q", "usbguard"]; onExited: code => root.usbguard = code === 0 }
    property string page: pageIds.includes(Quickshell.env("OSPREY_SETTINGS_PAGE")) ? Quickshell.env("OSPREY_SETTINGS_PAGE") : "wifi"
    property string filter: ""

    function fileFor(id) { return id.charAt(0).toUpperCase() + id.slice(1) + "Page.qml" }

    IpcHandler {
        target: "settings"
        function open(page: string): void { if (root.pageIds.includes(page)) root.page = page }
    }

    FloatingWindow {
        id: win
        visible: true
        title: I18n.tr("System Settings")
        implicitWidth: 960
        implicitHeight: 660
        minimumSize: Qt.size(780, 480)
        color: Theme.window
        onVisibleChanged: if (!visible) Qt.quit()

        TitleDrag {}                                 // sidebar top: under the window buttons and search
        TitleDrag { z: 1; anchors.leftMargin: 236 }  // page header: over the scrolling page, which takes clicks

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // ------------------------------------------------------------ sidebar
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 236
                color: Theme.sidebar
                Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Theme.stroke }

                ColumnLayout {
                    anchors { fill: parent; margins: 10; topMargin: 14 }
                    spacing: 6
                    WindowDots { window: win; Layout.leftMargin: 4; Layout.bottomMargin: 6 }
                    Field {
                        Layout.fillWidth: true
                        placeholder: I18n.tr("Search")
                        onTextChanged: root.filter = text.trim().toLowerCase()
                        onAccepted: {
                            const hit = root.pages.find(p => !p.sep && p.title.toLowerCase().includes(root.filter))
                            if (hit) root.page = hit.id
                        }
                    }
                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 1
                        model: root.filter ? root.pages.filter(p => !p.sep && p.title.toLowerCase().includes(root.filter)) : root.pages
                        delegate: Item {
                            required property var modelData
                            width: ListView.view.width
                            height: modelData.sep ? 12 : 30
                            Rectangle {
                                visible: !modelData.sep
                                anchors.fill: parent
                                radius: 6
                                color: root.page === modelData.id ? Theme.selected : (rowMouse.containsMouse ? Theme.hover : "transparent")
                                border.color: root.page === modelData.id ? Theme.selectedEdge : "transparent"
                            }
                            RowLayout {
                                visible: !modelData.sep
                                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                                spacing: 9
                                AppIcon { name: modelData.icon ?? ""; color: modelData.color ?? "gray"; size: 20 }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title ?? ""
                                    color: root.page === modelData.id ? Theme.selectedText : Theme.text
                                    elide: Text.ElideRight
                                    font { family: Theme.font; pixelSize: Theme.t(13) }
                                }
                            }
                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                enabled: !modelData.sep
                                hoverEnabled: true
                                onClicked: root.page = modelData.id
                            }
                        }
                    }
                }
            }

            // ------------------------------------------------------------ page
            Loader {
                Layout.fillWidth: true
                Layout.fillHeight: true
                source: root.fileFor(root.page)
            }
        }
    }
}
