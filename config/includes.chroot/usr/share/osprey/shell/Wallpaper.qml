pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Desktop picture on every screen: settings.json "wallpaper" (the theme's, or one you chose in
// System Settings > Appearance). ~/.config/osprey/wallpaper.jpg wins over the theme's pictures.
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

    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property ShellScreen modelData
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
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: m => {
                    at.x = m.x; at.y = m.y
                    menu.upward = m.y > parent.height / 2
                    menu.open(at, [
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
