//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark
//@ pragma AppId osprey-disks
// Osprey Disk Utility: disks and their volumes; mount, unmount, eject, check, rename and erase.
// The list is `osprey-disks list --json`, refreshed whenever udisks reports a change. Mounting and ejecting
// go through udisks (no password); erase, rename, check and S.M.A.R.T. through pkexec disks-root, which
// never touches the disk Osprey runs from. Started by `osprey-disks [DEVICE]`; quits when its window closes.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"

ShellRoot {
    id: root

    property var disks: []
    property var formats: []             // formats this computer can erase to
    property bool smartTool: false
    property var smart: ({})             // disk path -> "Verified" / "Failing" / "Not supported"
    // Selected volume path, or "disk:" + path for a whole disk (a filesystem straight on a disk shares its path).
    property string sel: Quickshell.env("OSPREY_DISKS_SELECT") || ""
    readonly property var cur: {         // { disk, vol }; vol is null when a whole disk is selected
        for (const d of disks) for (const v of d.volumes) if (v.path === sel) return { disk: d, vol: v }
        for (const d of disks) if ("disk:" + d.path === sel || d.path === sel) return { disk: d, vol: null }
        return disks.length ? { disk: disks[0], vol: null } : null
    }
    readonly property var d: cur?.disk ?? null
    readonly property var v: cur?.vol ?? null
    readonly property string selKey: v ? v.path : d ? "disk:" + d.path : ""
    onSelChanged: { erasing = false; renaming = false; action = "" }

    // ---------------------------------------------------------------- names
    readonly property var fsNames: ({ ext4: "ext4 (Linux)", ext3: "ext3 (Linux)", ext2: "ext2 (Linux)", btrfs: "Btrfs (Linux)",
                                      vfat: "MS-DOS (FAT)", fat32: "MS-DOS (FAT32)", exfat: "ExFAT", ntfs: "NTFS (Windows)",
                                      crypto_LUKS: "Encrypted (LUKS)", swap: "Swap", iso9660: "Disc image (ISO 9660)" })
    readonly property var formatNames: ({ exfat: "ExFAT (Mac, Windows, Linux)", fat32: "MS-DOS (FAT32)", ext4: "ext4 (Linux)",
                                          btrfs: "Btrfs (Linux)", ntfs: "NTFS (Windows)" })
    readonly property var nameMax: ({ ext4: 16, fat32: 11, exfat: 15, ntfs: 32, btrfs: 32 })
    readonly property var tranNames: ({ usb: "USB", nvme: "NVMe", sata: "SATA", ata: "ATA", sas: "SAS", scsi: "SCSI",
                                        mmc: "SD card", virtio: "Virtual", thunderbolt: "Thunderbolt" })
    readonly property var palette: ["#0a84ff", "#30d158", "#ff9f0a", "#bf5af2", "#ff375f", "#64d2ff", "#ffd60a"]
    function diskName(d) { return d.model || (d.rom ? "Optical Drive" : d.name) }
    function volName(v) { return v.label || (v.locked ? "Encrypted Volume" : v.name) }
    function diskIcon(d) { return d.rom ? "media-optical" : d.external ? "drive-removable-media" : "drive-harddisk" }
    function size(b) {
        return b >= 1e12 ? (b / 1e12).toFixed(2) + " TB" : b >= 1e9 ? (b / 1e9).toFixed(1) + " GB"
             : b >= 1e6 ? Math.round(b / 1e6) + " MB" : Math.round(b / 1e3) + " KB"
    }
    function formatOf(fs) { return fs.startsWith("ext") ? "ext4" : fs === "vfat" ? "fat32" : fs }
    function nameOk(fs, n) { return /^[A-Za-z0-9][A-Za-z0-9 ._-]*$/.test(n) && n.length <= (nameMax[fs] ?? 0) }
    function rootOk(p) { return /^\/dev\/[a-z0-9]+$/.test(p ?? "") }

    // ---------------------------------------------------------------- what can be done with the selection
    readonly property bool canMount: !!v && !v.mounts.length && v.fstype !== "" && !v.locked && v.fstype !== "swap"
    readonly property bool canUnmount: !!v && v.mounts.length > 0 && !v.system
    readonly property bool canEject: !!d && d.external && !d.system
    readonly property bool canCheck: !!v && rootOk(v.path) && ["ext2", "ext3", "ext4", "btrfs", "vfat", "exfat", "ntfs"].includes(v.fstype)
    readonly property bool canRename: !!v && rootOk(v.path) && !v.system && Object.keys(nameMax).includes(formatOf(v.fstype))
    // A volume's partition (on any disk but the system one), or a whole external disk.
    readonly property string eraseTarget: v ? v.part : (d?.path ?? "")
    readonly property bool wholeDisk: !!d && eraseTarget === d.path
    readonly property bool canErase: !!d && !d.system && rootOk(eraseTarget) && (!wholeDisk || d.external) && formats.length > 0

    // ---------------------------------------------------------------- processes
    Process {
        id: list
        running: true
        command: ["osprey-disks", "list", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                let r
                try { r = JSON.parse(text) } catch (e) { return }
                root.disks = r.disks; root.formats = r.formats; root.smartTool = r.smart
            }
        }
    }
    Process {          // a line for every change udisks sees (plugged, mounted, renamed…)
        running: true
        command: ["udisksctl", "monitor"]
        stdout: SplitParser { onRead: refresh.restart() }
    }
    Timer { id: refresh; interval: 400; onTriggered: list.running = true }

    property string busy: ""        // what's running now, e.g. "Erasing…"
    property string action: ""      // the last action: mount, erase, check…
    property int code: 0
    property string out: ""
    property string err: ""
    Process {
        id: act
        stdout: StdioCollector { onStreamFinished: root.out = text.trim() }
        stderr: StdioCollector { onStreamFinished: root.err = text.trim() }
        onExited: code => { root.code = code; root.busy = ""; list.running = true }
    }
    function run(what, label, cmd) {
        if (act.running) return
        action = what; busy = label; out = ""; err = ""; code = 0
        erasing = false; renaming = false
        act.command = cmd
        act.running = true
    }
    function admin(what, label, args) { run(what, label, ["pkexec", "/usr/lib/osprey/disks-root"].concat(args)) }

    Process {
        id: smartProc
        property string disk
        stdout: StdioCollector {
            onStreamFinished: {
                const s = Object.assign({}, root.smart)
                s[smartProc.disk] = text.trim() || "Couldn't read"
                root.smart = s
            }
        }
    }
    function checkSmart() { smartProc.disk = d.path; smartProc.command = ["pkexec", "/usr/lib/osprey/disks-root", "smart", d.path]; smartProc.running = true }

    property bool erasing: false
    property bool renaming: false
    property string eraseFs: "exfat"
    function startErase() {
        const want = d.external ? "exfat" : "ext4"
        eraseFs = formats.includes(want) ? want : formats.includes("fat32") && d.external ? "fat32" : formats[0]
        eraseName.text = "Untitled"
        renaming = false; erasing = true; action = ""
    }
    function startRename() { renameName.text = v.label; erasing = false; renaming = true; action = "" }

    IpcHandler {
        target: "disks"
        function open(dev: string): void { if (dev) root.sel = dev }
    }

    FloatingWindow {
        id: win
        visible: true
        title: I18n.tr("Disk Utility")
        implicitWidth: 960
        implicitHeight: 640
        minimumSize: Qt.size(780, 480)
        color: Theme.window
        onVisibleChanged: if (!visible) Qt.quit()

        TitleDrag {}                                 // sidebar top: under the window buttons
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
                    spacing: 1
                    WindowDots { window: win; Layout.leftMargin: 4; Layout.bottomMargin: 12 }
                    Repeater {
                        model: {
                            const out = []
                            for (const ext of [false, true]) {
                                const ds = root.disks.filter(d => d.external === ext)
                                if (ds.length) out.push({ head: ext ? "External" : "Internal" })
                                for (const d of ds) {
                                    out.push({ path: "disk:" + d.path, disk: d })
                                    for (const v of d.volumes) out.push({ path: v.path, vol: v })
                                }
                            }
                            return out
                        }
                        delegate: Item {
                            id: item
                            required property var modelData
                            readonly property bool on: !modelData.head && root.selKey === modelData.path
                            Layout.fillWidth: true
                            implicitHeight: modelData.head ? 26 : modelData.vol ? 38 : 30
                            Text {
                                visible: !!item.modelData.head
                                anchors { left: parent.left; leftMargin: 8; bottom: parent.bottom; bottomMargin: 5 }
                                text: item.modelData.head ?? ""
                                color: Theme.textDim
                                font { family: Theme.font; pixelSize: Theme.t(11); weight: Font.DemiBold }
                            }
                            Rectangle {
                                visible: !item.modelData.head
                                anchors.fill: parent
                                radius: 6
                                color: item.on ? Theme.selected : (rowMouse.containsMouse ? Theme.hover : "transparent")
                                border.color: item.on ? Theme.selectedEdge : "transparent"
                            }
                            RowLayout {
                                visible: !item.modelData.head
                                anchors { fill: parent; leftMargin: item.modelData.vol ? 26 : 8; rightMargin: 8 }
                                spacing: 8
                                Icon {
                                    implicitSize: item.modelData.vol ? 16 : 20
                                    name: item.modelData.disk ? root.diskIcon(item.modelData.disk)
                                        : item.modelData.vol?.locked ? "dialog-password-symbolic" : "drive-harddisk-symbolic"
                                    color: item.on ? Theme.selectedText : Theme.text
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 3
                                    Text {
                                        Layout.fillWidth: true
                                        text: item.modelData.disk ? root.diskName(item.modelData.disk) : item.modelData.vol ? root.volName(item.modelData.vol) : ""
                                        color: item.on ? Theme.selectedText : Theme.text
                                        elide: Text.ElideRight
                                        font { family: Theme.font; pixelSize: Theme.t(13) }
                                    }
                                    UsageBar {
                                        visible: item.modelData.vol?.used !== null && item.modelData.vol?.used !== undefined
                                        Layout.fillWidth: true
                                        implicitHeight: 3
                                        frac: (item.modelData.vol?.used ?? 0) / Math.max(1, item.modelData.vol?.size ?? 1)
                                        fill: item.on ? Theme.selectedText : frac > 0.9 ? Theme.red : Theme.accent
                                    }
                                }
                            }
                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                enabled: !item.modelData.head
                                hoverEnabled: true
                                onClicked: root.sel = item.modelData.path
                            }
                        }
                    }
                    Text {
                        visible: root.disks.length === 0
                        Layout.leftMargin: 8
                        text: I18n.tr("No disks")
                        color: Theme.textDim
                        font { family: Theme.font; pixelSize: Theme.t(12) }
                    }
                    Item { Layout.fillHeight: true }
                }
            }

            // ------------------------------------------------------------ detail
            Page {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.cur !== null
                title: root.v ? root.volName(root.v) : root.d ? root.diskName(root.d) : ""

                Text {
                    Layout.fillWidth: true
                    Layout.topMargin: -6
                    elide: Text.ElideRight
                    color: Theme.textDim
                    font { family: Theme.font; pixelSize: Theme.t(12) }
                    text: !root.cur ? "" : root.v
                        ? [root.size(root.v.size), root.fsNames[root.v.fstype] ?? (root.v.fstype || "Not formatted"),
                           root.v.mounts.length ? "mounted at " + root.v.mounts[0] : root.v.locked ? "locked" : "not mounted"].join(" · ")
                        : [root.size(root.d.size), (root.tranNames[root.d.tran] ?? "Internal") + (root.d.external ? " external disk" : " disk"),
                           root.d.volumes.length + (root.d.volumes.length === 1 ? " volume" : " volumes")].join(" · ")
                }

                Flow {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    spacing: 8
                    Button { visible: root.canMount; text: I18n.tr("Mount"); enabled: !root.busy; onClicked: root.run("mount", "Mounting…", ["udisksctl", "mount", "-b", root.v.path]) }
                    Button { visible: root.canUnmount; text: I18n.tr("Unmount"); enabled: !root.busy; onClicked: root.run("unmount", "Unmounting…", ["udisksctl", "unmount", "-b", root.v.path]) }
                    Button { visible: !!root.v && root.v.mounts.length > 0; text: I18n.tr("Open in Files"); onClicked: Quickshell.execDetached(["xdg-open", root.v.mounts[0]]) }
                    Button { visible: root.canEject; text: I18n.tr("Eject"); enabled: !root.busy; onClicked: root.run("eject", "Ejecting…", ["osprey-disks", "eject", root.d.path]) }
                    Button { visible: root.canCheck; text: I18n.tr("Check…"); enabled: !root.busy; onClicked: root.admin("check", "Checking " + root.volName(root.v) + "… (nothing is changed)", ["check", root.v.path]) }
                    Button { visible: root.canRename; text: I18n.tr("Rename…"); enabled: !root.busy; onClicked: root.startRename() }
                    Button { visible: root.canErase; text: I18n.tr("Erase…"); destructive: true; enabled: !root.busy; onClicked: root.startErase() }
                }

                // -------------------------------------------------------- progress and results
                Rectangle {
                    visible: root.busy !== "" || (root.action !== "" && root.code !== 0 && root.code !== 126) || (root.action === "check" && root.code === 0 && root.busy === "")
                    readonly property bool failed: root.busy === "" && root.code !== 0
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    implicitHeight: resultCol.implicitHeight + 24
                    radius: Theme.r(10)
                    color: failed ? Qt.rgba(1, 0.27, 0.23, 0.12) : Theme.group
                    border.color: failed ? Theme.red : Theme.stroke
                    ColumnLayout {
                        id: resultCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                        spacing: 6
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
                            text: root.busy !== "" ? root.busy
                                : root.code === 0 ? "No problems found."
                                : root.action === "check" ? "The check found problems, or couldn't run."
                                : (root.err.split("\n").pop() || "That didn't work (error " + root.code + ").")
                        }
                        Text {      // the check's own report (last lines)
                            visible: root.action === "check" && root.busy === "" && (root.out + root.err) !== ""
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: Theme.textDim
                            font { family: "JetBrains Mono"; pixelSize: Theme.t(11) }
                            text: (root.out + "\n" + root.err).trim().split("\n").slice(-12).join("\n")
                        }
                    }
                }

                // -------------------------------------------------------- rename
                Group {
                    visible: root.renaming && !!root.v
                    SRow {
                        label: I18n.tr("New name")
                        detail: root.v ? "Up to " + (root.nameMax[root.formatOf(root.v.fstype)] ?? 0) + " letters, digits, spaces and . _ -"
                                       + (["vfat", "exfat", "ntfs"].includes(root.v.fstype) && root.v.mounts.length ? ". Unmount it first." : "") : ""
                        Field { id: renameName; implicitWidth: 200; onAccepted: renameOk.clicked() }
                        Button { text: I18n.tr("Cancel"); onClicked: root.renaming = false }
                        Button {
                            id: renameOk
                            text: I18n.tr("Rename")
                            primary: true
                            enabled: !!root.v && root.nameOk(root.formatOf(root.v.fstype), renameName.text)
                            onClicked: if (enabled) root.admin("rename", "Renaming…", ["label", root.v.path, renameName.text])
                        }
                    }
                }

                // -------------------------------------------------------- erase (red, like Time Machine's)
                Rectangle {
                    visible: root.erasing && root.canErase
                    Layout.fillWidth: true
                    Layout.topMargin: 6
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
                            text: I18n.tr("Erase “%1”?", root.wholeDisk ? (root.d ? root.diskName(root.d) : "") : (root.v ? root.volName(root.v) : ""))
                            color: Theme.text
                            font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
                        }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: I18n.tr("Everything on ") + root.eraseTarget + " will be deleted and can't be recovered."
                                + (root.wholeDisk ? " The disk gets a new GUID partition table with one volume." : "")
                            color: Theme.textDim
                            font { family: Theme.font; pixelSize: Theme.t(12) }
                        }
                        RowLayout {
                            spacing: 10
                            Text { Layout.preferredWidth: 56; text: I18n.tr("Name"); color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(12) } }
                            Field { id: eraseName; implicitWidth: 220 }
                        }
                        RowLayout {
                            spacing: 10
                            Text { Layout.preferredWidth: 56; text: I18n.tr("Format"); color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(12) } }
                            Select {
                                implicitWidth: 220
                                options: root.formats.map(f => [f, root.formatNames[f] ?? f])
                                value: root.eraseFs
                                onPicked: f => root.eraseFs = f
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: I18n.tr("Up to ") + (root.nameMax[root.eraseFs] ?? 0) + " letters, digits, spaces and . _ -"
                                + (root.eraseFs === "fat32" ? " (shown in capitals)." : ".")
                            color: root.nameOk(root.eraseFs, eraseName.text) ? Theme.textDim : Theme.red
                            font { family: Theme.font; pixelSize: Theme.t(11) }
                        }
                        RowLayout {
                            Item { Layout.fillWidth: true }
                            Button { text: I18n.tr("Cancel"); onClicked: root.erasing = false }
                            Button {
                                text: I18n.tr("Erase")
                                destructive: true
                                enabled: root.nameOk(root.eraseFs, eraseName.text)
                                onClicked: root.admin("erase", "Erasing " + root.eraseTarget + "…", ["erase", root.eraseTarget, root.eraseFs, eraseName.text])
                            }
                        }
                    }
                }

                // -------------------------------------------------------- usage
                Group {
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 62
                        // A volume: used and free. A disk: its volumes side by side.
                        UsageBar {
                            visible: !!root.v
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                            implicitHeight: 14
                            frac: root.v && root.v.used !== null ? root.v.used / Math.max(1, root.v.size) : 0
                        }
                        Rectangle {
                            visible: !root.v
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                            height: 14
                            radius: 7
                            color: Theme.track
                            clip: true
                            Row {
                                anchors.fill: parent
                                spacing: 1
                                Repeater {
                                    model: root.v ? [] : (root.d?.volumes ?? [])
                                    delegate: Rectangle {
                                        required property var modelData
                                        required property int index
                                        width: Math.max(2, parent.parent.width * modelData.size / Math.max(1, root.d.size) - 1)
                                        height: 14
                                        color: root.palette[index % root.palette.length]
                                    }
                                }
                            }
                        }
                        Flow {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
                            spacing: 16
                            Repeater {
                                model: root.v
                                    ? (root.v.used !== null ? [["Used", root.size(root.v.used), Theme.accent], ["Free", root.size(root.v.avail ?? 0), Theme.track]]
                                                           : [["Capacity", root.size(root.v.size), Theme.track]])
                                    : (root.d?.volumes ?? []).map((x, i) => [root.volName(x), root.size(x.size), root.palette[i % root.palette.length]])
                                delegate: Row {
                                    required property var modelData
                                    spacing: 6
                                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 9; height: 9; radius: 2; color: modelData[2] }
                                    Text { text: modelData[0]; color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(12) } }
                                    Text { text: modelData[1]; color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(12) } }
                                }
                            }
                        }
                    }
                }

                // -------------------------------------------------------- details
                Group {
                    Repeater {
                        model: !root.cur ? [] : root.v ? [
                            ["Mount point", root.v.mounts.join(", ") || "Not mounted"],
                            ["Format", root.fsNames[root.v.fstype] ?? (root.v.fstype || "None")],
                            ["Capacity", root.size(root.v.size)],
                            ["Used", root.v.used !== null ? root.size(root.v.used) : "—"],
                            ["Available", root.v.avail !== null ? root.size(root.v.avail) : "—"],
                            ["Device", root.v.path + (root.v.part !== root.v.path ? " (on " + root.v.part + ")" : "")],
                            ["UUID", root.v.uuid || "—"],
                            ["Connection", root.tranNames[root.d.tran] ?? "Internal"],
                        ] : [
                            ["Model", root.diskName(root.d)],
                            ["Capacity", root.size(root.d.size)],
                            ["Connection", root.tranNames[root.d.tran] ?? "Internal"],
                            ["Device", root.d.path],
                            ["Volumes", String(root.d.volumes.length)],
                        ]
                        delegate: SRow {
                            required property var modelData
                            label: modelData[0]
                            Text {
                                text: modelData[1]
                                color: Theme.textDim
                                font { family: Theme.font; pixelSize: Theme.t(12) }
                            }
                        }
                    }
                    SRow {
                        visible: !root.v && !!root.d && !root.d.rom
                        label: I18n.tr("S.M.A.R.T. status")
                        detail: root.smartTool ? "The disk's own health report." : "Install smartmontools to read the disk's health report."
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.d ? (root.smart[root.d.path] ?? "") : ""
                            color: (root.d && root.smart[root.d.path] === "Failing") ? Theme.red : Theme.textDim
                            font { family: Theme.font; pixelSize: Theme.t(12); weight: Font.DemiBold }
                        }
                        Button { visible: root.smartTool; text: I18n.tr("Check"); enabled: !smartProc.running; onClicked: root.checkSmart() }
                    }
                }
                Caption {
                    visible: !!root.d && root.d.system
                    text: I18n.tr("Osprey runs from this disk, so it can't be erased or renamed here.")
                }
            }
        }
    }
}
