import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"

Page {
    id: page
    title: I18n.tr("About")
    property var info: []
    property string confirm: ""         // "settings" or "erase": which reset's confirmation is open
    readonly property string eraseWord: I18n.tr("ERASE")

    Process {
        running: true
        command: ["sh", "-c", [
            ". /etc/os-release; echo \"$PRETTY_NAME\"",
            "uname -r",
            "grep -m1 'model name' /proc/cpuinfo | cut -d: -f2- | sed 's/^ *//'",
            "awk '/MemTotal/ { printf \"%.0f GB\", $2 / 1048576 }' /proc/meminfo; echo",
            "lspci 2>/dev/null | grep -E 'VGA|3D|Display' | sed 's/^[^:]*: [^:]*: //' | head -2 | paste -sd ';'",
            "df -B1 --output=size,avail / | tail -1",
            "hostname",
        ].join("; ")]
        stdout: StdioCollector { onStreamFinished: page.info = text.trim().split("\n") }
    }
    readonly property var disk: (info[5] ?? "0 0").trim().split(/\s+/).map(Number)
    function gb(b) { return (b / 1e9).toFixed(b >= 1e11 ? 0 : 1) + " GB" }

    Image {
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: 10
        source: Theme.shareUrl + "/branding/logo.svg"
        sourceSize: Qt.size(84, 84)
    }
    Text {
        Layout.alignment: Qt.AlignHCenter
        text: I18n.tr("Osprey")
        color: Theme.text
        font { family: Theme.font; pixelSize: Theme.t(24); weight: Font.Bold }
    }
    Text {
        Layout.alignment: Qt.AlignHCenter
        Layout.bottomMargin: 10
        text: page.info[0] ?? ""
        color: Theme.textDim
        font { family: Theme.font; pixelSize: Theme.t(12) }
    }

    Group {
        SRow { label: I18n.tr("Name"); Text { text: page.info[6] ?? ""; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(12) } } }
        SRow { label: I18n.tr("Processor"); Text { text: page.info[2] ?? ""; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(12) } } }
        SRow { label: I18n.tr("Memory"); Text { text: page.info[3] ?? ""; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(12) } } }
        SRow { label: I18n.tr("Graphics"); Text { text: (page.info[4] ?? "").replace(/;/g, "\n"); horizontalAlignment: Text.AlignRight; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(12) } } }
        SRow { label: I18n.tr("Kernel"); Text { text: page.info[1] ?? ""; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(12) } } }
    }

    Header { text: I18n.tr("Storage") }
    Group {
        SRow {
            label: I18n.tr("Startup disk")
            detail: page.gb(page.disk[1] || 0) + " available of " + page.gb(page.disk[0] || 0)
            Rectangle {
                width: 220; height: 8; radius: 4
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.track
                Rectangle {
                    width: parent.width * (page.disk[0] ? 1 - page.disk[1] / page.disk[0] : 0)
                    height: parent.height; radius: 4
                    color: Theme.accent
                }
            }
        }
    }

    // ---------------------------------------------------------------- reset
    // Settings: osprey-settings reset (this account; moved to a backup, not deleted). Everything: settings-root
    // erase-all, then /usr/lib/osprey/erase-all early in the next start.
    Command {
        id: resetCmd
        onDone: ok => {
            if (!ok) return
            // This window still shows the old settings: open System Settings again, fresh.
            Quickshell.execDetached(["sh", "-c", "sleep 1; exec osprey-settings about"])
            Qt.quit()
        }
    }
    Command { id: eraseCmd }

    Header { text: I18n.tr("Reset") }
    Group {
        SRow {
            label: I18n.tr("Reset All Settings")
            detail: I18n.tr("Your Osprey settings go back to the defaults. Your files and apps stay.")
            Button { text: I18n.tr("Reset…"); enabled: !resetCmd.running; onClicked: page.confirm = "settings" }
        }
        SRow {
            label: I18n.tr("Erase All Content and Settings")
            detail: I18n.tr("Removes every account and its files, then starts Setup Assistant. Needs an administrator's password.")
            Button { text: I18n.tr("Erase…"); destructive: true; enabled: !eraseCmd.running; onClicked: { eraseWordField.text = ""; page.confirm = "erase" } }
        }
    }
    Caption { visible: resetCmd.error !== ""; text: resetCmd.error; color: Theme.red }
    Caption { visible: eraseCmd.error !== ""; text: eraseCmd.error; color: Theme.red }

    Rectangle {
        visible: page.confirm === "settings"
        Layout.fillWidth: true
        implicitHeight: resetCol.implicitHeight + 28
        radius: 10
        color: Qt.rgba(1, 0.27, 0.23, 0.12)
        border.color: Theme.red
        ColumnLayout {
            id: resetCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 8
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: I18n.tr("Reset all your settings?")
                color: Theme.text
                font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: I18n.tr("Your Osprey settings (appearance, the dock, trackpad, displays…) go back to the defaults, for your account only. They're moved to %1, not deleted. Settings for the whole computer, such as language, users and the firewall, stay, and so do your files and apps. The desktop restarts.",
                              "~/.config/osprey-backup-…")
                color: Theme.textDim
                font { family: Theme.font; pixelSize: Theme.t(12) }
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                Button { text: I18n.tr("Cancel"); onClicked: page.confirm = "" }
                Button {
                    text: I18n.tr("Reset Settings")
                    destructive: true
                    onClicked: { resetCmd.run(["osprey-settings", "reset"]); page.confirm = "" }
                }
            }
        }
    }

    Rectangle {
        visible: page.confirm === "erase"
        Layout.fillWidth: true
        implicitHeight: eraseCol.implicitHeight + 28
        radius: 10
        color: Qt.rgba(1, 0.27, 0.23, 0.12)
        border.color: Theme.red
        ColumnLayout {
            id: eraseCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 8
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: I18n.tr("Erase all content and settings?")
                color: Theme.text
                font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: I18n.tr("Every account on this computer is deleted, with its home folder: files, settings, passwords and fingerprints. Also deleted: snapshots of home folders, system snapshots (except the one from installation), saved Wi-Fi networks and VPNs, and the backup disk setting. Backups already on that disk aren't touched.") + "\n\n" +
                      I18n.tr("Kept: Osprey, the apps installed for everyone, updates and the computer's own settings. If the disk is encrypted, its password stays the same and unlocking with a PIN is turned off.") + "\n\n" +
                      I18n.tr("The computer restarts, erases everything (this can take a few minutes) and opens Setup Assistant to create a new account. This can't be undone.")
                color: Theme.textDim
                font { family: Theme.font; pixelSize: Theme.t(12) }
            }
            RowLayout {
                Text {
                    text: I18n.tr("Type %1 to confirm:", page.eraseWord)
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.t(12) }
                }
                Field { id: eraseWordField; implicitWidth: 160 }
                Item { Layout.fillWidth: true }
                Button { text: I18n.tr("Cancel"); onClicked: page.confirm = "" }
                Button {
                    text: I18n.tr("Erase and Restart")
                    destructive: true
                    enabled: eraseWordField.text.trim().toLowerCase() === page.eraseWord.toLowerCase() && !eraseCmd.running
                    // Always the administrator's password, even if one was typed a minute ago: forget polkit's
                    // remembered authorizations first. settings-root restarts the computer when it's done.
                    onClicked: {
                        eraseCmd.run(["sh", "-c", "pkcheck --revoke-temp >/dev/null 2>&1; exec pkexec /usr/lib/osprey/settings-root erase-all confirm"])
                        page.confirm = ""
                    }
                }
            }
        }
    }
    Caption { visible: eraseCmd.running; text: I18n.tr("Getting ready to erase. The computer restarts by itself…") }
}
