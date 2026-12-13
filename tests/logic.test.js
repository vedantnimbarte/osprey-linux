// Run: node tests/logic.test.js   (loads the QML JS library by stripping its pragma)
const fs = require("fs")
const path = require("path")
const assert = require("assert")
const src = fs.readFileSync(path.join(__dirname, "../config/includes.chroot/usr/share/osprey/shell/logic.js"), "utf8")
const L = new Function(src.replace(/^\.pragma library.*$/m, "") + "; return { score, calc, evaluate, grid, magnify, inSchedule, appOrder, parseEmoji, emojiFind, monthGrid, desktops, autoPlace, iconCell, untitledFolder, fileIcon, parseStats, nextAlarm, countdown, ago, parseOffset, zoneName }")()

// calc
assert.strictEqual(L.calc("2+2"), 4)
assert.strictEqual(L.calc("2 + 3 * 4"), 14)
assert.strictEqual(L.calc("(2+3)*4"), 20)
assert.strictEqual(L.calc("2^10"), 1024)
assert.strictEqual(L.calc("2^3^2"), 512)
assert.strictEqual(L.calc("-3 + 5"), 2)
assert.strictEqual(L.calc("10 / 4"), 2.5)
assert.strictEqual(L.calc("0.1 + 0.2"), 0.3)
assert.strictEqual(L.calc("10 % 3"), 1)
assert.strictEqual(L.calc("(5)"), 5)
assert.strictEqual(L.calc("1/0"), null)
assert.strictEqual(L.calc("42"), null)        // a bare number isn't a calculation
assert.strictEqual(L.calc("firefox"), null)
assert.strictEqual(L.calc("2+"), null)
assert.strictEqual(L.calc("(2+3"), null)
assert.strictEqual(L.calc("alert(1)"), null)

// evaluate (the Calculator app): functions, constants, degrees, factorial, implicit multiplication
assert.strictEqual(L.evaluate("42"), 42)
assert.strictEqual(L.evaluate("2×3÷4−1"), 0.5)
assert.strictEqual(L.evaluate("sqrt(16)+√9"), 7)
assert.strictEqual(L.evaluate("sin(30)", true), 0.5)
assert.strictEqual(L.evaluate("sin(pi/2)"), 1)
assert.strictEqual(L.evaluate("cos(0)"), 1)
assert.strictEqual(L.evaluate("atan(1)", true), 45)
assert.strictEqual(L.evaluate("2π"), Math.round(2 * Math.PI * 1e10) / 1e10)
assert.strictEqual(L.evaluate("2(3+4)"), 14)
assert.strictEqual(L.evaluate("5!"), 120)
assert.strictEqual(L.evaluate("3!^2"), 36)
assert.strictEqual(L.evaluate("-2^2"), -4)
assert.strictEqual(L.evaluate("2^-1"), 0.5)
assert.strictEqual(L.evaluate("log(1000)"), 3)
assert.strictEqual(L.evaluate("ln(e)"), 1)
assert.strictEqual(L.evaluate("(-1)!"), null)
assert.strictEqual(L.evaluate("foo(2)"), null)
assert.strictEqual(L.evaluate("sqrt(-1)"), null)
assert.strictEqual(L.evaluate("2+"), null)
assert.strictEqual(L.evaluate(""), null)

// score: exact > prefix > word prefix > substring > subsequence > none
const s = q => t => L.score(q, t)
assert.ok(s("fire")("Firefox") > s("fire")("Campfire"))
assert.ok(s("files")("Files") > s("files")("Files and Folders"))
assert.ok(s("edit")("Text Editor") > s("edit")("Credits"))
assert.ok(s("tx")("Text Editor") > 0)
assert.strictEqual(s("zzz")("Firefox"), 0)
assert.strictEqual(L.score("", "Firefox"), 0)

// grid: every window fits inside the area, keeps aspect ratio, no overlap
for (const n of [1, 2, 3, 5, 8, 13]) {
    const sizes = Array.from({ length: n }, (_, i) => [800 + i * 37, 600 + i * 11])
    const g = L.grid(sizes, 1600, 900, 20)
    assert.strictEqual(g.length, n)
    g.forEach((r, i) => {
        assert.ok(r.x >= 0 && r.y >= 0 && r.x + r.w <= 1600 + 1e-6 && r.y + r.h <= 900 + 1e-6, `fits ${n}/${i}`)
        assert.ok(Math.abs(r.w / r.h - sizes[i][0] / sizes[i][1]) < 1e-6, "aspect")
        g.forEach((o, j) => {
            if (j <= i) return
            const overlap = r.x < o.x + o.w && o.x < r.x + r.w && r.y < o.y + o.h && o.y < r.y + r.h
            assert.ok(!overlap, `overlap ${n}: ${i},${j}`)
        })
    })
}
assert.deepStrictEqual(L.grid([], 100, 100, 10), [])
assert.ok(L.grid([[200, 100]], 1600, 900, 20)[0].w === 200, "small windows are not upscaled")

// magnify: biggest under the pointer, falls off, base when outside
assert.strictEqual(L.magnify(0, 50, 4, -1, 0.6), 50)
assert.ok(L.magnify(2, 50, 4, 2 * 54 + 25, 0.6) === 80)
assert.ok(L.magnify(3, 50, 4, 2 * 54 + 25, 0.6) < 80)
assert.strictEqual(L.magnify(9, 50, 4, 25, 0.6), 50)

// inSchedule: plain ranges, ranges past midnight, bad input
assert.ok(L.inSchedule(9 * 60, "08:00", "17:00"))
assert.ok(!L.inSchedule(17 * 60, "08:00", "17:00"), "end is exclusive")
assert.ok(L.inSchedule(23 * 60, "22:00", "07:00") && L.inSchedule(3 * 60, "22:00", "07:00"))
assert.ok(!L.inSchedule(12 * 60, "22:00", "07:00"))
assert.ok(!L.inSchedule(600, "10:00", "10:00") && !L.inSchedule(600, "", "07:00") && !L.inSchedule(600, "ten", "11:00"))

// appOrder: most recent first, one entry per app, never-focused windows last
assert.deepStrictEqual(L.appOrder([{ cls: "a", addr: "1" }, { cls: "b", addr: "2" }, { cls: "a", addr: "3" }, { cls: "c", addr: "4" }], ["3", "2"]), ["a", "b", "c"])
assert.deepStrictEqual(L.appOrder([{ cls: "", addr: "1" }], []), [])

// parseEmoji: fully-qualified only, no skin tones or components; emojiFind: by name, no fuzzy matches
const emojiTest = [
    "# group: Smileys & Emotion",
    "1F600                                                  ; fully-qualified     # \u{1F600} E1.0 grinning face",
    "263A FE0F                                              ; fully-qualified     # ☺️ E0.6 smiling face",
    "263A                                                   ; unqualified         # ☺ E0.6 smiling face",
    "# group: People & Body",
    "1F44B 1F3FB                                            ; fully-qualified     # \u{1F44B}\u{1F3FB} E1.0 waving hand: light skin tone",
    "1F468 200D 1F4BB                                       ; fully-qualified     # \u{1F468}‍\u{1F4BB} E4.0 man technologist",
    "# group: Component",
    "1F3FB                                                  ; fully-qualified     # \u{1F3FB} E1.0 light skin tone",
    "# group: Activities",
    "26F8 FE0F                                              ; fully-qualified     # ⛸️ E0.7 ice skate",
    "# group: Animals & Nature",
    "1F408                                                  ; fully-qualified     # \u{1F408} E0.7 cat",
].join("\n")
const em = L.parseEmoji(emojiTest)
assert.deepStrictEqual(em.map(x => x.n), ["grinning face", "smiling face", "man technologist", "ice skate", "cat"])
assert.strictEqual(em[0].e, "\u{1F600}")
assert.strictEqual(em[2].e, "\u{1F468}‍\u{1F4BB}", "ZWJ sequences stay one glyph")
assert.strictEqual(em[0].g, "Smileys & Emotion")
assert.deepStrictEqual(L.emojiFind(em, "cat").map(x => x.n), ["cat"])
assert.deepStrictEqual(L.emojiFind(em, "fac").map(x => x.n), ["smiling face", "grinning face"], "word matches, shorter names first")
assert.strictEqual(L.emojiFind(em, "").length, em.length)

// monthGrid: November 2026 starts on a Sunday; blanks pad to whole weeks
const nov = L.monthGrid(2026, 10, 1)
assert.strictEqual(nov.length % 7, 0)
assert.deepStrictEqual(nov.slice(0, 7), [0, 0, 0, 0, 0, 0, 1], "Monday-first week")
assert.deepStrictEqual(L.monthGrid(2026, 10, 0).slice(0, 2), [1, 2], "Sunday-first week")
assert.strictEqual(L.monthGrid(2028, 1, 1).filter(Boolean).length, 29, "leap year")

// desktops: numbered by position (gaps and special workspaces don't show)
assert.deepStrictEqual(L.desktops([{ id: 3 }, { id: 1 }, { id: -98 }, { id: 4 }]),      // -98: minimized windows
    [{ id: 1, n: 1 }, { id: 3, n: 2 }, { id: 4, n: 3 }])
// a row per screen, numbered within it; a workspace whose screen isn't known yet shows on every screen
const two = [{ id: 1, screen: "A" }, { id: 2, screen: "B" }, { id: 5, screen: "A" }, { id: 3, screen: "B" }, { id: 7 }]
assert.deepStrictEqual(L.desktops(two, "A"), [{ id: 1, n: 1 }, { id: 5, n: 2 }, { id: 7, n: 3 }])
assert.deepStrictEqual(L.desktops(two, "B"), [{ id: 2, n: 1 }, { id: 3, n: 2 }, { id: 7, n: 3 }])
assert.strictEqual(L.desktops(two).length, 5, "no screen: every desktop")

// autoPlace: a right-aligned column from the top right; a new column to the left when it's full
const m = { top: 50, right: 20, bottom: 100, gap: 10 }
assert.deepStrictEqual(L.autoPlace([{ id: "a", w: 200, h: 200 }, { id: "b", w: 416, h: 200 }], 1000, 800, m),
    { a: [780, 50], b: [564, 260] })
const full = L.autoPlace([{ id: "a", w: 200, h: 300 }, { id: "b", w: 200, h: 300 }, { id: "c", w: 200, h: 300 }], 1000, 800, m)
assert.deepStrictEqual(full.c, [570, 50], "third card doesn't fit under the dock: next column")
assert.deepStrictEqual(L.autoPlace([], 1000, 800, m), {})

// iconCell, untitledFolder, fileIcon: files on the desktop
const cell = { left: 10, top: 40, bottom: 60, w: 100, h: 100 }     // 700 px high: 6 rows
assert.deepStrictEqual(L.iconCell(0, 700, cell), [10, 40])
assert.deepStrictEqual(L.iconCell(5, 700, cell), [10, 540], "last row")
assert.deepStrictEqual(L.iconCell(6, 700, cell), [110, 40], "full column: next one to the right")
assert.deepStrictEqual(L.iconCell(1, 50, cell), [110, 40], "no room: still one row")
assert.strictEqual(L.untitledFolder([]), "untitled folder")
assert.strictEqual(L.untitledFolder(["untitled folder", "untitled folder 2", "notes.txt"]), "untitled folder 3")
assert.strictEqual(L.untitledFolder(["untitled folder 2"]), "untitled folder")
assert.strictEqual(L.fileIcon("Report.PDF"), "application-pdf")
assert.strictEqual(L.fileIcon("backup.tar.gz"), "package-x-generic")
assert.strictEqual(L.fileIcon("README"), "text-x-generic")
assert.strictEqual(L.fileIcon(".bashrc"), "text-x-generic")

// parseStats
const st = L.parseStats(["cpu  100 0 50 800 50 0 0 0 0 0", "MemTotal:  1000 kB", "MemAvailable:  250 kB",
                         "net 10 20", "net 5 1", "disk 1000 400", ""].join("\n"))
assert.deepStrictEqual(st, { cpu: [1000, 850], mem: [1024000, 256000], net: [15, 21], disk: [409600, 1024000] })

// nextAlarm: Tuesday 1 December 2026, 08:00
const now = new Date(2026, 11, 1, 8, 0)
assert.strictEqual(L.nextAlarm([], now), null)
assert.strictEqual(L.nextAlarm([{ time: "09:00", days: [], on: false }], now), null, "off")
assert.strictEqual(L.nextAlarm([{ time: "07:30", days: [] }], now).at.getDate(), 2, "once, already past today: tomorrow")
const weekday = L.nextAlarm([{ time: "07:00", days: [1, 2, 3, 4, 5], label: "Work" }, { time: "09:00", days: [6, 7] }], now)
assert.strictEqual(weekday.label, "Work")
assert.strictEqual(weekday.at.getDate(), 2, "Wednesday 07:00 beats Saturday 09:00")
assert.strictEqual(L.nextAlarm([{ time: "07:00", days: [2] }], now).at.getDate(), 8, "Tuesdays only, past today: next week")

// countdown, ago, parseOffset, zoneName
assert.strictEqual(L.countdown(245), "4:05")
assert.strictEqual(L.countdown(3723), "1:02:03")
assert.strictEqual(L.countdown(-5), "0:00")
assert.strictEqual(L.ago(30), "just now")
assert.strictEqual(L.ago(300), "5 min ago")
assert.strictEqual(L.ago(7200), "2 h ago")
assert.strictEqual(L.ago(90000), "yesterday")
assert.strictEqual(L.ago(3 * 86400), "3 days ago")
assert.strictEqual(L.parseOffset("+0530"), 330)
assert.strictEqual(L.parseOffset("-0800"), -480)
assert.strictEqual(L.parseOffset("junk"), 0)
assert.strictEqual(L.zoneName("America/New_York"), "New York")

console.log("logic.js: all checks passed")

// ---------------------------------------------------------------- keyboard shortcuts (settings/shortcuts.js)
const OSPREY = path.join(__dirname, "../config/includes.chroot/usr/share/osprey")
const K = new Function(fs.readFileSync(path.join(OSPREY, "settings/shortcuts.js"), "utf8").replace(/^\.pragma library.*$/m, "") +
    "; return { parse, norm, split, expand, keysOf, isOff, changed, conflict, withKeys, withOff, withReset, fromQt, caps, isMouse }")()
const cat = K.parse(fs.readFileSync(path.join(OSPREY, "shortcuts.txt"), "utf8"))
assert.ok(cat.length > 80)
assert.ok(cat.every(e => e.id && e.keys && e.name && e.cat), "every row has id, keys, name, category")
assert.strictEqual(new Set(cat.map(e => e.id)).size, cat.length, "ids are unique")
// no two defaults share a combo
for (const e of cat) assert.strictEqual(K.conflict(cat, {}, e.id, e.keys.split(",")[0].trim()), null, e.id + " clashes")
// every id has an action in osprey.lua
const lua = fs.readFileSync(path.join(OSPREY, "hypr/osprey.lua"), "utf8")
for (const e of cat) assert.ok(lua.includes(`["${e.id}"] = `) || new RegExp(`[\\s,]${e.id} = `).test(lua), "no action for " + e.id)

assert.strictEqual(K.norm("ctrl + super + c"), K.norm("SUPER + CTRL + C"))
assert.strictEqual(K.norm("SUPER + SHIFT + Z"), "SUPER + SHIFT + z")
assert.deepStrictEqual(K.expand("CTRL + #").length, 9)
assert.deepStrictEqual(K.caps("SUPER + SHIFT + 3"), ["⇧", "⌘", "3"])
assert.deepStrictEqual(K.caps("SUPER + CTRL + ALT + Space"), ["⌃", "⌥", "⌘", "Space"])
assert.deepStrictEqual(K.caps("ALT + Left"), ["⌥", "←"])
assert.deepStrictEqual(K.caps("XF86AudioRaiseVolume"), ["Volume Up"])
assert.deepStrictEqual(K.caps("XF86KbdLightOnOff"), ["Kbd Light On Off"])
// Latin-1 keys (German, French, Nordic… layouts): recorded by their xkb name, shown as the letter
const QT_CTRL = 0x04000000, QT_META = 0x10000000
assert.strictEqual(K.fromQt(0xd6, QT_META), "SUPER + odiaeresis")      // ö (Qt reports the capital)
assert.strictEqual(K.fromQt(0xdf, QT_CTRL), "CTRL + ssharp")           // ß
assert.strictEqual(K.fromQt(0xa7, QT_META), "SUPER + section")         // §
assert.strictEqual(K.fromQt(0xd7, QT_META), "SUPER + multiply")        // × stays itself
assert.strictEqual(K.fromQt(0x41a, QT_META), "")                       // Cyrillic: not recordable (yet)
assert.deepStrictEqual(K.caps("SUPER + odiaeresis"), ["⌘", "Ö"])
assert.deepStrictEqual(K.caps("CTRL + ssharp"), ["⌃", "ß"])
assert.deepStrictEqual(K.caps("SUPER + section"), ["⌘", "§"])
assert.ok(K.isMouse(cat.find(e => e.id === "move-window")))

// recording: Qt key codes and modifiers -> Hyprland combos
const META = 0x10000000, SHIFT = 0x02000000, CTRL = 0x04000000, ALT = 0x08000000
assert.strictEqual(K.fromQt(0x4b, META), "SUPER + K")
assert.strictEqual(K.fromQt(0x21, META | SHIFT), "SUPER + SHIFT + 1", "Shift+1 arrives as !")
assert.strictEqual(K.fromQt(0x01000012, ALT | CTRL), "CTRL + ALT + Left")
assert.strictEqual(K.fromQt(0x20, META), "SUPER + Space")
assert.strictEqual(K.fromQt(0x01000031, 0), "F2")
assert.strictEqual(K.fromQt(0x5b, META), "SUPER + bracketleft")
assert.strictEqual(K.fromQt(0x01000022, META), "", "a modifier on its own")

// user changes: stored as differences, conflicts found across "#" and multi-key rows
let mine = K.withKeys(cat, {}, "copy", "SUPER + K")
assert.deepStrictEqual(mine, { copy: { keys: "SUPER + K" } })
assert.ok(K.changed(cat.find(e => e.id === "copy"), mine))
assert.strictEqual(K.conflict(cat, mine, "paste", "SUPER + K").entry.id, "copy")
assert.strictEqual(K.conflict(cat, mine, "paste", "SUPER + C"), null, "Copy moved off Cmd+C")
assert.strictEqual(K.conflict(cat, {}, "spotlight", "CTRL + 4").entry.id, "desktop-go")
assert.strictEqual(K.conflict(cat, {}, "spotlight", "F3").entry.id, "mission-control")
assert.strictEqual(K.conflict(cat, {}, "files", "CTRL + #").entry.id, "desktop-go")
assert.deepStrictEqual(K.withKeys(cat, mine, "copy", "super + c"), {}, "back to the default drops the entry")
mine = K.withOff({}, "lock", true)
assert.ok(K.isOff(cat.find(e => e.id === "lock"), mine))
assert.strictEqual(K.conflict(cat, mine, "spotlight", "SUPER + CTRL + Q"), null, "a turned-off shortcut doesn't clash")
assert.deepStrictEqual(K.withOff(mine, "lock", false), {})
assert.deepStrictEqual(K.withReset({ copy: { keys: "", off: true } }, "copy"), {})

console.log("shortcuts.js: all checks passed")

// ---------------------------------------------------------------- ports in use (settings/ports.js)
const P = new Function(fs.readFileSync(path.join(OSPREY, "settings/ports.js"), "utf8").replace(/^\.pragma library.*$/m, "") + "; return { parse }")()
const ss = [
    'tcp   LISTEN 0      511            [::1]:3000          [::]:*    users:(("node",pid=1234,fd=20))',
    'tcp   LISTEN 0      511        127.0.0.1:3000       0.0.0.0:*    users:(("node",pid=1234,fd=21))',
    'tcp   LISTEN 0      4096         0.0.0.0:8080       0.0.0.0:*    users:(("Web Content",pid=77,fd=3))',
    'tcp   LISTEN 0      4096            [::]:8080          [::]:*    users:(("Web Content",pid=77,fd=4))',
    'udp   UNCONN 0      0        127.0.0.53%lo:53       0.0.0.0:*',
    'tcp   LISTEN 0      128                *:22               *:*',
    'udp   UNCONN 0      0     [fe80::1%wlan0]:546          [::]:*',
    '',
].join("\n")
assert.deepStrictEqual(P.parse(ss), [
    { proto: "tcp", port: 22, local: false, name: "", pid: 0 },
    { proto: "udp", port: 53, local: true, name: "", pid: 0 },
    { proto: "udp", port: 546, local: false, name: "", pid: 0 },
    { proto: "tcp", port: 3000, local: true, name: "node", pid: 1234 },      // ::1 and 127.0.0.1: one row
    { proto: "tcp", port: 8080, local: false, name: "Web Content", pid: 77 },
])
assert.deepStrictEqual(P.parse("garbage\n"), [])
// Also on 0.0.0.0: reachable from the network.
assert.strictEqual(P.parse(ss + 'tcp LISTEN 0 511 0.0.0.0:3000 0.0.0.0:* users:(("node",pid=1234,fd=22))').find(r => r.port === 3000).local, false)
console.log("ports.js: all checks passed")
