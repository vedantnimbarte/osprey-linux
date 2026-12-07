import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import Quickshell.Services.Mpris

// Control Center: Wi-Fi, Bluetooth, Focus, tiling, display, sound, energy mode, now playing.
Popover {
    id: cc
    panelWidth: 320

    property string detail: ""          // "", "wifi", "bt"
    property var askPsk: null            // Wi-Fi network waiting for a password
    property real brightness: -1         // -1 = no backlight

    readonly property var wifiDev: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var networks: (wifiDev?.networks.values ?? []).slice().sort((a, b) => b.signalStrength - a.signalStrength)
    readonly property var connected: networks.find(n => n.connected) ?? null
    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var btDevices: (Bluetooth.devices.values ?? []).filter(d => d.paired || d.connected)
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var player: Mpris.players.values[0] ?? null

    onVisibleChanged: {
        if (visible) { brightProbe.running = true; if (wifiDev) wifiDev.scannerEnabled = true }
        else { detail = ""; askPsk = null; if (wifiDev) wifiDev.scannerEnabled = false }
    }

    PwObjectTracker { objects: [cc.sink] }

    Process {
        id: brightProbe
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split(",")
                cc.brightness = f.length >= 4 && f[1] === "backlight" ? parseInt(f[3]) / 100 : -1
            }
        }
    }

    ColumnLayout {
        width: parent.width
        spacing: 10

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            rowSpacing: 8
            columnSpacing: 8

            Tile {
                Layout.fillWidth: true
                visible: cc.wifiDev !== null
                icon: Quickshell.iconPath("network-wireless-symbolic", true)
                title: I18n.tr("Wi-Fi")
                subtitle: !Networking.wifiEnabled ? "Off" : (cc.connected?.name ?? "Not Connected")
                on: Networking.wifiEnabled
                onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
                onOpened: cc.detail = cc.detail === "wifi" ? "" : "wifi"
            }
            Tile {
                Layout.fillWidth: true
                visible: cc.bt !== null
                icon: Quickshell.iconPath("bluetooth-active-symbolic", true)
                title: I18n.tr("Bluetooth")
                subtitle: !cc.bt?.enabled ? "Off" : (cc.btDevices.find(d => d.connected)?.name ?? "On")
                on: cc.bt?.enabled ?? false
                onToggled: cc.bt.enabled = !cc.bt.enabled
                onOpened: cc.detail = cc.detail === "bt" ? "" : "bt"
            }
            Tile {
                Layout.fillWidth: true
                icon: Quickshell.iconPath("notifications-disabled-symbolic", true)
                title: I18n.tr("Do Not Disturb")
                subtitle: Notifs.dnd ? "On" : "Off"
                on: Notifs.dnd
                onToggled: Notifs.setDnd(!Notifs.dnd)
                onOpened: { cc.visible = false; Quickshell.execDetached(["osprey-settings", "focus"]) }
            }
            Tile {
                Layout.fillWidth: true
                icon: Quickshell.iconPath("night-light-symbolic", "weather-clear-night-symbolic")
                title: I18n.tr("Night Light")
                subtitle: NightShift.active ? "On" : Theme.nightShift.enabled ? "Scheduled" : "Off"
                on: Theme.nightShift.enabled === true
                onToggled: NightShift.toggle()
                onOpened: { cc.visible = false; Quickshell.execDetached(["osprey-settings", "displays"]) }
            }
            Tile {
                Layout.fillWidth: true
                icon: Quickshell.iconPath("view-grid-symbolic", true)
                title: I18n.tr("Tile Desktop")
                subtitle: Menus.tiled ? "Tiling" : "Floating"
                on: Menus.tiled
                onToggled: Hypr.lua("osprey.toggle_tiling()")
                onOpened: Hypr.lua("osprey.toggle_tiling()")
            }
            Tile {
                Layout.fillWidth: true
                icon: Quickshell.iconPath(Recorder.active ? "media-playback-stop-symbolic" : "media-record-symbolic", true)
                title: Recorder.active ? "Stop Recording" : "Screen Recording"
                subtitle: Recorder.active ? "Recording…" : "⇧⌘5"
                on: Recorder.active
                onToggled: { cc.visible = false; Recorder.active ? Recorder.stop() : Hypr.sh(Theme.ipc + "capture toggle") }
                onOpened: { cc.visible = false; Recorder.active ? Recorder.stop() : Hypr.sh(Theme.ipc + "capture toggle") }
            }
        }

        // Wi-Fi network list.
        Rectangle {
            Layout.fillWidth: true
            visible: cc.detail === "wifi"
            implicitHeight: wifiList.implicitHeight + 12
            radius: Theme.r(12)
            color: Theme.tile
            ColumnLayout {
                id: wifiList
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                spacing: 0
                Repeater {
                    model: cc.networks.slice(0, 8)
                    delegate: ColumnLayout {
                        id: netRow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 4
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 28
                            radius: Theme.r(6)
                            color: netMouse.containsMouse ? Theme.hover : "transparent"
                            RowLayout {
                                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                                Text {
                                    Layout.fillWidth: true
                                    text: netRow.modelData.name
                                    color: Theme.text
                                    elide: Text.ElideRight
                                    font { family: Theme.font; pixelSize: Theme.t(12); weight: netRow.modelData.connected ? Font.DemiBold : Font.Normal }
                                }
                                Text {
                                    visible: netRow.modelData.security !== WifiSecurityType.Open
                                    text: "🔒"
                                    font.pixelSize: Theme.t(10)
                                }
                                Text {
                                    text: netRow.modelData.connected ? "✓" : ""
                                    color: Theme.accent
                                    font.pixelSize: Theme.t(12)
                                }
                            }
                            MouseArea {
                                id: netMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: {
                                    const n = netRow.modelData
                                    if (n.connected) n.disconnect()
                                    else if (n.known || n.security === WifiSecurityType.Open) n.connect()
                                    else cc.askPsk = n
                                }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            visible: cc.askPsk === netRow.modelData
                            implicitHeight: 28
                            radius: Theme.r(6)
                            color: Qt.rgba(0, 0, 0, 0.25)
                            TextInput {
                                id: psk
                                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: TextInput.Password
                                color: Theme.text
                                font { family: Theme.font; pixelSize: Theme.t(12) }
                                focus: parent.visible
                                onAccepted: { netRow.modelData.connectWithPsk(text); text = ""; cc.askPsk = null }
                                Text {
                                    visible: !psk.text
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: I18n.tr("Password")
                                    color: Theme.textDim
                                    font: psk.font
                                }
                            }
                        }
                    }
                }
            }
        }

        // Bluetooth devices.
        Rectangle {
            Layout.fillWidth: true
            visible: cc.detail === "bt"
            implicitHeight: btList.implicitHeight + 12
            radius: Theme.r(12)
            color: Theme.tile
            ColumnLayout {
                id: btList
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                spacing: 0
                Text {
                    visible: cc.btDevices.length === 0
                    Layout.margins: 8
                    text: I18n.tr("No paired devices")
                    color: Theme.textDim
                    font { family: Theme.font; pixelSize: Theme.t(12) }
                }
                Repeater {
                    model: cc.btDevices
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 28
                        radius: Theme.r(6)
                        color: btMouse.containsMouse ? Theme.hover : "transparent"
                        RowLayout {
                            anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                            SymIcon { implicitSize: 14; source: Quickshell.iconPath(modelData.icon || "bluetooth-symbolic", true) }
                            Text {
                                Layout.fillWidth: true
                                text: modelData.name
                                color: Theme.text
                                elide: Text.ElideRight
                                font { family: Theme.font; pixelSize: Theme.t(12); weight: modelData.connected ? Font.DemiBold : Font.Normal }
                            }
                            Text {
                                visible: modelData.batteryAvailable
                                text: Math.round(modelData.battery * 100) + "%"
                                color: Theme.textDim
                                font { family: Theme.font; pixelSize: Theme.t(11) }
                            }
                        }
                        MouseArea {
                            id: btMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: modelData.connected ? modelData.disconnect() : modelData.connect()
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            PushButton { Layout.fillWidth: true; text: I18n.tr("System Settings…"); onClicked: { cc.visible = false; Quickshell.execDetached(["osprey-settings"]) } }
        }

        // Display brightness.
        ColumnLayout {
            Layout.fillWidth: true
            visible: cc.brightness >= 0
            spacing: 4
            Text { text: I18n.tr("Display"); color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(12); weight: Font.DemiBold } }
            Slider {
                Layout.fillWidth: true
                value: cc.brightness
                icon: Quickshell.iconPath("display-brightness-symbolic", true)
                onMoved: v => {
                    cc.brightness = v
                    Quickshell.execDetached(["brightnessctl", "-q", "set", Math.max(1, Math.round(v * 100)) + "%"])
                }
            }
        }

        // Sound.
        ColumnLayout {
            Layout.fillWidth: true
            visible: cc.sink !== null
            spacing: 4
            Text { text: I18n.tr("Sound"); color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(12); weight: Font.DemiBold } }
            Slider {
                Layout.fillWidth: true
                value: cc.sink?.audio?.muted ? 0 : (cc.sink?.audio?.volume ?? 0)
                icon: Quickshell.iconPath("audio-volume-high-symbolic", true)
                onMoved: v => { if (cc.sink?.audio) { cc.sink.audio.muted = false; cc.sink.audio.volume = v } }
            }
        }

        // Energy mode (power-profiles-daemon).
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                model: [["Low Power", PowerProfile.PowerSaver], ["Balanced", PowerProfile.Balanced], ["Performance", PowerProfile.Performance]]
                delegate: Rectangle {
                    required property var modelData
                    visible: modelData[1] !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile
                    Layout.fillWidth: true
                    implicitHeight: 26
                    readonly property bool chosen: PowerProfiles.profile === modelData[1]
                    radius: Theme.r(8)
                    color: chosen ? Theme.selected : Theme.tile
                    border.color: chosen ? Theme.selectedEdge : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: modelData[0]
                        color: parent.chosen && Theme.hud ? Theme.selectedText : Theme.text
                        font { family: Theme.font; pixelSize: Theme.t(11); capitalization: Theme.hud ? Font.AllUppercase : Font.MixedCase; letterSpacing: Theme.spread }
                    }
                    MouseArea { anchors.fill: parent; onClicked: PowerProfiles.profile = modelData[1] }
                }
            }
        }

        // Now playing.
        Rectangle {
            Layout.fillWidth: true
            visible: cc.player !== null
            implicitHeight: 60
            radius: Theme.r(12)
            color: Theme.tile
            RowLayout {
                anchors { fill: parent; margins: 8 }
                spacing: 10
                ClippingRectangle {
                    implicitWidth: 44; implicitHeight: 44; radius: Theme.r(8)
                    color: Theme.hover
                    Image { anchors.fill: parent; source: cc.player?.trackArtUrl ?? ""; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(88, 88) }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text { Layout.fillWidth: true; text: cc.player?.trackTitle || cc.player?.identity || ""; color: Theme.text; elide: Text.ElideRight; font { family: Theme.font; pixelSize: Theme.t(12); weight: Font.DemiBold } }
                    Text { Layout.fillWidth: true; text: cc.player?.trackArtist ?? ""; color: Theme.textDim; elide: Text.ElideRight; font { family: Theme.font; pixelSize: Theme.t(11) } }
                }
                Repeater {
                    model: [["⏮", () => cc.player.previous()], [cc.player?.isPlaying ? "⏸" : "▶", () => cc.player.togglePlaying()], ["⏭", () => cc.player.next()]]
                    delegate: Text {
                        required property var modelData
                        text: modelData[0]
                        color: Theme.text
                        font.pixelSize: Theme.t(16)
                        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: modelData[1]() }
                    }
                }
            }
        }
    }
}
