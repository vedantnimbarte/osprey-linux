import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// ⌘⇧5: screenshot and screen recording toolbar, like macOS.
PanelWindow {
    id: cap

    visible: false
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: Qt.rgba(0, 0, 0, 0.12)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "osprey-capture"     // dimmed, not frosted (the toolbar itself is opaque enough)
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive   // surface only exists while visible

    property bool mic: false
    property var pending: null

    function toggle() { visible = !visible }
    // Hide the toolbar first so it isn't in the picture.
    function run(cmd) { pending = cmd; visible = false; later.restart() }
    Timer { id: later; interval: 250; onTriggered: { if (cap.pending) Quickshell.execDetached(cap.pending); cap.pending = null } }

    IpcHandler {
        target: "capture"
        function toggle(): void { if (Recorder.active) Recorder.stop(); else cap.toggle() }
    }
    onVisibleChanged: if (visible) Qt.callLater(() => bar.forceActiveFocus())

    MouseArea { anchors.fill: parent; onClicked: cap.visible = false }

    Rectangle {
        id: bar
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 110 }
        width: row.implicitWidth + 20
        height: 64
        radius: Theme.r(14)
        color: Theme.panel
        border.color: Theme.stroke
        GlassEdge {}
        focus: true
        Keys.onEscapePressed: cap.visible = false
        MouseArea { anchors.fill: parent }

        RowLayout {
            id: row
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: [
                    ["video-display-symbolic", "Screen", ["osprey-screenshot", "screen"]],
                    ["window-new-symbolic", "Window", ["osprey-screenshot", "pick"]],
                    ["edit-select-all-symbolic", "Portion", ["osprey-screenshot", "area"]],
                    null,
                    ["media-record-symbolic", "Record Screen", "screen"],
                    ["camera-video-symbolic", "Record Portion", "area"],
                ]
                delegate: Loader {
                    required property var modelData
                    sourceComponent: modelData === null ? sep : tool
                    Component {
                        id: sep
                        Rectangle { implicitWidth: 1; implicitHeight: 40; color: Theme.stroke }
                    }
                    Component {
                        id: tool
                        Rectangle {
                            implicitWidth: Math.max(64, label.implicitWidth + 16)
                            implicitHeight: 52
                            radius: Theme.r(9)
                            color: mouse.containsMouse ? Theme.hover : "transparent"
                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 3
                                SymIcon { Layout.alignment: Qt.AlignHCenter; implicitSize: 20; source: Quickshell.iconPath(modelData[0], true) }
                                Text { id: label; Layout.alignment: Qt.AlignHCenter; text: modelData[1]; color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(11) } }
                            }
                            MouseArea {
                                id: mouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: cap.run(Array.isArray(modelData[2]) ? modelData[2]
                                                   : ["osprey-record", "start", modelData[2]].concat(cap.mic ? ["--mic"] : []))
                            }
                        }
                    }
                }
            }

            Rectangle { implicitWidth: 1; implicitHeight: 40; color: Theme.stroke }

            // Microphone on/off for recordings.
            Rectangle {
                implicitWidth: 64
                implicitHeight: 52
                radius: Theme.r(9)
                color: cap.mic ? Theme.accent : (micMouse.containsMouse ? Theme.hover : "transparent")
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 3
                    SymIcon { Layout.alignment: Qt.AlignHCenter; implicitSize: 20; source: Quickshell.iconPath(cap.mic ? "audio-input-microphone-symbolic" : "microphone-disabled-symbolic", true); color: cap.mic ? Theme.onAccent : Theme.text }
                    Text { Layout.alignment: Qt.AlignHCenter; text: I18n.tr("Microphone"); color: cap.mic ? Theme.onAccent : Theme.text; font { family: Theme.font; pixelSize: Theme.t(11) } }
                }
                MouseArea { id: micMouse; anchors.fill: parent; hoverEnabled: true; onClicked: cap.mic = !cap.mic }
            }
        }
    }
    Text {
        anchors { horizontalCenter: parent.horizontalCenter; top: bar.bottom; topMargin: 8 }
        text: "Screenshots go to Pictures/Screenshots and the clipboard · recordings to Videos · ⌃⌘Esc stops recording"
        color: "white"
        style: Text.Outline
        styleColor: Qt.rgba(0, 0, 0, 0.4)
        font { family: Theme.font; pixelSize: Theme.t(11) }
    }
}
