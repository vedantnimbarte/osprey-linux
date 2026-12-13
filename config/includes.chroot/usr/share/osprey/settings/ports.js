.pragma library
// Settings › Developer › Ports in Use: `ss -tulpnH` lines, e.g.
//   tcp LISTEN 0 511 [::1]:3000 [::]:* users:(("node",pid=1234,fd=20))
// -> { proto, port, local, name, pid }. ss shows the program only for the person's own processes.
// One row per program and port: the IPv4 and IPv6 sockets of one server collapse. Tested by tests/logic.test.js.
function parse(text) {
    const rows = {}
    for (const line of (text || "").split("\n")) {
        const m = /^(tcp|udp)\s+\S+\s+\d+\s+\d+\s+(\S+):(\d+)\s+\S+(?:\s+users:\(\("((?:[^"\\]|\\.)*)",pid=(\d+))?/.exec(line)
        if (!m) continue
        const addr = m[2].replace(/%[^\]]*/, "")       // 127.0.0.53%lo, [fe80::1%wlan0]
        const local = /^(127\.|\[::1\]$|\[::ffff:127\.)/.test(addr)
        const row = { proto: m[1], port: Number(m[3]), local, name: m[4] ?? "", pid: m[5] ? Number(m[5]) : 0 }
        const key = [row.proto, row.port, row.pid].join(" ")
        // Listening on 127.0.0.1 and on 0.0.0.0 too is reachable from the network.
        if (rows[key]) rows[key].local = rows[key].local && local
        else rows[key] = row
    }
    return Object.values(rows).sort((a, b) => a.port - b.port || a.proto.localeCompare(b.proto))
}
