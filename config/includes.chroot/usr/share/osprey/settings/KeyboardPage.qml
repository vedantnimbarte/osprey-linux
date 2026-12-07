import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"
import "shortcuts.js" as K

Page {
    id: page
    title: I18n.tr("Keyboard")

    property string layout: ""
    property string variant: ""
    FileView {
        path: "/etc/default/keyboard"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            page.layout = (/XKBLAYOUT="([^"]*)"/.exec(text()) ?? [, "us"])[1]
            page.variant = (/XKBVARIANT="([^"]*)"/.exec(text()) ?? [, ""])[1]
        }
    }

    Group {
        SRow {
            label: I18n.tr("Key repeat rate")
            Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Slow"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
            SliderControl { from: 10; to: 80; stepSize: 5; value: Theme.prefs.repeatRate; onReleased: v => Theme.set("repeatRate", Math.round(v)) }
            Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Fast"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
        }
        SRow {
            label: I18n.tr("Delay until repeat")
            Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Long"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
            SliderControl { from: -800; to: -150; stepSize: 50; value: -Theme.prefs.repeatDelay; onReleased: v => Theme.set("repeatDelay", -Math.round(v)) }
            Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Short"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
        }
        SRow {
            label: I18n.tr("⌘ Command key")
            detail: I18n.tr("Alt sits right next to the space bar, so ⌘ shortcuts are under your thumb.")
            Segmented {
                options: [["super", "Windows key"], ["alt", "Alt key"]]
                value: Theme.prefs.cmdKey
                onPicked: v => Theme.set("cmdKey", v)
            }
        }
    }

    Header { text: I18n.tr("Input Source") }
    Group {
        SRow {
            label: I18n.tr("Layout")
            detail: I18n.tr("XKB layout and variant, e.g. us, gb, de, fr · dvorak, colemak. Applies to the login screen too.")
            Field { id: lay; implicitWidth: 70; text: page.layout }
            Field { id: vari; implicitWidth: 100; text: page.variant; placeholder: "variant" }
            Button {
                text: I18n.tr("Apply")
                enabled: lay.text.trim() !== page.layout || vari.text.trim() !== page.variant
                onClicked: Quickshell.execDetached(["osprey-settings", "keyboard", lay.text.trim(), vari.text.trim()])
            }
        }
    }

    // ------------------------------------------------------------------ input methods (osprey-input, fcitx5)
    property var engines: []         // [{id, name, on, installed}]
    property var turning: ({})       // id -> true while it installs
    readonly property var engineNames: ({ "im-chinese": I18n.tr("Chinese (Pinyin)"), "im-japanese": I18n.tr("Japanese"),
        "im-korean": I18n.tr("Korean"), "im-vietnamese": I18n.tr("Vietnamese"), "im-indic": I18n.tr("Hindi (phonetic)") })
    Process {
        id: engineProbe
        running: true
        command: ["osprey-input", "list"]
        stdout: StdioCollector { onStreamFinished: { try { page.engines = JSON.parse(text) } catch (e) {} } }
    }
    Connections { target: Theme.prefs; function onInputMethodsChanged() { page.turning = ({}); engineProbe.running = true } }

    Header { text: I18n.tr("Other Languages") }
    Group {
        Repeater {
            model: page.engines
            delegate: SRow {
                required property var modelData
                label: page.engineNames[modelData.id] ?? modelData.name
                detail: page.turning[modelData.id] ? I18n.tr("Installing…")
                      : modelData.installed ? "" : I18n.tr("Installs when you turn it on.")
                Toggle {
                    checked: modelData.on
                    enabled: !page.turning[modelData.id]
                    onToggled: on => {
                        if (on && !modelData.installed) page.turning = Object.assign({}, page.turning, { [modelData.id]: true })
                        Quickshell.execDetached(["osprey-input", on ? "on" : "off", modelData.id])
                    }
                }
            }
        }
    }
    Caption { text: I18n.tr("Press ⌃Space to switch between your keyboard layout and the languages turned on here. Apps opened before turning one on need to be reopened.") }

    // ------------------------------------------------------------------ keyboard shortcuts
    // Defaults come from shortcuts.txt, changes go to settings.json "shortcuts" (see shortcuts.js);
    // osprey.lua rebinds them when Hyprland reloads.
    FileView { id: catalog; path: Theme.share + "/shortcuts.txt"; blockLoading: true }
    readonly property var list: K.parse(catalog.text())
    readonly property var mine: Theme.prefs.shortcuts || ({})
    property string query: ""
    property var expanded: ({})          // category -> open
    readonly property var shown: {
        const q = query.trim().toLowerCase()
        const m = mine
        return list.filter(e => !q || (e.name + " " + e.note + " " + e.cat).toLowerCase().includes(q) || K.searchText(e, m).includes(q))
    }
    readonly property var cats: [...new Set(shown.map(e => e.cat))]

    // Recording: click a shortcut, press keys. Keys Hyprland grabs come back from osprey.lua over IPC
    // (it reports instead of acting while osprey.recording is set); the rest arrive in `recorder`.
    property string recording: ""        // id
    property string held: ""             // modifiers held right now, "⌥⌘"
    property string hint: ""
    property var pending: null           // {id, combo, other: {entry, combo}} waiting for Replace / Cancel

    function startRecording(id) {
        pending = null
        held = ""
        hint = ""
        recording = id
        Quickshell.execDetached(["hyprctl", "eval", "osprey.recording = os.time() + 30"])
        recTimer.restart()
        recorder.forceActiveFocus()
    }
    function stopRecording() {
        if (!recording) return
        recording = ""
        recTimer.stop()
        Quickshell.execDetached(["hyprctl", "eval", "osprey.recording = nil"])
    }
    function commit(combo) {
        const e = list.find(x => x.id === recording)
        if (!e) return stopRecording()
        if (e.keys.includes("#")) {                                  // a row for 1…9: any digit stands for all
            if (!/(^|\+ )[0-9]$/.test(combo)) { hint = "Press keys that end with a number"; return }
            combo = combo.replace(/[0-9]$/, "#")
        }
        if (e.id.startsWith("switcher") && !/^(SUPER|CTRL|ALT) \+/.test(combo)) {
            hint = "Start with ⌘, ⌥ or ⌃: it's held down while the switcher is open"
            return
        }
        stopRecording()
        propose(e.id, combo)
    }
    function propose(id, combo) {
        const other = K.conflict(list, mine, id, combo)
        pending = other ? { id: id, combo: combo, other: other } : null
        if (!other) Theme.set("shortcuts", K.withKeys(list, mine, id, combo))
    }
    function replace() {
        const p = pending
        pending = null
        const rest = K.split(K.keysOf(p.other.entry, mine)).filter(c => c !== p.other.combo).join(", ")
        Theme.set("shortcuts", K.withKeys(list, K.withKeys(list, mine, p.other.entry.id, rest), p.id, p.combo))
    }
    function toggleMouseMod(e, mod) {
        const p = K.parts(K.split(K.keysOf(e, mine))[0] || e.keys)
        const mods = p.mods.includes(mod) ? p.mods.filter(m => m !== mod) : p.mods.concat([mod])
        if (mods.length) propose(e.id, K.make(mods, p.key))           // a plain drag would take every click
    }

    Timer { id: recTimer; interval: 30000; onTriggered: page.stopRecording() }   // osprey.lua gives up then too
    Component.onDestruction: stopRecording()

    IpcHandler {
        target: "keys"
        function pressed(combo: string): void { if (page.recording) page.commit(combo) }
    }

    Item {
        id: recorder
        Layout.preferredHeight: 0
        Keys.onPressed: event => {
            event.accepted = true
            const combo = K.fromQt(event.key, event.modifiers)
            if (!combo) { page.held = K.heldCaps(event.modifiers); return }
            if (combo === "Escape") return page.stopRecording()
            if (combo === "BackSpace" || combo === "Delete") {               // remove the shortcut
                const id = page.recording
                page.stopRecording()
                Theme.set("shortcuts", K.withKeys(page.list, page.mine, id, ""))
                return
            }
            page.commit(combo)
        }
        Keys.onReleased: event => { event.accepted = true; page.held = K.heldCaps(event.modifiers) }
        onActiveFocusChanged: if (!activeFocus) page.stopRecording()
    }

    component Cap: Rectangle {
        property alias text: capText.text
        implicitWidth: Math.max(22, capText.implicitWidth + 12)
        implicitHeight: 22
        radius: Theme.r(5)
        color: Theme.field
        border.color: Theme.stroke
        Rectangle {        // key edge
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 2; rightMargin: 2 }
            height: 1
            color: Theme.track
        }
        Text {
            id: capText
            anchors.centerIn: parent
            color: Theme.text
            font { family: Theme.font; pixelSize: Theme.t(12) }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 10
        spacing: 8
        Text {
            Layout.fillWidth: true
            leftPadding: 4
            text: I18n.tr("Keyboard Shortcuts")
            color: Theme.text
            font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
        }
        Field {
            implicitWidth: 200
            placeholder: I18n.tr("Search shortcuts")
            onTextChanged: page.query = text
        }
        Button {
            text: I18n.tr("Restore Defaults")
            enabled: Object.keys(page.mine).length > 0
            onClicked: { page.pending = null; Theme.set("shortcuts", {}) }
        }
    }

    Caption {
        visible: page.cats.length === 0
        text: I18n.tr("No shortcuts match “%1”.", page.query.trim())
    }

    Repeater {
        model: page.cats
        delegate: Group {
            id: group
            required property string modelData
            readonly property var items: page.shown.filter(e => e.cat === modelData)
            readonly property bool open: page.query.trim() !== "" || page.expanded[modelData] === true
            readonly property int changes: items.filter(e => page.mine[e.id]).length

            Item {         // category header: click to fold
                Layout.fillWidth: true
                implicitHeight: 40
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const o = Object.assign({}, page.expanded)
                        o[group.modelData] = !group.open
                        page.expanded = o
                    }
                }
                Text {
                    id: chevron
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "›"
                    rotation: group.open ? 90 : 0
                    color: Theme.textDim
                    font { family: Theme.font; pixelSize: Theme.t(16) }
                    Behavior on rotation { NumberAnimation { duration: 120 } }
                }
                Text {
                    anchors { left: chevron.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    text: group.modelData
                    color: Theme.text
                    font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold }
                }
                Text {
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    text: (group.changes ? group.changes + " changed · " : "") + group.items.length
                    color: group.changes ? Theme.accent : Theme.textDim
                    font { family: Theme.font; pixelSize: Theme.t(11) }
                }
            }

            Repeater {
                model: group.open ? group.items : []
                delegate: Item {
                    id: row
                    required property var modelData
                    readonly property var e: modelData
                    readonly property string keys: K.keysOf(e, page.mine)
                    readonly property bool off: K.isOff(e, page.mine)
                    readonly property bool rec: page.recording === e.id
                    readonly property bool asking: page.pending !== null && page.pending.id === e.id
                    readonly property bool mouseRow: K.isMouse(e)
                    readonly property string detail: asking ? K.caps(page.pending.combo).join("") + " is used by “" + page.pending.other.entry.name + "”. Replace it?"
                                                     : rec ? (page.hint || "Press the new keys · Esc cancels · ⌫ removes the shortcut")
                                                     : e.id.startsWith("a11y-") && !Theme.prefs.zoomKeys ? "Off: " + e.note
                                                     : e.note
                    Layout.fillWidth: true
                    implicitHeight: Math.max(40, info.implicitHeight + 16, slot.implicitHeight + 12)

                    Rectangle {
                        anchors { top: parent.top; left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14 }
                        height: 1
                        color: Theme.stroke
                    }

                    Rectangle {        // on/off checkbox
                        id: box
                        x: 14
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16; height: 16
                        radius: Theme.r(4)
                        color: row.off ? "transparent" : Theme.selected
                        border.color: row.off ? Theme.textDim : Theme.accent
                        Text {
                            anchors.centerIn: parent
                            visible: !row.off
                            text: "✓"
                            color: Theme.selectedText
                            font { family: Theme.font; pixelSize: Theme.t(11); weight: Font.Bold }
                        }
                        MouseArea {
                            anchors { fill: parent; margins: -6 }
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Theme.set("shortcuts", K.withOff(page.mine, row.e.id, !row.off))
                        }
                    }

                    ColumnLayout {
                        id: info
                        anchors { left: box.right; leftMargin: 10; right: slot.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        spacing: 1
                        opacity: row.off ? 0.5 : 1
                        Text {
                            Layout.fillWidth: true
                            text: row.e.name
                            color: Theme.text
                            elide: Text.ElideRight
                            font { family: Theme.font; pixelSize: Theme.t(13) }
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: row.detail
                            color: row.asking ? Theme.red : row.rec ? Theme.accent : Theme.textDim
                            wrapMode: Text.Wrap
                            font { family: Theme.font; pixelSize: Theme.t(11) }
                        }
                    }

                    Row {
                        id: slot
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        spacing: 6

                        // conflict: Replace / Cancel
                        Button { visible: row.asking; text: I18n.tr("Cancel"); onClicked: page.pending = null }
                        Button { visible: row.asking; text: I18n.tr("Replace"); primary: true; onClicked: page.replace() }

                        // keys: click to record
                        Rectangle {
                            visible: !row.asking && !row.mouseRow
                            implicitWidth: capsRow.implicitWidth + 12
                            implicitHeight: 28
                            radius: Theme.r(6)
                            color: row.rec ? Theme.a(Theme.accent, 0.15) : capMouse.containsMouse ? Theme.hover : "transparent"
                            border.color: row.rec ? Theme.accent : capMouse.containsMouse ? Theme.stroke : "transparent"
                            opacity: row.off ? 0.45 : 1
                            Row {
                                id: capsRow
                                anchors.centerIn: parent
                                spacing: 3
                                Text {
                                    visible: row.rec
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: page.held || "Type shortcut…"
                                    color: Theme.accent
                                    font { family: Theme.font; pixelSize: Theme.t(12) }
                                }
                                Text {
                                    visible: !row.rec && row.keys.trim() === ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: I18n.tr("None")
                                    color: Theme.textDim
                                    font { family: Theme.font; pixelSize: Theme.t(12) }
                                }
                                Repeater {
                                    model: row.rec ? [] : K.split(row.keys)
                                    delegate: Row {
                                        id: combo
                                        required property string modelData
                                        required property int index
                                        spacing: 3
                                        Text {
                                            visible: combo.index > 0
                                            anchors.verticalCenter: parent.verticalCenter
                                            rightPadding: 2
                                            text: "or"
                                            color: Theme.textDim
                                            font { family: Theme.font; pixelSize: Theme.t(11) }
                                        }
                                        Repeater {
                                            model: K.caps(combo.modelData)
                                            delegate: Cap { required property string modelData; text: modelData }
                                        }
                                    }
                                }
                            }
                            MouseArea {
                                id: capMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: row.rec ? page.stopRecording() : page.startRecording(row.e.id)
                            }
                        }

                        // mouse: pick the modifier keys held while dragging
                        Repeater {
                            model: row.mouseRow && !row.asking ? ["CTRL", "ALT", "SHIFT", "SUPER"] : []
                            delegate: Rectangle {
                                id: chip
                                required property string modelData
                                readonly property var p: K.parts(K.split(row.keys)[0] || row.e.keys)
                                readonly property bool on: p.mods.includes(modelData)
                                anchors.verticalCenter: parent.verticalCenter
                                width: 26; height: 22
                                radius: Theme.r(5)
                                opacity: row.off ? 0.45 : 1
                                color: on ? Theme.selected : Theme.field
                                border.color: on ? Theme.accent : Theme.stroke
                                Text {
                                    anchors.centerIn: parent
                                    text: ({ CTRL: "⌃", ALT: "⌥", SHIFT: "⇧", SUPER: "⌘" })[chip.modelData]
                                    color: chip.on ? Theme.selectedText : Theme.text
                                    font { family: Theme.font; pixelSize: Theme.t(12) }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    enabled: !(chip.on && chip.p.mods.length === 1)
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.toggleMouseMod(row.e, chip.modelData)
                                }
                            }
                        }
                        Cap {
                            visible: row.mouseRow && !row.asking
                            anchors.verticalCenter: parent.verticalCenter
                            opacity: row.off ? 0.45 : 1
                            text: K.caps(K.split(row.keys)[0] || row.e.keys).slice(-1)[0]
                        }

                        Text {         // reset this one; keeps its space so the keys don't jump when it appears
                            readonly property bool shown: page.mine[row.e.id] !== undefined
                            visible: !row.asking
                            opacity: shown ? 1 : 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: "↺"
                            color: resetMouse.containsMouse ? Theme.accent : Theme.textDim
                            font { family: Theme.font; pixelSize: Theme.t(15) }
                            MouseArea {
                                id: resetMouse
                                anchors { fill: parent; margins: -4 }
                                enabled: parent.shown
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Theme.set("shortcuts", K.withReset(page.mine, row.e.id))
                            }
                        }
                    }
                }
            }
        }
    }

    Caption {
        text: I18n.tr("Click a shortcut and press the new keys. ⌘ is the Windows key (or Alt, above). Apps receive ⌘ shortcuts as Ctrl ")
              + "(Ctrl+Shift in terminals), and every other ⌘ letter is passed on to them too."
    }
    Caption {
        text: "In a terminal: a (default agent), c (Claude Code), cx (Codex), gem (Gemini), oc (OpenCode), ask \"question\", "
              + "osprey-agent undo (revert the last agent session), osprey-doctor. Your own Hyprland settings: ~/.config/hypr/hyprland.lua."
    }
    Item { implicitHeight: 14 }
}
