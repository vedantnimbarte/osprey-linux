//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark
// Osprey desktop shell (Quickshell). Started by osprey.lua: qs -p /usr/share/osprey/shell
//
// Everything is created at startup on purpose: hidden panels have no surface or textures, and
// lazy-loading them measured no RAM saving (2026-11-26) while delaying the first Spotlight open.
import QtQuick
import Quickshell

ShellRoot {
    // Singletons load on first use; touch the ones that must run from login.
    readonly property var services: [Notifs, Session, Wallpaper, NightShift, Recorder, Updates]

    Variants {
        model: Quickshell.screens
        Scope {
            id: perScreen
            required property ShellScreen modelData
            TopBar { screen: perScreen.modelData }
            Dock { screen: perScreen.modelData }
            HotCorners { screen: perScreen.modelData }
            Widgets { screen: perScreen.modelData }
            Intro { screen: perScreen.modelData }
        }
    }

    Spotlight { onMission: mission.toggle() }
    MissionControl { id: mission }
    Launchpad {}
    Switcher {}
    Capture {}
    Osd {}
    PolkitDialog {}
}
