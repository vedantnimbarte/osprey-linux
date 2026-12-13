pragma Singleton
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import "logic.js" as Logic

// Desktop picture on every screen: settings.json "wallpaper" (the theme's, or one you chose in
// System Settings > Appearance). ~/.config/osprey/wallpaper.jpg wins over the theme's pictures.
// On the first screen it also shows the Desktop folder as icons (Desktop & Dock › Show files on the desktop).
Singleton {
    id: root
    readonly property string home: Quickshell.env("HOME")
    readonly property string custom: home + "/.config/osprey/wallpaper.jpg"
    property bool hasCustom: false
    readonly property string w: Theme.wallpaper
    readonly property bool fromTheme: !w.startsWith("/") || w.startsWith(Theme.share + "/")
                                      || w.startsWith(home + "/.local/share/osprey/themes/")
    readonly property string path: hasCustom && fromTheme ? "file://" + custom
                                 : w.startsWith("/") ? "file://" + w : Theme.shareUrl + "/wallpapers/" + w + ".jpg"

    Process {
        running: true
        command: ["test", "-f", root.custom]
        onExited: code => root.hasCustom = code === 0
    }

    // The Desktop folder (made if missing), watched by FolderListModel: it lists again on change, no polling.
    property string desktopDir: ""
    Process {
        running: true
        command: ["sh", "-c", "d=$(xdg-user-dir DESKTOP 2>/dev/null); [ -n \"$d\" ] || d=$HOME/Desktop; mkdir -p \"$d\" && printf %s \"$d\""]
        stdout: StdioCollector { onStreamFinished: root.desktopDir = text }
    }
    LazyLoader {
        id: files
        active: Theme.desktopFiles && root.desktopDir !== ""
        FolderListModel {
            folder: "file://" + root.desktopDir
            showDirsFirst: true
            sortCaseSensitive: false
        }
    }
    readonly property var desktop: files.item      // null while turned off

    function openFile(path, dir) { Quickshell.execDetached(dir ? ["osprey-files", path] : ["xdg-open", path]) }
    function newFolder() {
        const names = []
        for (let i = 0; i < desktop.count; i++) names.push(desktop.get(i, "fileName"))
        Quickshell.execDetached(["mkdir", "--", desktopDir + "/" + Logic.untitledFolder(names)])     // never -p: a taken name fails
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property ShellScreen modelData
            property string picked: ""        // the desktop icon clicked last (its path)
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "black"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "osprey-wallpaper"
            Image {
                id: pic
                anchors.fill: parent
                source: root.path
                fillMode: Image.PreserveAspectCrop
                // Decode at screen size only: a 4K JPEG at full size costs ~33 MB of RAM.
                sourceSize: Qt.size(parent.width * (modelData.devicePixelRatio || 1), parent.height * (modelData.devicePixelRatio || 1))
                asynchronous: true
                cache: false
            }
            LiveRings {
                spec: Theme.hud && !(root.hasCustom && root.fromTheme) ? (Theme.rings[root.w] ?? null) : null
                // The picture is cropped to the screen: find where its point (x, y) lands.
                x: (parent.width - pic.paintedWidth) / 2 + (spec?.[0] ?? 0) * pic.paintedWidth - width / 2
                y: (parent.height - pic.paintedHeight) / 2 + (spec?.[1] ?? 0) * pic.paintedHeight - height / 2
                scaleBy: pic.paintedHeight
            }

            // Right-click on the bare desktop. Windows and widget cards sit above this layer, so they keep theirs.
            Item { id: at; width: 0; height: 0 }
            Menu { id: menu; screen: modelData }
            function popup(x, y, items) {
                at.x = x; at.y = y
                menu.upward = y > height / 2
                menu.open(at, items)
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: m => {
                    win.picked = ""
                    if (m.button !== Qt.RightButton) return
                    win.popup(m.x, m.y, [
                        ...(root.desktop ? [{ text: I18n.tr("New Folder"), action: root.newFolder }, { sep: true }] : []),
                        { text: I18n.tr("Change Wallpaper…"), action: () => Quickshell.execDetached(["osprey-settings", "appearance"]) },
                        { text: I18n.tr("Edit Widgets"), action: () => WidgetData.all.some(id => WidgetData.on(id))
                              ? WidgetData.editing = true : Quickshell.execDetached(["osprey-settings", "widgets"]) },
                        { sep: true },
                        { text: I18n.tr("Open Terminal"), action: () => Quickshell.execDetached(["osprey-terminal"]) },
                        { text: I18n.tr("Open Files"), action: () => Quickshell.execDetached(["osprey-files"]) },
                        { sep: true },
                        { text: I18n.tr("Desktop & Dock Settings…"), action: () => Quickshell.execDetached(["osprey-settings", "desktop"]) }
                    ])
                }
            }

            // Files on the desktop, first screen only: a grid from the top left, clear of the bar and dock (widgets
            // take the top right). Only the icons themselves take clicks; the rest is the bare desktop above.
            Repeater {
                model: modelData === Quickshell.screens[0] ? root.desktop : null
                delegate: Item {
                    id: icon
                    required property int index
                    required property string fileName
                    required property string filePath
                    required property url fileUrl
                    required property bool fileIsDir
                    readonly property bool on: win.picked === filePath
                    readonly property string kind: fileIsDir ? "folder" : Logic.fileIcon(fileName)
                    readonly property var cell: Logic.iconCell(index, win.height, {
                        left: 14 + (Theme.dockEdge === "left" ? Theme.dockReserve : 0), top: Theme.barHeight + 14,
                        bottom: 14 + (Theme.dockEdge === "bottom" ? Theme.dockReserve : 0), w: 96, h: 104 })
                    x: cell[0]
                    y: cell[1]
                    width: 96
                    height: 104

                    Rectangle {          // a soft wash behind the picked icon
                        visible: icon.on
                        x: 14; y: 0; width: 68; height: 68
                        radius: Theme.r(8)
                        color: Theme.a("black", 0.25)
                    }
                    IconImage {
                        id: glyph
                        x: 20; y: 6
                        implicitSize: 56
                        visible: thumb.status !== Image.Ready
                        source: Quickshell.iconPath(icon.kind, "text-x-generic")
                    }
                    Image {              // pictures show themselves
                        id: thumb
                        anchors.fill: glyph
                        source: icon.kind === "image-x-generic" ? icon.fileUrl : ""
                        sourceSize: Qt.size(112, 112)
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                    }
                    Rectangle {
                        anchors { horizontalCenter: parent.horizontalCenter; top: glyph.bottom; topMargin: 6 }
                        width: label.width + 8
                        height: label.height + 2
                        radius: Theme.r(4)
                        color: icon.on ? Theme.selected : "transparent"
                        border.color: icon.on ? Theme.selectedEdge : "transparent"
                        Text {
                            id: label
                            anchors.centerIn: parent
                            width: Math.min(implicitWidth, 86)
                            text: icon.fileName
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            // White with a shadow reads on any picture.
                            color: icon.on ? Theme.selectedText : "white"
                            style: icon.on ? Text.Normal : Text.Raised
                            styleColor: Qt.rgba(0, 0, 0, 0.6)
                            font { family: Theme.font; pixelSize: Theme.t(12) }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onPressed: win.picked = icon.filePath
                        onDoubleClicked: m => { if (m.button === Qt.LeftButton) root.openFile(icon.filePath, icon.fileIsDir) }
                        onClicked: m => {
                            if (m.button !== Qt.RightButton) return
                            const p = mapToItem(null, m.x, m.y), path = icon.filePath, dir = icon.fileIsDir
                            win.popup(p.x, p.y, [
                                { text: I18n.tr("Open"), action: () => root.openFile(path, dir) },
                                // a file opens its folder with it selected; a folder would open itself
                                { text: I18n.tr("Show in Files"), action: () => Quickshell.execDetached(["osprey-files", dir ? root.desktopDir : path]) },
                                { sep: true },
                                { text: I18n.tr("Move to Trash"), action: () => Quickshell.execDetached(["gio", "trash", "--", path]) }
                            ])
                        }
                    }
                }
            }
        }
    }

    // HUD themes (theme.json "rings"): a dashed ring and three arcs turning slowly over the picture's own rings,
    // in opposite directions. Drawn once; turning them is cheap. Reduce motion keeps them still.
    component LiveRings: Item {
        id: lr
        property var spec: null           // [x, y, dashes radius, arcs radius], fractions of the picture
        property real scaleBy: 0
        visible: spec !== null && scaleBy > 0
        width: (spec?.[2] ?? 0) * scaleBy * 2 + 8
        height: width
        readonly property color tint: Theme.accent
        onTintChanged: { dashes.requestPaint(); arcs.requestPaint() }
        onWidthChanged: { dashes.requestPaint(); arcs.requestPaint() }
        function css(alpha) { return "rgba(" + Math.round(tint.r * 255) + "," + Math.round(tint.g * 255) + "," + Math.round(tint.b * 255) + "," + alpha + ")" }
        Canvas {
            id: dashes
            anchors.fill: parent
            onPaint: {
                const c = getContext("2d"), r = (lr.spec?.[2] ?? 0) * lr.scaleBy
                c.reset(); c.strokeStyle = lr.css(0.55); c.lineWidth = 2
                for (let i = 0; i < 90; i++) {
                    const a = i * 4 * Math.PI / 180
                    c.beginPath(); c.arc(width / 2, height / 2, r, a, a + 1.6 * Math.PI / 180); c.stroke()
                }
            }
            NumberAnimation on rotation { from: 0; to: 360; duration: 90000; loops: Animation.Infinite; running: Theme.motion && lr.visible }
        }
        Canvas {
            id: arcs
            anchors.fill: parent
            onPaint: {
                const c = getContext("2d"), r = (lr.spec?.[3] ?? 0) * lr.scaleBy
                c.reset(); c.strokeStyle = lr.css(0.8); c.lineWidth = Math.max(3, lr.scaleBy * 0.006)
                for (let i = 0; i < 3; i++) {
                    const a = i * 2 * Math.PI / 3
                    c.beginPath(); c.arc(width / 2, height / 2, r, a, a + 40 * Math.PI / 180); c.stroke()
                }
            }
            NumberAnimation on rotation { from: 360; to: 0; duration: 30000; loops: Animation.Infinite; running: Theme.motion && lr.visible }
        }
    }
}
