import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Services.Polkit

// Administrator password prompt (polkit agent), in the style of the macOS auth sheet.
PanelWindow {
    id: dlg
    readonly property var flow: agent.flow

    visible: agent.isActive && flow !== null
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: Qt.rgba(0, 0, 0, 0.3)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "osprey-polkit"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive   // surface only exists while visible

    PolkitAgent { id: agent }

    property bool wrong: false
    onVisibleChanged: if (visible) { pw.text = ""; wrong = false; Qt.callLater(() => pw.forceActiveFocus()) }

    Connections {
        target: dlg.flow
        function onAuthenticationFailed() { pw.text = ""; dlg.wrong = true; shake.restart() }
    }

    Rectangle {
        id: box
        anchors.centerIn: parent
        width: 320
        height: col.implicitHeight + 40
        radius: Theme.r(14)
        color: Theme.panel
        border.color: Theme.stroke
        GlassEdge {}

        SequentialAnimation {
            id: shake
            loops: 3
            NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: 10; duration: 40 }
            NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: -10; duration: 80 }
            NumberAnimation { target: box; property: "anchors.horizontalCenterOffset"; to: 0; duration: 40 }
        }

        ColumnLayout {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20 }
            spacing: 10
            IconImage {
                Layout.alignment: Qt.AlignHCenter
                implicitSize: 48
                source: Quickshell.iconPath("dialog-password", "system-lock-screen")
            }
            Text {
                Layout.fillWidth: true
                text: dlg.flow?.message ?? ""
                color: Theme.text
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
            }
            // Whose password: polkit offers the administrators (the sudo group). A standard account (separate
            // administrator, Setup Assistant) isn't one, so say who's asked for; click to switch between several.
            Text {
                id: who
                readonly property var ids: dlg.flow?.identities ?? []
                readonly property var sel: dlg.flow?.selectedIdentity ?? null
                Layout.fillWidth: true
                visible: sel !== null && (ids.length > 1 || sel.string !== "unix-user:" + Quickshell.env("USER"))
                text: I18n.tr("Administrator: %1", sel?.displayName || sel?.string.replace(/^unix-user:/, "") || "") + (ids.length > 1 ? "  ▾" : "")
                color: Theme.textDim
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                font { family: Theme.font; pixelSize: Theme.t(11) }
                MouseArea {
                    anchors.fill: parent
                    enabled: who.ids.length > 1
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        const i = who.ids.findIndex(x => x.string === who.sel?.string)
                        dlg.flow.selectedIdentity = who.ids[(i + 1) % who.ids.length]   // restarts the request for them
                        pw.text = ""; dlg.wrong = false; pw.forceActiveFocus()
                    }
                }
            }
            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: dlg.flow?.supplementaryMessage || (dlg.wrong ? "Incorrect password. Try again." : "")
                color: dlg.wrong || dlg.flow?.supplementaryIsError ? Theme.red : Theme.textDim
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                font { family: Theme.font; pixelSize: Theme.t(11) }
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 30
                radius: Theme.r(7)
                color: Qt.rgba(0, 0, 0, 0.3)
                border.color: pw.activeFocus ? Theme.accent : Theme.stroke
                TextInput {
                    id: pw
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    verticalAlignment: TextInput.AlignVCenter
                    echoMode: dlg.flow?.responseVisible ? TextInput.Normal : TextInput.Password
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.t(13) }
                    onAccepted: dlg.flow.submit(text)
                    Keys.onEscapePressed: dlg.flow.cancelAuthenticationRequest()
                    Text {
                        visible: !pw.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: (dlg.flow?.inputPrompt || "Password").replace(/:\s*$/, "")
                        color: Theme.textDim
                        font: pw.font
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                PushButton { Layout.fillWidth: true; text: I18n.tr("Cancel"); onClicked: dlg.flow.cancelAuthenticationRequest() }
                PushButton { Layout.fillWidth: true; text: I18n.tr("OK"); primary: true; onClicked: dlg.flow.submit(pw.text) }
            }
        }
    }
}
