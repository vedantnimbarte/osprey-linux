import QtQuick
import QtQuick.Layouts
import Quickshell
import "ui"

Page {
    id: page
    title: I18n.tr("Desktop & Dock")

    readonly property var cornerActions: [["", "—"], ["mission", "Overview"], ["spotlight", "Search"],
                                          ["notifications", "Notification Center"], ["store", "App Store"],
                                          ["lock", "Lock Screen"], ["desktop", "Show Desktop"]]
    function corner(k) { return (Theme.prefs.hotCorners ?? {})[k] ?? "" }

    Header { text: I18n.tr("Desktop") }
    Group {
        SRow {
            label: I18n.tr("Show files on the desktop")
            detail: I18n.tr("What's in your Desktop folder appears as icons on the main screen.")
            Toggle { checked: Theme.prefs.desktopFiles; onToggled: on => Theme.set("desktopFiles", on) }
        }
    }

    Header { text: I18n.tr("Dock") }
    Group {
        SRow {
            label: I18n.tr("Size")
            Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Small"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
            SliderControl {
                property int shownSize: 0
                from: 32; to: 80; stepSize: 2
                value: Theme.prefs.dockSize
                // The dock follows the slider live; saving (which moves snapped windows) waits for release.
                onMoved: v => {
                    if (Math.round(v) === shownSize) return
                    shownSize = Math.round(v)
                    Quickshell.execDetached(["qs", "ipc", "-p", "/usr/share/osprey/shell", "call", "dock", "preview", String(shownSize)])
                }
                onReleased: v => { shownSize = 0; Theme.set("dockSize", Math.round(v)) }
            }
            Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Large"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
        }
        SRow {
            label: I18n.tr("Magnification")
            detail: I18n.tr("Icons grow as the pointer passes over them.")
            SliderControl {
                visible: Theme.prefs.dockMagnify > 0
                from: 0.2; to: 1; stepSize: 0.05
                value: Theme.prefs.dockMagnify
                onReleased: v => Theme.set("dockMagnify", Math.round(v * 20) / 20)
            }
            Toggle { checked: Theme.prefs.dockMagnify > 0; onToggled: on => Theme.set("dockMagnify", on ? 0.55 : 0) }
        }
        SRow {
            label: I18n.tr("Position on screen")
            Segmented {
                options: [["left", "Left"], ["bottom", "Bottom"], ["right", "Right"]]
                value: Theme.prefs.dockPosition
                onPicked: v => Theme.set("dockPosition", v)
            }
        }
        SRow {
            label: I18n.tr("Automatically hide and show the Dock")
            detail: I18n.tr("Windows can use the whole screen; the Dock comes back when the pointer reaches its edge.")
            Toggle { checked: Theme.prefs.dockAutohide; onToggled: on => Theme.set("dockAutohide", on) }
        }
    }

    Header { text: I18n.tr("Windows") }
    Group {
        SRow {
            label: I18n.tr("New desktops")
            detail: I18n.tr("Floating windows you arrange yourself, or tiled side by side. ⌃⌘T switches the current desktop.")
            Segmented {
                options: [["floating", "Floating"], ["tiling", "Tiling"]]
                value: Theme.prefs.windows
                onPicked: v => Theme.set("windows", v)
            }
        }
    }

    Caption { text: "Drag a window to a screen edge to fill half of it, or near a corner for a quarter. More layouts are in the Window menu (⌥⌘U/I/J/K quarters, ⌥⌘D/F/G thirds)." }

    Header { text: I18n.tr("Hot Corners") }
    Group {
        Item {
            Layout.fillWidth: true
            implicitHeight: 190
            Rectangle {      // the screen
                anchors.centerIn: parent
                width: 230; height: 140; radius: 8
                color: Theme.hover
                border.color: Theme.stroke
                Image {
                    anchors { fill: parent; margins: 4 }
                    source: Theme.prefs.wallpaper.startsWith("/") ? "file://" + Theme.prefs.wallpaper : Theme.shareUrl + "/wallpapers/" + Theme.prefs.wallpaper + ".jpg"
                    sourceSize: Qt.size(460, 280)
                    fillMode: Image.PreserveAspectCrop
                    opacity: 0.8
                }
            }
            Repeater {
                model: [["tl", 0, 0], ["tr", 1, 0], ["bl", 0, 1], ["br", 1, 1]]
                delegate: Select {
                    required property var modelData
                    width: 170
                    x: modelData[1] ? parent.width / 2 + 125 : parent.width / 2 - 125 - width
                    y: modelData[2] ? 140 : 24
                    options: page.cornerActions
                    value: page.corner(modelData[0])
                    onPicked: v => Theme.setIn("hotCorners", modelData[0], v)
                }
            }
        }
    }
    Caption { text: I18n.tr("Move the pointer into a corner of the screen to start an action.") }
}
