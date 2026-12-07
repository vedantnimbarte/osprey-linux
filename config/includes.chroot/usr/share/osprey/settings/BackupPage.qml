import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"

// Time Machine: hourly Btrfs backups of the system and home to an external disk (osprey-backup).
Page {
    id: page
    title: I18n.tr("Backups")

    property var st: ({})          // osprey-backup status --json
    property var disks: []         // osprey-backup disks --json
    property bool choosing: false
    property var confirmErase: null
    // Restore…: pick a backup, browse its copy of the home folder, tick files and folders.
    property bool restoring: false
    property var backups: []       // osprey-backup list --json
    property var backup: null      // the one being browsed
    property string folder: ""     // relative to home
    property var items: []         // osprey-backup files --json
    property var picked: ({})      // relative path -> true
    property bool confirmHome: false
    property string message: ""

    Process {
        id: status
        running: true
        command: ["osprey-backup", "status", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { page.st = JSON.parse(text) } catch (e) {} } }
    }
    Process {
        id: diskProbe
        command: ["osprey-backup", "disks", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { page.disks = JSON.parse(text) } catch (e) { page.disks = [] } } }
    }
    Process {
        id: listProbe
        command: ["osprey-backup", "list", "--json"]
        stdout: StdioCollector { onStreamFinished: { try { page.backups = JSON.parse(text).filter(b => b.home) } catch (e) { page.backups = [] } } }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) page.message = text.trim() }
    }
    Process {
        id: filesProbe
        stdout: StdioCollector { onStreamFinished: { try { page.items = JSON.parse(text) } catch (e) { page.items = [] } } }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) page.message = text.trim() }
    }
    Process {
        id: restoreProc
        stdout: StdioCollector { onStreamFinished: if (text.trim()) { page.message = text.trim(); page.picked = {} } }
        stderr: StdioCollector { onStreamFinished: if (text.trim()) page.message = text.trim() }
    }
    function browseBackup(b, folder) {
        page.backup = b; page.folder = folder; page.items = []; page.message = ""
        filesProbe.command = ["osprey-backup", "files", b.stamp, folder || ".", "--json"]
        filesProbe.running = true
    }
    function pick(path, on) { const p = Object.assign({}, page.picked); if (on) p[path] = true; else delete p[path]; page.picked = p }
    function when(t) {     // "Today 14:00", "Yesterday 09:00", "Mon 24 Nov 14:00"
        const d = new Date(t * 1000), now = new Date()
        const days = Math.round((new Date(now.toDateString()) - new Date(d.toDateString())) / 86400000)
        const time = Qt.formatDateTime(d, "HH:mm")
        return days === 0 ? "Today " + time : days === 1 ? "Yesterday " + time
             : Qt.formatDateTime(d, d.getFullYear() === now.getFullYear() ? "ddd d MMM " : "d MMM yyyy ") + time
    }
    function fsize(b) { return b < 1e3 ? b + " bytes" : b < 1e6 ? Math.round(b / 1e3) + " KB" : b < 1e9 ? (b / 1e6).toFixed(1) + " MB" : (b / 1e9).toFixed(1) + " GB" }
    Timer { interval: 3000; running: true; repeat: true; onTriggered: { status.running = true; if (page.choosing) diskProbe.running = true } }
    function run(args) { Quickshell.execDetached(["osprey-backup"].concat(args)); status.running = true }
    function size(b) { return b >= 1e12 ? (b / 1e12).toFixed(1) + " TB" : Math.round(b / 1e9) + " GB" }
    function ago(t) {
        if (!t) return "Never"
        const s = Date.now() / 1000 - t
        return s < 120 ? "Just now" : s < 7200 ? Math.round(s / 60) + " minutes ago" : s < 172800 ? Math.round(s / 3600) + " hours ago" : Math.round(s / 86400) + " days ago"
    }

    Group {
        SRow {
            label: page.st.configured ? "Backup disk: " + (page.st.label || "Osprey Backup") : "No backup disk"
            icon: "drive-removable-media-symbolic"
            detail: !page.st.configured ? "Back up everything to an external disk. Keeps hourly backups for 24 hours, daily for a month and monthly for a year."
                  : page.st.running ? "Backing up…"
                  : (page.st.error ? "Last attempt failed: " + page.st.error + "\n" : "") + "Latest backup: " + page.ago(page.st.last) + (page.st.present ? "" : " · disk not connected")
            Button { text: page.st.configured ? "Change Disk…" : "Add Backup Disk…"; primary: !page.st.configured; onClicked: { page.choosing = true; diskProbe.running = true } }
        }
        SRow {
            visible: page.st.configured ?? false
            label: I18n.tr("Back up automatically")
            detail: I18n.tr("Every hour while the disk is connected.")
            Toggle { checked: page.st.auto ?? false; onToggled: on => page.run(["auto", on ? "on" : "off"]) }
        }
        SRow {
            visible: page.st.configured ?? false
            label: I18n.tr("Backups")
            detail: (page.st.count ?? 0) + " on the disk"
            Button { text: I18n.tr("Browse Backups"); enabled: page.st.present ?? false; onClicked: page.run(["browse"]) }
            Button {
                text: I18n.tr("Restore…")
                enabled: page.st.present ?? false
                onClicked: { page.restoring = true; page.backup = null; page.message = ""; listProbe.running = true }
            }
            Button { text: I18n.tr("Back Up Now"); primary: true; enabled: (page.st.present ?? false) && !page.st.running; onClicked: page.run(["now"]) }
        }
    }
    Caption { text: I18n.tr("Restore… puts files back from any backup, next to the originals as “name (restored)”, so nothing is overwritten. Restoring your whole home folder takes a snapshot first, so it can be undone.") }

    Header { visible: page.restoring; text: page.backup ? "Restore from " + page.when(page.backup.time) : "Restore from a Backup" }
    Group {
        visible: page.restoring && !page.backup
        Repeater {
            model: page.backups
            delegate: SRow {
                required property var modelData
                label: page.when(modelData.time)
                icon: "document-open-recent-symbolic"
                detail: modelData.system ? "Home folder and system" : "Home folder"
                onClicked: page.browseBackup(modelData, "")
                Button { text: I18n.tr("Browse…"); onClicked: page.browseBackup(modelData, "") }
            }
        }
        SRow { visible: page.backups.length === 0; label: listProbe.running ? "Looking for backups…" : "No backups on the disk yet" }
        SRow { label: ""; Button { text: I18n.tr("Cancel"); onClicked: page.restoring = false } }
    }
    Group {
        visible: page.restoring && page.backup !== null
        SRow {
            label: page.folder === "" ? "Home folder" : "Home › " + page.folder.split("/").join(" › ")
            icon: "user-home-symbolic"
            Button { text: I18n.tr("‹ Back"); enabled: page.folder !== ""; onClicked: page.browseBackup(page.backup, page.folder.split("/").slice(0, -1).join("/")) }
            Button { text: I18n.tr("All Backups"); onClicked: { page.backup = null; page.picked = {} } }
        }
        Repeater {
            // ponytail: first 500 entries of a folder; a real list view if people keep huge flat folders
            model: page.items.slice(0, 500)
            delegate: SRow {
                id: entry
                required property var modelData
                readonly property string path: (page.folder ? page.folder + "/" : "") + modelData.name
                label: modelData.name
                icon: modelData.dir ? "folder-symbolic" : "text-x-generic-symbolic"
                detail: modelData.dir ? "" : page.fsize(modelData.size)
                onClicked: if (modelData.dir) page.browseBackup(page.backup, entry.path)
                Rectangle {     // checkbox
                    width: 18; height: 18; radius: 5
                    color: page.picked[entry.path] ? Theme.selected : "transparent"
                    border.color: page.picked[entry.path] ? Theme.accent : Theme.stroke
                    Text { anchors.centerIn: parent; text: "✓"; visible: page.picked[entry.path] ?? false; color: Theme.selectedText; font.pixelSize: Theme.t(12) }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: page.pick(entry.path, !page.picked[entry.path]) }
                }
            }
        }
        SRow { visible: page.items.length === 0; label: filesProbe.running ? "Opening…" : "This folder is empty" }
        SRow {
            label: Object.keys(page.picked).length ? Object.keys(page.picked).length + " selected" : ""
            Button { text: I18n.tr("Restore Whole Home Folder…"); destructive: true; onClicked: page.confirmHome = true }
            Button {
                text: I18n.tr("Restore")
                primary: true
                enabled: Object.keys(page.picked).length > 0 && !restoreProc.running
                onClicked: { page.message = ""; restoreProc.command = ["osprey-backup", "restore-files", page.backup.stamp].concat(Object.keys(page.picked)); restoreProc.running = true }
            }
        }
    }
    Caption { visible: page.restoring && page.message !== ""; text: page.message }

    Rectangle {
        visible: page.confirmHome && page.backup !== null
        Layout.fillWidth: true
        implicitHeight: homeCol.implicitHeight + 28
        radius: 10
        color: Qt.rgba(1, 0.27, 0.23, 0.12)
        border.color: Theme.red
        ColumnLayout {
            id: homeCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 8
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: I18n.tr("Restore your whole home folder from ") + (page.backup ? page.when(page.backup.time) : "") + "?"
                color: Theme.text
                font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: I18n.tr("Every file in your home folder goes back to how it was then; files made since are removed. A snapshot of your home folder is taken first, so you can get today's files back. Log out and back in afterwards.")
                color: Theme.textDim
                font { family: Theme.font; pixelSize: Theme.t(12) }
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                Button { text: I18n.tr("Cancel"); onClicked: page.confirmHome = false }
                Button {
                    text: I18n.tr("Restore Home Folder")
                    destructive: true
                    onClicked: {
                        Quickshell.execDetached(["osprey-terminal", "--title", "Restore Home Folder", "--hold", "--", "osprey-backup", "restore-home", page.backup.stamp])
                        page.confirmHome = false
                    }
                }
            }
        }
    }

    Header { visible: page.choosing; text: I18n.tr("Choose a Backup Disk") }
    Group {
        visible: page.choosing
        Repeater {
            model: page.disks
            delegate: SRow {
                required property var modelData
                label: (modelData.label || modelData.model || modelData.path) + " · " + page.size(modelData.size)
                icon: "drive-harddisk-usb-symbolic"
                detail: modelData.path + (modelData.fstype ? " · " + modelData.fstype : "") + (modelData.ready ? " · ready for backups" : "")
                Button {
                    visible: modelData.ready
                    text: I18n.tr("Use This Disk")
                    primary: true
                    onClicked: { page.run(["use", modelData.uuid]); page.choosing = false }
                }
                Button {
                    visible: !modelData.ready
                    text: I18n.tr("Erase and Use…")
                    destructive: true
                    onClicked: page.confirmErase = modelData
                }
            }
        }
        SRow { visible: page.disks.length === 0; label: I18n.tr("Connect an external disk"); detail: I18n.tr("USB and Thunderbolt disks appear here.") }
        SRow { label: ""; Button { text: I18n.tr("Cancel"); onClicked: page.choosing = false } }
    }

    Rectangle {
        visible: page.confirmErase !== null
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
                text: I18n.tr("Erase “%1” (%2)?", page.confirmErase?.label || page.confirmErase?.model || page.confirmErase?.path || "", page.size(page.confirmErase?.size ?? 0))
                color: Theme.text
                font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: I18n.tr("Everything on ") + (page.confirmErase?.path ?? "") + " will be deleted and can't be recovered. The disk will be used only for Osprey backups."
                color: Theme.textDim
                font { family: Theme.font; pixelSize: Theme.t(12) }
            }
            RowLayout {
                Item { Layout.fillWidth: true }
                Button { text: I18n.tr("Cancel"); onClicked: page.confirmErase = null }
                Button {
                    text: I18n.tr("Erase")
                    destructive: true
                    onClicked: { page.run(["erase", page.confirmErase.path]); page.confirmErase = null; page.choosing = false }
                }
            }
        }
    }
}
