.pragma library
// Pure helpers for the shell (no QML types), tested by tests/logic.test.js.

// Launcher relevance of `text` for lowercase query `q`; 0 means no match.
function score(q, text) {
    if (!q || !text) return 0
    const t = text.toLowerCase()
    if (t === q) return 1000
    if (t.startsWith(q)) return 800 - t.length
    if (t.split(/[\s\-_.]+/).some(w => w.startsWith(q))) return 600 - t.length
    const k = t.indexOf(q)
    if (k >= 0) return 400 - k
    let j = 0
    for (const c of t) {
        if (c === q[j]) j++
        if (j === q.length) return 200 - t.length
    }
    return 0
}

// Calculator for Spotlight: + - * / % ^ and parentheses. Returns a number, or null if `s` isn't math.
function calc(s) {
    s = s.trim()
    if (!/^[\d\s.+\-*/%^()]+$/.test(s) || !/\d/.test(s) || !/\d\s*[+\-*/%^]|\)/.test(s)) return null
    return evaluate(s, false)
}

// The Calculator app's maths (and calc's): + - × ÷ % ^ !, parentheses, sin cos tan asin acos atan (in degrees
// when `deg`), ln log sqrt √ abs, pi π e. "2(3)" and "2π" multiply. Returns a number, or null when `s` isn't
// a complete expression or the result isn't finite.
function evaluate(s, deg) {
    s = String(s).replace(/×/g, "*").replace(/÷/g, "/").replace(/−/g, "-").replace(/π/g, "pi").replace(/√/g, "sqrt").trim()
    if (!s) return null
    const toRad = x => deg ? x * Math.PI / 180 : x
    const fromRad = x => deg ? x * 180 / Math.PI : x
    const fns = {
        sin: x => Math.sin(toRad(x)), cos: x => Math.cos(toRad(x)), tan: x => Math.tan(toRad(x)),
        asin: x => fromRad(Math.asin(x)), acos: x => fromRad(Math.acos(x)), atan: x => fromRad(Math.atan(x)),
        ln: Math.log, log: Math.log10, sqrt: Math.sqrt, abs: Math.abs,
    }
    const consts = { pi: Math.PI, e: Math.E }
    let i = 0
    const skip = () => { while (s[i] === " ") i++ }
    function fact(n) {
        if (n < 0 || n !== Math.floor(n) || n > 170) throw new Error("factorial")
        let r = 1
        for (let k = 2; k <= n; k++) r *= k
        return r
    }
    function atom() {
        skip()
        if (s[i] === "(") {
            i++
            const v = sum()
            skip()
            if (s[i++] !== ")") throw new Error("paren")
            return v
        }
        if (s[i] === "-") { i++; return -power() }
        if (s[i] === "+") { i++; return power() }
        const word = /^[a-z]+/.exec(s.slice(i))
        if (word) {
            i += word[0].length
            if (word[0] in fns) return fns[word[0]](power())
            if (word[0] in consts) return consts[word[0]]
            throw new Error("name")
        }
        const m = /^(\d+\.?\d*|\.\d+)/.exec(s.slice(i))
        if (!m) throw new Error("number")
        i += m[0].length
        return parseFloat(m[0])
    }
    function postfix() {
        let v = atom()
        for (;;) {
            skip()
            if (s[i] === "!") { i++; v = fact(v); continue }
            if (s[i] === "(" || /[a-z]/.test(s[i] ?? "")) { v *= atom(); continue }   // 2(3), 2pi
            return v
        }
    }
    function power() {
        const b = postfix()
        skip()
        if (s[i] === "^") { i++; return Math.pow(b, power()) }
        return b
    }
    function product() {
        let v = power()
        for (;;) {
            skip()
            const op = s[i]
            if (op !== "*" && op !== "/" && op !== "%") return v
            i++
            const r = power()
            v = op === "*" ? v * r : op === "/" ? v / r : v % r
        }
    }
    function sum() {
        let v = product()
        for (;;) {
            skip()
            const op = s[i]
            if (op !== "+" && op !== "-") return v
            i++
            const r = product()
            v = op === "+" ? v + r : v - r
        }
    }
    try {
        const v = sum()
        skip()
        if (i !== s.length || !isFinite(v)) return null
        return Math.round(v * 1e10) / 1e10
    } catch (e) {
        return null
    }
}

// Mission Control: lay out windows (sizes = [[w, h], ...]) in a W x H area.
// Returns [{x, y, w, h}] — a centred grid that keeps each window's aspect ratio.
function grid(sizes, W, H, gap) {
    const n = sizes.length
    if (!n) return []
    const cols = Math.max(1, Math.min(n, Math.ceil(Math.sqrt(n * W / H / 1.4))))
    const rows = Math.ceil(n / cols)
    const cw = (W - gap * (cols + 1)) / cols
    const ch = (H - gap * (rows + 1)) / rows
    return sizes.map((sz, idx) => {
        const r = Math.floor(idx / cols)
        const c = idx % cols
        const inRow = r === rows - 1 ? n - cols * (rows - 1) : cols
        const k = Math.min(cw / Math.max(sz[0], 1), ch / Math.max(sz[1], 1), 1)
        const w = sz[0] * k
        const h = sz[1] * k
        const x0 = (W - (inRow * cw + (inRow - 1) * gap)) / 2
        return { x: x0 + c * (cw + gap) + (cw - w) / 2, y: gap + r * (ch + gap) + (ch - h) / 2, w: w, h: h }
    })
}

// Dock magnification: icon size for the icon at `index` when the pointer is at `mouseX`
// (in row coordinates of the un-magnified dock; pass -1 when the pointer is outside).
function magnify(index, base, spacing, mouseX, amount) {
    if (mouseX < 0) return base
    const center = index * (base + spacing) + base / 2
    const f = Math.max(0, 1 - Math.abs(mouseX - center) / (base * 2.5))
    return base * (1 + amount * f * f)
}

// Schedules (Night Shift, Focus): is `now` (minutes since midnight) between "HH:MM" `from` and `to`?
// Wraps past midnight (22:00–07:00). Equal times mean never.
function inSchedule(now, from, to) {
    const m = s => { const p = /^(\d{1,2}):(\d{2})$/.exec(String(s || "").trim()); return p ? (+p[1] % 24) * 60 + Math.min(59, +p[2]) : -1 }
    const a = m(from), b = m(to)
    if (a < 0 || b < 0 || a === b) return false
    return a < b ? now >= a && now < b : now >= a || now < b
}

// Cmd+Tab: apps (window classes) in most-recently-used order. windows: [{cls, addr}], mru: [addr, ...].
function appOrder(windows, mru) {
    const rank = a => { const i = mru.indexOf(a); return i < 0 ? 1e9 : i }
    const sorted = windows.slice().sort((x, y) => rank(x.addr) - rank(y.addr))
    const out = []
    for (const w of sorted) if (w.cls && !out.includes(w.cls)) out.push(w.cls)
    return out
}

// Emoji picker: Unicode's emoji-test.txt -> [{ e, n, g }] (glyph, name, group). Fully-qualified only,
// without skin-tone variants and components, so each emoji appears once.
function parseEmoji(text) {
    const out = []
    let g = ""
    for (const line of text.split("\n")) {
        if (line.startsWith("# group: ")) { g = line.slice(9).trim(); continue }
        const m = /;\s*fully-qualified\s*#\s*(\S+)\s+E\d+\.\d+\s+(.+)$/.exec(line)
        if (m && g !== "Component" && !m[2].includes("skin tone")) out.push({ e: m[1], n: m[2].trim(), g })
    }
    return out
}

// Emoji whose name matches `q` (lowercase), best first; no fuzzy matches ("cat" shouldn't find "ice skate").
function emojiFind(list, q) {
    if (!q) return list
    return list.map((x, i) => ({ x, i, s: score(q, x.n) }))
        .filter(y => y.s >= 400 - y.x.n.length)
        .sort((a, b) => b.s - a.s || a.i - b.i)
        .map(y => y.x)
}

// Calendar widget: day numbers for `month` (0-11) of `year` in rows of 7, starting on `firstDay`
// (0 = Sunday, 1 = Monday…); 0 marks the blanks before the 1st and after the last day.
function monthGrid(year, month, firstDay) {
    const lead = (new Date(year, month, 1).getDay() - firstDay + 7) % 7
    const days = new Date(year, month + 1, 0).getDate()
    const out = []
    for (let i = 0; i < lead; i++) out.push(0)
    for (let d = 1; d <= days; d++) out.push(d)
    while (out.length % 7) out.push(0)
    return out
}

// A screen's desktops as the shell shows them: its workspaces with a positive id, in order, numbered by position
// (1, 2, 3…) so a gap (a removed desktop, another screen's) never shows. A workspace whose screen isn't known
// yet shows on every screen; no `screen`: every desktop.   workspaces: [{ id, screen }]
function desktops(workspaces, screen) {
    return workspaces.filter(w => w.id > 0 && (!screen || !w.screen || w.screen === screen))
        .sort((a, b) => a.id - b.id).map((w, i) => ({ id: w.id, n: i + 1 }))
}

// ------------------------------------------------------------------------------------------ desktop widgets

// Widgets without a saved position: stacked down from the top right, right-aligned, starting a new column to the
// left when one fills up. items: [{ id, w, h }] in order; m: { top, right, bottom, gap }. -> { id: [x, y] }
function autoPlace(items, W, H, m) {
    const out = {}
    let right = W - m.right, y = m.top, colW = 0
    for (const it of items) {
        if (colW > 0 && y + it.h > H - m.bottom) { right -= colW + m.gap; y = m.top; colW = 0 }
        out[it.id] = [Math.max(0, right - it.w), y]
        y += it.h + m.gap
        colW = Math.max(colW, it.w)
    }
    return out
}

// ------------------------------------------------------------------------------------------ files on the desktop

// Where desktop icon I goes: columns filled top to bottom from the top left (widgets take the top right).
// m: { left, top, bottom, w, h } (w × h: one cell). -> [x, y]
function iconCell(i, H, m) {
    const rows = Math.max(1, Math.floor((H - m.top - m.bottom) / m.h))
    return [m.left + Math.floor(i / rows) * m.w, m.top + (i % rows) * m.h]
}

// A new folder's name that isn't among NAMES: "untitled folder", then "untitled folder 2"… (as Files does).
function untitledFolder(names) {
    let name = "untitled folder", n = 2
    while (names.includes(name)) name = "untitled folder " + n++
    return name
}

// A file's icon from its extension: the shell has no MIME database (Files asks GIO). Icon theme names.
function fileIcon(name) {
    const ext = (/\.([^.]+)$/.exec(name) || ["", ""])[1].toLowerCase()
    const kinds = [
        ["image-x-generic", "png jpg jpeg gif webp svg bmp tif tiff heic avif"],
        ["video-x-generic", "mp4 mkv webm mov avi m4v"],
        ["audio-x-generic", "mp3 flac ogg opus wav m4a aac"],
        ["application-pdf", "pdf"],
        ["package-x-generic", "zip tar gz tgz bz2 xz zst 7z rar deb"],
        ["x-office-document", "doc docx odt rtf"],
        ["x-office-spreadsheet", "xls xlsx ods csv"],
        ["x-office-presentation", "ppt pptx odp"],
        ["text-x-script", "sh py js"]
    ]
    const k = kinds.find(k => ext && k[1].split(" ").includes(ext))
    return k ? k[0] : "text-x-generic"
}

// System monitor sample (WidgetData's probe): "cpu ..." from /proc/stat, Mem lines from /proc/meminfo,
// "net RX TX" per interface, "disk SIZE_KB USED_KB". -> { cpu: [total, idle], mem: [total, available] (bytes),
// net: [rx, tx] (bytes, all interfaces but lo), disk: [used, size] (bytes) }
function parseStats(text) {
    const s = { cpu: [0, 0], mem: [0, 0], net: [0, 0], disk: [0, 0] }
    for (const line of String(text).split("\n")) {
        const f = line.trim().split(/\s+/), n = f.slice(1).map(Number)
        if (f[0] === "cpu") s.cpu = [n.reduce((a, b) => a + b, 0), n[3] + (n[4] || 0)]     // idle + iowait
        else if (f[0] === "MemTotal:") s.mem[0] = n[0] * 1024
        else if (f[0] === "MemAvailable:") s.mem[1] = n[0] * 1024
        else if (f[0] === "net") { s.net[0] += n[0] || 0; s.net[1] += n[1] || 0 }
        else if (f[0] === "disk") s.disk = [n[1] * 1024, n[0] * 1024]
    }
    return s
}

// The next alarm to ring after `now` (osprey-clock alarms: [{ time: "07:30", days: [1..7, Mon = 1] (empty:
// once), label, on }]). -> { label, time, at: Date } or null
function nextAlarm(alarms, now) {
    let best = null
    for (const a of alarms || []) {
        const t = /^(\d{1,2}):(\d{2})$/.exec(a.time || "")
        if (a.on === false || !t) continue
        for (let d = 0; d < 8; d++) {
            const at = new Date(now.getFullYear(), now.getMonth(), now.getDate() + d, +t[1], +t[2])
            if (at > now && (!(a.days || []).length || a.days.includes(at.getDay() || 7))) {
                if (!best || at < best.at) best = { label: a.label || "", time: a.time, at: at }
                break
            }
        }
    }
    return best
}

// 245 -> "4:05", 3723 -> "1:02:03"
function countdown(sec) {
    const s = Math.max(0, Math.round(sec)), h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60
    const two = n => (n < 10 ? "0" : "") + n
    return (h ? h + ":" + two(m) : m) + ":" + two(s % 60)
}

// Seconds since something happened -> "just now", "5 min ago", "2 h ago", "yesterday", "3 days ago"
function ago(sec) {
    if (sec < 60) return "just now"
    if (sec < 3600) return Math.floor(sec / 60) + " min ago"
    if (sec < 86400) return Math.floor(sec / 3600) + " h ago"
    const d = Math.floor(sec / 86400)
    return d === 1 ? "yesterday" : d + " days ago"
}

// `date +%z` -> minutes east of UTC: "+0530" -> 330, "-0800" -> -480
function parseOffset(z) {
    const m = /^([+-])(\d{2})(\d{2})$/.exec(String(z).trim())
    return m ? (m[1] === "-" ? -1 : 1) * (+m[2] * 60 + +m[3]) : 0
}

// "America/New_York" -> "New York"
function zoneName(tz) { return String(tz).split("/").pop().replace(/_/g, " ") }
