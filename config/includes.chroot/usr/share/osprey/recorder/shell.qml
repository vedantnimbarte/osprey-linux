//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark
//@ pragma AppId osprey-recorder
// Sound Recorder: records the microphone to ~/Recordings as Opus (osprey-recorder record), with a live level meter;
// plays, shows and deletes recordings. One window; quits when it closes (a recording in progress is saved).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"

ShellRoot {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/Recordings"
    property var recordings: []         // [{file, mtime, seconds}], newest first
    property bool recording: rec.running
    property real started: 0
    property real now: Date.now()
    property var levels: []             // the last 80 levels, 0…1
    property string playing: ""

    function clock(s) {
        s = Math.max(0, Math.floor(s))
        return Math.floor(s / 60) + ":" + (s % 60 < 10 ? "0" : "") + s % 60
    }
    function name(file) { return file.replace(/\.(opus|ogg|oga)$/, "") }
    function toggle() {
        if (recording) { rec.signal(2); return }       // SIGINT: osprey-recorder finishes the file
        const file = dir + "/" + I18n.tr("Recording") + " " + Qt.formatDateTime(new Date(), "yyyy-MM-dd hh.mm.ss") + ".opus"
        rec.command = ["osprey-recorder", "record", file]
        levels = []
        started = Date.now()
        rec.running = true
    }
    function play(file) {
        player.running = false
        if (playing === file) { playing = ""; return }
        playing = file
        player.command = ["mpv", "--no-video", "--really-quiet", dir + "/" + file]
        player.running = true
    }

    property bool quitting: false        // the window closed while recording: quit once the file is finished
    // osprey-recorder record FILE: pw-record into opusenc; prints the loudness (0…1) 20 times a second
    Process {
        id: rec
        stdout: SplitParser {
            onRead: line => root.levels = root.levels.concat([parseFloat(line) || 0]).slice(-80)
        }
        onExited: { lister.running = true; if (root.quitting) Qt.quit() }
    }
    Process {
        id: player
        onExited: root.playing = ""
    }
    Process {
        id: lister
        running: true
        // name, time and length of every recording (the length from the last Ogg page's sample position)
        command: ["python3", "-c", "import json,os,struct,sys\nd=sys.argv[1]\nout=[]\n"
            + "for f in os.listdir(d) if os.path.isdir(d) else []:\n p=os.path.join(d,f)\n if not f.endswith(('.opus','.ogg','.oga')): continue\n"
            + " with open(p,'rb') as h:\n  h.seek(max(0,os.path.getsize(p)-65536)); t=h.read()\n i=t.rfind(b'OggS')\n"
            + " s=struct.unpack('<q',t[i+6:i+14])[0]/48000 if i>=0 and len(t)>=i+14 else 0\n"
            + " out.append({'file':f,'mtime':os.path.getmtime(p),'seconds':max(0,s)})\n"
            + "print(json.dumps(sorted(out,key=lambda r:-r['mtime'])))", root.dir]
        stdout: StdioCollector { onStreamFinished: root.recordings = JSON.parse(text || "[]") }
    }
    Timer { interval: 200; running: root.recording; repeat: true; onTriggered: root.now = Date.now() }

    IpcHandler {
        target: "recorder"
        function open(): void {}
        function toggle(): void { root.toggle() }
    }

    FloatingWindow {
        id: win
        visible: true
        title: I18n.tr("Sound Recorder")
        implicitWidth: 460
        implicitHeight: 560
        minimumSize: Qt.size(380, 420)
        color: Theme.window
        onVisibleChanged: {
            if (visible) return
            if (!root.recording) return Qt.quit()
            root.quitting = true
            root.toggle()
        }

        Shortcut { sequence: "Space"; onActivated: root.toggle() }

        TitleDrag {}
        WindowDots { window: win; x: 16; y: 18 }

        ColumnLayout {
            anchors { fill: parent; topMargin: 48; margins: 16 }
            spacing: 10

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: root.recordings
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property bool on: root.playing === modelData.file
                    width: ListView.view.width
                    height: 54
                    radius: Theme.r(10)
                    color: hover.hovered || on ? Theme.hover : "transparent"
                    HoverHandler { id: hover }
                    RowLayout {
                        anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                        spacing: 8
                        Rectangle {        // play / stop
                            implicitWidth: 30; implicitHeight: 30; radius: 15
                            color: row.on ? Theme.selected : Theme.track
                            Icon { anchors.centerIn: parent; name: row.on ? "media-playback-stop-symbolic" : "media-playback-start-symbolic"; implicitSize: 14; color: row.on ? Theme.selectedText : Theme.text }
                            MouseArea { anchors.fill: parent; onClicked: root.play(row.modelData.file) }
                        }
                        Column {
                            Layout.fillWidth: true
                            Text { width: parent.width; elide: Text.ElideRight; text: root.name(row.modelData.file); color: Theme.text; font { family: Theme.font; pixelSize: Theme.t(13); weight: Font.DemiBold } }
                            Text { text: Qt.formatDateTime(new Date(row.modelData.mtime * 1000), "d MMM, hh:mm"); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(11) } }
                        }
                        Text { text: root.clock(row.modelData.seconds); color: Theme.textDim; font { family: Theme.font; pixelSize: Theme.t(12); features: { "tnum": 1 } } }
                        Rectangle {        // show in Files
                            visible: hover.hovered
                            implicitWidth: 26; implicitHeight: 26; radius: Theme.r(6)
                            color: showArea.containsMouse ? Theme.track : "transparent"
                            Icon { anchors.centerIn: parent; name: "folder-open-symbolic"; implicitSize: 14; color: Theme.text }
                            MouseArea {
                                id: showArea; anchors.fill: parent; hoverEnabled: true
                                onClicked: Quickshell.execDetached(["gdbus", "call", "--session", "--dest", "org.freedesktop.FileManager1",
                                    "--object-path", "/org/freedesktop/FileManager1", "--method", "org.freedesktop.FileManager1.ShowItems",
                                    "['file://" + root.dir + "/" + row.modelData.file + "']", ""])
                            }
                        }
                        Rectangle {        // move to the Trash
                            visible: hover.hovered
                            implicitWidth: 26; implicitHeight: 26; radius: Theme.r(6)
                            color: trashArea.containsMouse ? Theme.track : "transparent"
                            Icon { anchors.centerIn: parent; name: "user-trash-symbolic"; implicitSize: 14; color: Theme.text }
                            MouseArea {
                                id: trashArea; anchors.fill: parent; hoverEnabled: true
                                onClicked: {
                                    if (row.on) root.play(row.modelData.file)
                                    Quickshell.execDetached(["gio", "trash", root.dir + "/" + row.modelData.file])
                                    root.recordings = root.recordings.filter(r => r.file !== row.modelData.file)
                                }
                            }
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    visible: !root.recordings.length && !root.recording
                    horizontalAlignment: Text.AlignHCenter
                    text: I18n.tr("No recordings yet.") + "\n" + I18n.tr("Press the red button or Space to start.")
                    color: Theme.textDim
                    font { family: Theme.font; pixelSize: Theme.t(13) }
                }
            }

            // the level meter: one bar per 50 ms, newest on the right
            Row {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredHeight: 48
                spacing: 2
                opacity: root.recording ? 1 : 0.3
                Repeater {
                    model: 80
                    delegate: Rectangle {
                        required property int index
                        readonly property real level: root.levels[root.levels.length - 80 + index] ?? 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: Math.max(3, level * 48)
                        radius: 1.5
                        color: root.recording ? Theme.red : Theme.track
                    }
                }
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.clock(root.recording ? (root.now - root.started) / 1000 : 0)
                color: root.recording ? Theme.text : Theme.textDim
                font { family: Theme.font; pixelSize: Theme.t(28); weight: Font.Light; features: { "tnum": 1 } }
            }
            // record / stop
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 64; implicitHeight: 64; radius: 32
                color: "transparent"
                border { width: 3; color: Theme.a(Theme.text, 0.5) }
                Rectangle {
                    anchors.centerIn: parent
                    width: root.recording ? 24 : 50
                    height: width
                    radius: root.recording ? 5 : 25
                    color: recArea.pressed ? Qt.darker(Theme.red, 1.2) : Theme.red
                    Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    Behavior on radius { NumberAnimation { duration: 160 } }
                }
                MouseArea { id: recArea; anchors.fill: parent; onClicked: root.toggle() }
            }
        }
    }
}
