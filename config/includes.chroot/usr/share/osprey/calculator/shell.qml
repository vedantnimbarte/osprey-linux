//@ pragma UseQApplication
//@ pragma IconTheme Papirus-Dark
//@ pragma AppId osprey-calculator
// Calculator: basic and scientific keypads, typed input, live result. The maths is the shell's (logic.js
// evaluate, tested by tests/logic.test.js). One window; quits when it closes.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "ui"
import "logic.js" as Logic   // the shell's, linked in by package.sh

ShellRoot {
    id: root

    property string expr: ""
    property bool done: false          // just pressed =: typing a digit starts over, an operator continues
    property real ans: 0
    readonly property var preview: Logic.evaluate(expr, prefs.deg)
    readonly property bool scientific: prefs.mode === "scientific"

    function fmt(n) {
        if (n === null || n === undefined) return ""
        const a = Math.abs(n)
        if (a < 1e15 && (a === 0 || a >= 1e-9)) return String(n)
        const [m, x] = n.toExponential(8).split("e")      // 1.5×10^20: still something evaluate() reads back
        return m.replace(/\.?0+$/, "") + "×10^" + x.replace("+", "")
    }
    function type(t) {
        if (done && /^[\d.(a-zπ√]/.test(t)) expr = ""
        done = false
        expr += t
    }
    function equals() {
        const v = Logic.evaluate(expr, prefs.deg)
        if (v === null) return
        ans = v
        expr = fmt(v)
        done = true
    }
    function back() { done = false; expr = expr.replace(/(asin|acos|atan|sin|cos|tan|sqrt|ln|log|pi)\($|[\s\S]$/, "") }
    function clear() { expr = ""; done = false }
    function press(k) {
        switch (k) {
        case "AC": return clear()
        case "⌫": return back()
        case "=": return equals()
        case "±": expr = expr ? "-(" + expr + ")" : "-"; done = false; return
        case "x²": return type("^2")
        case "Ans": return type(fmt(ans))
        case "Deg": case "Rad": prefs.deg = !prefs.deg; settings.writeAdapter(); return
        case "sin": case "cos": case "tan": case "ln": case "log": case "√": return type(k + "(")
        default: return type(k)
        }
    }

    // ~/.config/osprey/calculator.json: keypad and angle unit, kept between launches.
    FileView {
        id: settings
        path: Quickshell.env("HOME") + "/.config/osprey/calculator.json"
        printErrors: false
        JsonAdapter {
            id: prefs
            property string mode: "basic"
            property bool deg: true
        }
    }

    IpcHandler {
        target: "calculator"
        function open(): void {}
    }

    FloatingWindow {
        id: win
        visible: true
        title: I18n.tr("Calculator")
        implicitWidth: root.scientific ? 520 : 300
        implicitHeight: 470
        minimumSize: Qt.size(implicitWidth, 420)
        color: Theme.window
        onVisibleChanged: if (!visible) Qt.quit()

        TitleDrag {}

        Item {
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => {
                const ctrl = e.modifiers & Qt.ControlModifier
                if (ctrl && e.key === Qt.Key_C) Quickshell.clipboardText = root.fmt(root.done ? root.ans : root.preview) || root.expr
                else if (ctrl && e.key === Qt.Key_V) root.type(Quickshell.clipboardText.replace(/[^\d.+\-*/%^()!a-z×÷−π√ ]/g, ""))
                else if (ctrl) return
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.text === "=") root.equals()
                else if (e.key === Qt.Key_Backspace) root.back()
                else if (e.key === Qt.Key_Escape || e.key === Qt.Key_Delete) root.clear()
                else if (/^[\d.+\-*/%^()!a-z ]$/.test(e.text)) root.type(e.text)
                else return
                e.accepted = true
            }

            WindowDots { window: win; x: 16; y: 18 }
            Segmented {
                anchors { right: parent.right; top: parent.top; margins: 12 }
                options: [["basic", I18n.tr("Basic")], ["scientific", I18n.tr("Scientific")]]
                value: prefs.mode
                onPicked: v => { prefs.mode = v; settings.writeAdapter() }
            }

            ColumnLayout {
                anchors { fill: parent; topMargin: 48; margins: 14 }
                spacing: 10

                // the display: what you typed, and the answer as you type
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    Layout.preferredHeight: 104
                    spacing: 2
                    Item { Layout.fillHeight: true }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideLeft
                        text: !root.done && root.preview !== null && root.fmt(root.preview) !== root.expr ? "= " + root.fmt(root.preview) : " "
                        color: Theme.textDim
                        font { family: Theme.font; pixelSize: Theme.t(18) }
                    }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideLeft
                        text: root.expr || "0"
                        color: Theme.text
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 20
                        font { family: Theme.font; pixelSize: Theme.t(44); weight: Font.Light }
                    }
                }

                // the keys: the scientific ones (3 columns) to the left of the basic ones (4), row by row
                GridLayout {
                    id: pad
                    readonly property var basic: [["AC", "(", ")", "÷"], ["7", "8", "9", "×"], ["4", "5", "6", "−"], ["1", "2", "3", "+"], ["0", ".", "⌫", "="]]
                    readonly property var sci: [[prefs.deg ? "Deg" : "Rad", "π", "e"], ["sin", "cos", "tan"], ["ln", "log", "√"], ["x²", "^", "!"], ["Ans", "±", "%"]]
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    columns: root.scientific ? 7 : 4
                    rowSpacing: 8
                    columnSpacing: 8
                    Repeater {
                        model: pad.basic.reduce((all, row, i) => all.concat(root.scientific ? pad.sci[i] : [], row), [])
                        delegate: Key {}
                    }
                }
            }
        }
    }

    component Key: Rectangle {
        id: key
        required property string modelData
        readonly property bool op: "÷×−+=".includes(modelData)
        readonly property bool fn: !op && !/^[\d.]$/.test(modelData)
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1      // equal shares
        Layout.preferredHeight: 1
        radius: Theme.r(10)
        color: op ? (mouse.pressed ? Qt.darker(Theme.selected, 1.2) : Theme.selected)
             : mouse.pressed ? Theme.track : fn ? Theme.group : Theme.hover
        border.color: op ? Theme.selectedEdge : Theme.stroke
        Text {
            anchors.centerIn: parent
            text: key.modelData
            color: key.op ? Theme.selectedText : Theme.text
            font { family: Theme.font; pixelSize: key.fn && key.modelData.length > 1 ? 15 : 22; weight: key.op ? Font.DemiBold : Font.Normal }
        }
        MouseArea { id: mouse; anchors.fill: parent; onClicked: root.press(key.modelData) }
    }
}
