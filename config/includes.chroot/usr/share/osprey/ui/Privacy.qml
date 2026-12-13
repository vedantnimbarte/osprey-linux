pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// What is using the microphone, the camera and the screen right now: the menu bar's dots and Privacy settings.
// Each list holds { name, binary }, one per app.
//   Microphone: PipeWire capture streams (Stream/Input/Audio), minus level meters and recordings of a speaker.
//   Screen: apps linked to xdg-desktop-portal-hyprland's screencast node (a Video/Source named "xdph-streaming-…").
//   Camera: other video capture streams linked to a source, plus apps that open /dev/video* themselves (V4L2:
//   browsers, Zoom, OBS), which PipeWire doesn't see.
// Not covered: apps that capture the screen through wlr-screencopy instead of the portal (grim, wf-recorder).
// (The shell gets this file as a link, like I18n.qml.)
Singleton {
    id: root

    // application.name and media.class are only there once a node is bound, and a video capture stream has no
    // PwNodeType of its own: bind every node that isn't a sink (a handful; playback streams count as sinks).
    readonly property var nodes: Pipewire.nodes.values.filter(n => !n.isSink)
    PwObjectTracker { objects: root.nodes }

    function app(n) {
        const p = n?.properties ?? {}
        return { name: p["application.name"] || p["application.process.binary"] || n?.description || n?.name || "?",
                 binary: p["application.process.binary"] ?? "" }
    }
    function unique(list) { return list.filter((a, i) => list.findIndex(b => b.name === a.name) === i) }
    function fromScreen(g) { return (g.source?.name ?? "").startsWith("xdph-streaming") }

    readonly property var mic: unique(nodes.filter(n => n.isStream && n.audio
        && n.properties["stream.monitor"] !== "true" && n.properties["stream.capture.sink"] !== "true").map(app))
    readonly property var screen: unique(Pipewire.linkGroups.values.filter(g => fromScreen(g)).map(g => app(g.target)))
    readonly property var camera: unique(Pipewire.linkGroups.values
        .filter(g => !fromScreen(g) && g.target?.properties["media.class"] === "Stream/Input/Video")
        .map(g => app(g.target)).concat(v4l2))

    // V4L2: processes holding a /dev/video* open. /proc/PID/fd is only readable for your own processes, which
    // are the ones to show. One find every 3 s (a few thousand readlinks), and nothing while there's no camera.
    // PipeWire itself holds the device for its own camera streams, which are counted above.
    property var v4l2: []
    Process {
        id: scan
        command: ["sh", "-c", 'set -- /dev/video*; [ -e "$1" ] || exit 0; '
            + 'for f in $(find /proc/[0-9]*/fd -lname "/dev/video*" 2>/dev/null); do p=${f#/proc/}; cat "/proc/${p%%/*}/comm"; done 2>/dev/null | sort -u']
        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.split("\n").filter(c => c && c !== "pipewire" && c !== "wireplumber").map(c => ({ name: c, binary: c }))
                if (JSON.stringify(found) !== JSON.stringify(root.v4l2)) root.v4l2 = found
            }
        }
    }
    Timer { interval: 3000; running: true; repeat: true; triggeredOnStart: true; onTriggered: scan.running = true }
}
