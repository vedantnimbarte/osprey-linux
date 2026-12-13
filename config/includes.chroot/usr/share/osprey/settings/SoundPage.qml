import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import "ui"

Page {
    id: page
    title: I18n.tr("Sound")

    readonly property var devices: Pipewire.nodes.values.filter(n => n.audio && !n.isStream)
    readonly property var outputs: devices.filter(n => n.isSink)
    readonly property var inputs: devices.filter(n => !n.isSink)
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    // Apps playing sound. Quickshell counts a playback stream (Stream/Output/Audio) as a sink, since it takes in
    // the app's audio; recording streams aren't.
    readonly property var apps: Pipewire.nodes.values.filter(n => n.audio && n.isStream && n.isSink)

    PwObjectTracker { objects: page.devices }
    PwObjectTracker { objects: page.apps }      // binds them: properties and volume need it

    function label(n) { return n.description || n.nickname || n.name }
    function appName(n) { return (n.properties || {})["application.name"] || n.description || n.name }

    Header { text: I18n.tr("Output") }
    Group {
        SRow {
            visible: page.sink !== null
            label: I18n.tr("Output volume")
            Icon { anchors.verticalCenter: parent.verticalCenter; name: "audio-volume-low-symbolic" }
            SliderControl {
                value: page.sink?.audio?.volume ?? 0
                onMoved: v => { if (page.sink?.audio) { page.sink.audio.muted = false; page.sink.audio.volume = v } }
            }
            Icon { anchors.verticalCenter: parent.verticalCenter; name: "audio-volume-high-symbolic" }
            Toggle {
                checked: !(page.sink?.audio?.muted ?? false)
                onToggled: on => { if (page.sink?.audio) page.sink.audio.muted = !on }
            }
        }
        Repeater {
            model: page.outputs
            delegate: SRow {
                required property var modelData
                label: page.label(modelData)
                icon: "audio-speakers-symbolic"
                onClicked: Pipewire.preferredDefaultAudioSink = modelData
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData === page.sink ? "✓" : ""
                    color: Theme.accent
                    font { pixelSize: Theme.t(14); weight: Font.Bold }
                }
            }
        }
        SRow { visible: page.outputs.length === 0; label: I18n.tr("No output devices found") }
    }

    Header { text: I18n.tr("Input") }
    Group {
        SRow {
            visible: page.source !== null
            label: I18n.tr("Input volume")
            Icon { anchors.verticalCenter: parent.verticalCenter; name: "microphone-sensitivity-low-symbolic" }
            SliderControl {
                value: page.source?.audio?.volume ?? 0
                onMoved: v => { if (page.source?.audio) { page.source.audio.muted = false; page.source.audio.volume = v } }
            }
            Icon { anchors.verticalCenter: parent.verticalCenter; name: "microphone-sensitivity-high-symbolic" }
            Toggle {
                checked: !(page.source?.audio?.muted ?? false)
                onToggled: on => { if (page.source?.audio) page.source.audio.muted = !on }
            }
        }
        Repeater {
            model: page.inputs
            delegate: SRow {
                required property var modelData
                label: page.label(modelData)
                icon: "audio-input-microphone-symbolic"
                onClicked: Pipewire.preferredDefaultAudioSource = modelData
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData === page.source ? "✓" : ""
                    color: Theme.accent
                    font { pixelSize: Theme.t(14); weight: Font.Bold }
                }
            }
        }
        SRow { visible: page.inputs.length === 0; label: I18n.tr("No input devices found") }
    }
    Caption { text: I18n.tr("Click a device to use it. Bluetooth headphones appear here once connected.") }

    Header { text: I18n.tr("Apps") }
    Group {
        Repeater {
            model: page.apps
            delegate: SRow {
                id: app
                required property var modelData
                label: page.appName(modelData)
                icon: (modelData.properties || {})["application.icon-name"] || "audio-x-generic-symbolic"
                SliderControl {
                    value: app.modelData.audio?.volume ?? 0
                    onMoved: v => { if (app.modelData.audio) { app.modelData.audio.muted = false; app.modelData.audio.volume = v } }
                }
                Toggle {
                    checked: !(app.modelData.audio?.muted ?? false)
                    onToggled: on => { if (app.modelData.audio) app.modelData.audio.muted = !on }
                }
            }
        }
        SRow { visible: page.apps.length === 0; label: I18n.tr("No apps are playing sound") }
    }

    Header { text: I18n.tr("Interface") }
    Group {
        SRow {
            label: I18n.tr("Interface sounds")
            detail: I18n.tr("Short sounds when menus open, notifications arrive and the screen locks. They come with HUD themes such as Arc HUD.")
            Toggle { checked: Theme.prefs.uiSounds; onToggled: on => Theme.set("uiSounds", on) }
        }
    }
}
