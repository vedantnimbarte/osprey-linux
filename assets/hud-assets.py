#!/usr/bin/env python3
"""Draws the HUD themes' pictures and makes their interface sounds, with the standard library only.

  python3 assets/hud-assets.py [THEME…]   write the assets of every HUD theme, or of the ones named
                                         (arc-hud, amber), and the shared ones (about half a minute each)

Pictures are lines of light added onto a dark background: arcs, lines and dots are splatted into an
intensity buffer (one for the accent colour, one for white), then mixed over a radial gradient.
Writes, under config/includes.chroot/usr/share/osprey:
  themes/THEME/wallpapers/1-3.png     desktop pictures (2560x1440)
  themes/THEME/lock-ring.png          rings behind the lock screen clock (transparent)
  ../icons/Osprey-HUD[-Amber]         the theme's cursors (Xcursor)
  hud/scanline.png                    the scanline tile laid over HUD panels (every HUD theme)
  sounds/*.wav                        interface sounds (Settings › Sound › Interface sounds)
"""
import math
import os
import random
import struct
import sys
import wave
import zlib
from array import array

OSPREY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "config", "includes.chroot", "usr", "share", "osprey")

# The theme being drawn (use() sets them from THEMES, at the end): its accent, the background at the focus
# point and at the corners, and the dark outline of its cursors.
ACCENT = BG_IN = BG_OUT = DARK = None


# ------------------------------------------------------------------ files
def png(path, w, h, rows, alpha=False):
    """rows: bytes per row (RGB or RGBA)."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xffffffff)
    raw = b"".join(b"\0" + r for r in rows)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6 if alpha else 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    print(path)


# ------------------------------------------------------------------ drawing
class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.acc = array("f", bytes(4 * w * h))     # accent light
        self.hot = array("f", bytes(4 * w * h))     # white light (hot centres)

    def splat(self, x, y, v, hot=False):
        """Add v of light at (x, y), shared between the four nearest pixels."""
        if not (0 <= x < self.w - 1 and 0 <= y < self.h - 1):
            return
        buf = self.hot if hot else self.acc
        ix, iy = int(x), int(y)
        fx, fy = x - ix, y - iy
        i = iy * self.w + ix
        buf[i] += v * (1 - fx) * (1 - fy)
        buf[i + 1] += v * fx * (1 - fy)
        buf[i + self.w] += v * (1 - fx) * fy
        buf[i + self.w + 1] += v * fx * fy

    def arc(self, cx, cy, r, a0, a1, width=1.5, v=1.0, glow=0.0, hot=False):
        """Arc of radius r from angle a0 to a1 (degrees, 0 = right, clockwise on screen). glow: halo width in px."""
        a0, a1 = math.radians(a0), math.radians(a1)
        spread = width / 2 + glow * 2
        steps = max(1, int(spread * 2))
        for k in range(-steps, steps + 1):
            d = k * spread / steps
            if abs(d) <= width / 2:
                amt = v
            elif glow:
                amt = v * 0.35 * math.exp(-((abs(d) - width / 2) / glow) ** 2)
            else:
                continue
            rr = r + d
            if rr <= 0:
                continue
            n = max(2, int(abs(a1 - a0) * rr * 1.6))
            for j in range(n if abs(a1 - a0) >= 2 * math.pi - 1e-9 else n + 1):    # a full circle: no doubled seam
                a = a0 + (a1 - a0) * j / n
                self.splat(cx + math.cos(a) * rr, cy + math.sin(a) * rr, amt * 0.62, hot)

    def ring(self, cx, cy, r, **kw):
        self.arc(cx, cy, r, 0, 360, **kw)

    def dashes(self, cx, cy, r, count, on, offset=0.0, **kw):
        """count dashes around a ring, each `on` degrees long."""
        for i in range(count):
            a = offset + i * 360 / count
            self.arc(cx, cy, r, a, a + on, **kw)

    def ticks(self, cx, cy, r, count, length, major=0, major_len=0, v=0.8, width=1.2):
        for i in range(count):
            a = math.radians(i * 360 / count)
            ln = major_len if major and i % major == 0 else length
            self.line(cx + math.cos(a) * r, cy + math.sin(a) * r,
                      cx + math.cos(a) * (r + ln), cy + math.sin(a) * (r + ln), v=v, width=width)

    def line(self, x0, y0, x1, y1, width=1.2, v=1.0, glow=0.0, hot=False):
        dx, dy = x1 - x0, y1 - y0
        ln = math.hypot(dx, dy)
        if not ln:
            return
        nx, ny = -dy / ln, dx / ln
        spread = width / 2 + glow * 2
        steps = max(1, int(spread * 2))
        n = int(ln * 1.6) + 1
        for k in range(-steps, steps + 1):
            d = k * spread / steps
            if abs(d) <= width / 2:
                amt = v
            elif glow:
                amt = v * 0.35 * math.exp(-((abs(d) - width / 2) / glow) ** 2)
            else:
                continue
            for j in range(n + 1):
                t = j / n
                self.splat(x0 + dx * t + nx * d, y0 + dy * t + ny * d, amt * 0.62, hot)

    def disc(self, cx, cy, r, v, hot=False):
        """A soft filled glow: bright in the middle, fading to nothing at r."""
        rr = 0.5
        while rr < r:
            self.arc(cx, cy, rr, 0, 360, width=1, v=v * (1 - rr / r) ** 2, hot=hot)
            rr += 0.8

    def bracket(self, x, y, size, sx, sy, v=0.9, width=1.5):
        """An L-shaped corner bracket at (x, y) opening toward (sx, sy) = (±1, ±1)."""
        self.line(x, y, x + size * sx, y, v=v, width=width)
        self.line(x, y, x, y + size * sy, v=v, width=width)

    def grid(self, step, v):
        for x in range(0, self.w, step):
            self.line(x + 0.5, 0, x + 0.5, self.h - 2, width=1, v=v)
        for y in range(0, self.h, step):
            self.line(0, y + 0.5, self.w - 2, y + 0.5, width=1, v=v)

    def rows(self, focus, alpha=False):
        """Mix the light over the background (or, with alpha, over nothing) into PNG rows."""
        w, h = self.w, self.h
        fx, fy = focus
        far = math.hypot(max(fx, w - fx), max(fy, h - fy))
        out = []
        for y in range(h):
            row = bytearray()
            for x in range(w):
                i = y * w + x
                a, t = self.acc[i], self.hot[i]
                if alpha:
                    al = min(1.0, a + t)
                    if al <= 0.002:
                        row += b"\0\0\0\0"
                        continue
                    m = min(1.0, t / al) if al else 0
                    row += bytes(int(c + (255 - c) * m) for c in ACCENT) + bytes((int(al * 255),))
                    continue
                d = math.hypot(x - fx, y - fy) / far
                g = (1 - d) ** 2
                px = []
                for k in range(3):
                    base = BG_OUT[k] + (BG_IN[k] - BG_OUT[k]) * g
                    v = base + ACCENT[k] * a + 255 * t
                    px.append(255 if v >= 255 else int(v))
                row += bytes(px)
            out.append(bytes(row))
        return out


# ------------------------------------------------------------------ pictures
W, H = 2560, 1440


def core_rings(c, cx, cy, s=1.0, bloom=True):
    """The arc-reactor rings: shared by wallpaper 1 and the lock screen."""
    if bloom:
        c.disc(cx, cy, 120 * s, 0.10)
        c.disc(cx, cy, 46 * s, 0.35, hot=True)
    c.ring(cx, cy, 62 * s, width=3 * s, v=1.0, glow=10 * s)
    c.ring(cx, cy, 70 * s, width=1, v=0.5)
    c.dashes(cx, cy, 100 * s, 12, 22, width=10 * s, v=0.55, glow=4 * s)
    c.ring(cx, cy, 128 * s, width=1.2, v=0.7)
    c.ticks(cx, cy, 132 * s, 72, 6 * s, major=6, major_len=14 * s, v=0.55)
    c.dashes(cx, cy, 175 * s, 3, 80, offset=-60, width=7 * s, v=0.6, glow=6 * s)
    c.dashes(cx, cy, 190 * s, 60, 2.2, width=2, v=0.55)
    c.arc(cx, cy, 225 * s, 200, 340, width=1.5, v=0.7)
    c.arc(cx, cy, 225 * s, 20, 160, width=1.5, v=0.7)
    for a in (200, 340, 20, 160):
        r = math.radians(a)
        c.splat(cx + math.cos(r) * 225 * s, cy + math.sin(r) * 225 * s, 3.0)


def wallpaper_core():
    c = Canvas(W, H)
    cx, cy = W * 0.62, H * 0.5
    c.grid(64, 0.035)
    s = 2.0
    core_rings(c, cx, cy, s)
    c.dashes(cx, cy, 300 * s, 120, 0.8, width=1.5, v=0.4)
    c.arc(cx, cy, 330 * s, 150, 250, width=1, v=0.35)
    # Crosshair and readout brackets to the left of the core.
    c.line(cx - 700, cy, cx - 480, cy, width=1, v=0.45)
    c.line(cx + 480, cy, cx + 700, cy, width=1, v=0.45)
    c.line(cx, cy - 560, cx, cy - 480, width=1, v=0.45)
    c.line(cx, cy + 480, cx, cy + 560, width=1, v=0.45)
    bx, by = cx - 1180, cy - 160
    for sx, sy, x, y in ((1, 1, bx, by), (-1, 1, bx + 360, by), (1, -1, bx, by + 320), (-1, -1, bx + 360, by + 320)):
        c.bracket(x, y, 26, sx, sy, v=0.8)
    rnd = random.Random(7)
    for i in range(9):                                   # readout bars
        y = by + 30 + i * 30
        c.line(bx + 24, y, bx + 24 + rnd.randint(60, 300), y, width=6, v=0.28)
        c.line(bx + 24, y, bx + 34, y, width=6, v=0.8)
    for sx, sy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):  # screen corners
        c.bracket(W / 2 - sx * (W / 2 - 40), H / 2 - sy * (H / 2 - 40), 60, sx, sy, v=0.6, width=2)
    return c, (cx, cy)


def wallpaper_horizon():
    c = Canvas(W, H)
    hy = H * 0.6
    rnd = random.Random(3)
    for _ in range(900):                                 # stars above the horizon
        x, y = rnd.uniform(0, W), rnd.uniform(0, hy - 30)
        c.splat(x, y, rnd.uniform(0.2, 1.0) * (1 - y / hy * 0.6), hot=rnd.random() < 0.3)
    for k in range(-7, 8):                               # horizon glow
        c.line(0, hy + k, W - 2, hy + k, width=1, v=0.28 * math.exp(-(k / 3.5) ** 2))
    vx = W / 2                                           # floor: lines to the vanishing point
    for i in range(-40, 41):
        x = vx + i * 110
        c.line(vx + (x - vx) * 0.02, hy + 2, vx + (x - vx) * 3.2, H + 600, width=1.2, v=0.32)
    for k in range(1, 30):                               # and lines across, closer together far away
        y = hy + (k / 30) ** 2 * (H - hy) * 1.6
        if y < H:
            c.line(0, y, W - 2, y, width=1.2, v=0.15 + 0.3 * (y - hy) / (H - hy))
    cx, cy = W / 2, hy - 260                             # a ring rising over the horizon
    c.ring(cx, cy, 180, width=2.5, v=0.9, glow=12)
    c.dashes(cx, cy, 215, 36, 5, width=4, v=0.5)
    c.ticks(cx, cy, 240, 120, 6, major=10, major_len=16, v=0.45)
    c.disc(cx, cy, 160, 0.06)
    return c, (W / 2, hy)


def wallpaper_schematic():
    c = Canvas(W, H)
    rnd = random.Random(11)
    c.grid(32, 0.02)
    c.grid(160, 0.05)
    # Radar: rings, a sweep and contacts.
    cx, cy, R = W * 0.3, H * 0.55, 420
    for r in (R * 0.25, R * 0.5, R * 0.75, R):
        c.ring(cx, cy, r, width=1.2, v=0.5)
    c.line(cx - R, cy, cx + R, cy, width=1, v=0.3)
    c.line(cx, cy - R, cx, cy + R, width=1, v=0.3)
    for k in range(60):                                  # sweep: a fading fan of lines
        a = math.radians(-40 - k * 0.8)
        c.line(cx, cy, cx + math.cos(a) * R, cy + math.sin(a) * R, width=1.5, v=0.5 * (1 - k / 60) ** 2)
    for _ in range(7):
        a, r = rnd.uniform(0, 2 * math.pi), rnd.uniform(0.2, 0.95) * R
        c.disc(cx + math.cos(a) * r, cy + math.sin(a) * r, 7, 0.8, hot=True)
    c.ticks(cx, cy, R + 6, 180, 6, major=15, major_len=18, v=0.45)
    # Data panels on the right: framed boxes with bars and a waveform.
    for (x, y, w, h) in ((W * 0.6, H * 0.18, 760, 260), (W * 0.6, H * 0.18 + 300, 360, 380), (W * 0.6 + 400, H * 0.18 + 300, 360, 380)):
        for sx, sy, px, py in ((1, 1, x, y), (-1, 1, x + w, y), (1, -1, x, y + h), (-1, -1, x + w, y + h)):
            c.bracket(px, py, 22, sx, sy, v=0.85)
    x0, y0 = W * 0.6 + 30, H * 0.18 + 130                # waveform
    prev = None
    for i in range(700):
        t = i / 700
        y = y0 + math.sin(t * 31) * 40 * math.sin(t * 3.1) + math.sin(t * 97) * 8
        if prev:
            c.line(prev[0], prev[1], x0 + i, y, width=1.5, v=0.9, glow=3)
        prev = (x0 + i, y)
    bx, by = W * 0.6 + 30, H * 0.18 + 340                # level bars
    for i in range(10):
        hgt = rnd.randint(40, 300)
        c.line(bx + i * 32, by + 320, bx + i * 32, by + 320 - hgt, width=14, v=0.35)
    gx, gy = W * 0.6 + 580, H * 0.18 + 490               # a small gauge
    c.ring(gx, gy, 120, width=1.2, v=0.5)
    c.arc(gx, gy, 100, 135, 135 + 270 * 0.72, width=10, v=0.7, glow=4)
    c.ticks(gx, gy, 124, 36, 5, major=9, major_len=12, v=0.5)
    return c, (cx, cy)


def wallpaper_terrain():
    """A wireframe landscape scanned from above, a targeting reticle over it and readouts at the side."""
    c = Canvas(W, H)
    rnd = random.Random(5)
    hy = H * 0.46
    for _ in range(500):                                 # stars above the horizon
        c.splat(rnd.uniform(0, W), rnd.uniform(0, hy - 40), rnd.uniform(0.15, 0.7))
    for k in range(-4, 5):                               # horizon haze
        c.line(0, hy + k, W - 2, hy + k, width=1, v=0.18 * math.exp(-(k / 2.5) ** 2))

    def height(u, z):                                    # hills, with a valley down the middle
        return (math.sin(u * 3.1 + z * 0.7) * 0.5 + math.sin(u * 7.3 - z * 1.9) * 0.25 + math.sin(z * 0.9) * 0.4) \
            * (0.25 + 0.75 * abs(u))

    def project(u, z):
        return W / 2 + u * W * 1.5 / z, hy - (height(u, z) * 0.55 - 1.0) * H * 0.42 / z

    cols, rows = 64, 34
    zs = [1.2 + j * 0.32 for j in range(rows)]
    for j, z in enumerate(zs):                           # lines across, fading into the distance
        pts = [project(-1 + 2 * i / cols, z) for i in range(cols + 1)]
        for a, b in zip(pts, pts[1:]):
            c.line(*a, *b, width=1.2, v=0.55 / (1 + j * 0.12))
    for i in range(cols + 1):                            # and lines away from you
        u = -1 + 2 * i / cols
        pts = [project(u, z) for z in zs]
        for j, (a, b) in enumerate(zip(pts, pts[1:])):
            c.line(*a, *b, width=1.2, v=0.4 / (1 + j * 0.12))
    cx, cy = W / 2, H * 0.3                              # the reticle (theme.json "rings" turn round it)
    c.ring(cx, cy, 150, width=2.5, v=0.9, glow=10)
    c.ticks(cx, cy, 158, 72, 6, major=6, major_len=16, v=0.55)
    for a in (0, 90, 180, 270):
        r = math.radians(a)
        c.line(cx + math.cos(r) * 70, cy + math.sin(r) * 70, cx + math.cos(r) * 125, cy + math.sin(r) * 125, width=2, v=0.8)
    c.disc(cx, cy, 6, 0.9, hot=True)
    bx, by = 140, H * 0.2                                # readouts on the left
    for sx, sy, x, y in ((1, 1, bx, by), (-1, 1, bx + 420, by), (1, -1, bx, by + 300), (-1, -1, bx + 420, by + 300)):
        c.bracket(x, y, 24, sx, sy, v=0.8)
    for i in range(12):
        y = by + 26 + i * 22
        c.line(bx + 24, y, bx + 24 + rnd.randint(40, 360), y, width=5, v=0.3)
    for sx, sy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):  # screen corners
        c.bracket(W / 2 - sx * (W / 2 - 40), H / 2 - sy * (H / 2 - 40), 60, sx, sy, v=0.6, width=2)
    return c, (cx, hy)


def lock_ring():
    c = Canvas(840, 840)
    core_rings(c, 420, 420, 1.75, bloom=False)
    return c


def scanline():
    """A 1x3 tile: one faint light line, two clear. HUD panels repeat it."""
    return [b"\xff\xff\xff\x0c", b"\0\0\0\0", b"\0\0\0\0"]


# ------------------------------------------------------------------ cursors
def seg_dist(px, py, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy or 1)))
    return math.hypot(px - ax - t * dx, py - ay - t * dy)


def inside(px, py, poly):
    hit = False
    for (ax, ay), (bx, by) in zip(poly, poly[1:] + poly[:1]):
        if (ay > py) != (by > py) and px < ax + (py - ay) * (bx - ax) / (by - ay):
            hit = not hit
    return hit


ARROW = [(0.12, 0.06), (0.12, 0.78), (0.3, 0.62), (0.43, 0.9), (0.53, 0.85), (0.41, 0.58), (0.66, 0.58)]


def cursor_shape(kind, x, y, w):
    """(dark, light) coverage at unit point (x, y); w: line width in unit coordinates."""
    if kind == "arrow":
        d = min(seg_dist(x, y, *a, *b) for a, b in zip(ARROW, ARROW[1:] + ARROW[:1]))
        return (1.0 if inside(x, y, ARROW) or d < w * 1.6 else 0.0), (1.0 if d < w * 0.6 else 0.0)
    if kind == "beam":
        segs = [(0.5, 0.16, 0.5, 0.84), (0.36, 0.16, 0.64, 0.16), (0.36, 0.84, 0.64, 0.84)]
    elif kind == "cross":
        segs = [(0.5, 0.08, 0.5, 0.4), (0.5, 0.6, 0.5, 0.92), (0.08, 0.5, 0.4, 0.5), (0.6, 0.5, 0.92, 0.5)]
    else:                                            # reticle: a ring, four ticks and a dot
        segs = [(0.5, 0.06, 0.5, 0.24), (0.5, 0.76, 0.5, 0.94), (0.06, 0.5, 0.24, 0.5), (0.76, 0.5, 0.94, 0.5)]
    d = min(seg_dist(x, y, *s) for s in segs)
    if kind == "reticle":
        d = min(d, abs(math.hypot(x - 0.5, y - 0.5) - 0.3), max(0.0, math.hypot(x - 0.5, y - 0.5) - 0.04))
    return (1.0 if d < w * 1.6 else 0.0), (1.0 if d < w * 0.6 else 0.0)


def cursor_image(kind, size):
    """ARGB32 pixels (premultiplied, as Xcursor wants them) of one cursor at `size` px."""
    w, n, dark, light = max(1.2, size / 16) / size, 4, DARK, ACCENT
    out = array("I")
    for py in range(size):
        for px in range(size):
            dk = lt = 0.0
            for sy in range(n):
                for sx in range(n):
                    a, b = cursor_shape(kind, (px + (sx + 0.5) / n) / size, (py + (sy + 0.5) / n) / size, w)
                    dk += a
                    lt += b
            dk, lt = dk / n / n * 0.9, lt / n / n
            al = lt + dk * (1 - lt)
            rgb = [round(255 * (lc / 255 * lt + dc / 255 * dk * (1 - lt))) for lc, dc in zip(light, dark)]
            out.append(round(al * 255) << 24 | rgb[0] << 16 | rgb[1] << 8 | rgb[2])
    return out


def xcursor(path, kind, hot):
    sizes = (24, 32, 48)
    chunks = []
    for size in sizes:
        px = cursor_image(kind, size)
        if sys.byteorder != "little":
            px.byteswap()
        chunks.append(struct.pack("<9I", 36, 0xfffd0002, size, 1, size, size, round(hot[0] * size), round(hot[1] * size), 0)
                      + px.tobytes())
    pos, toc = 16 + 12 * len(sizes), b""
    for size, c in zip(sizes, chunks):
        toc += struct.pack("<3I", 0xfffd0002, size, pos)
        pos += len(c)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(struct.pack("<4s3I", b"Xcur", 16, 0x10000, len(sizes)) + toc + b"".join(chunks))


def cursors(dirname, name, theme):
    """A HUD cursor theme: the pointers people see most; the rest come from Bibata (index.theme)."""
    base = os.path.join(OSPREY, "..", "icons", dirname)
    os.makedirs(os.path.join(base, "cursors"), exist_ok=True)
    with open(os.path.join(base, "index.theme"), "w", newline="\n") as f:
        f.write(f"[Icon Theme]\nName={name}\nComment={theme} pointers, drawn for Osprey\nInherits=Bibata-Modern-Classic\n")
    for kind, hot, names in (("arrow", (0.12, 0.06), ("left_ptr", "default", "arrow", "top_left_arrow")),
                             ("reticle", (0.5, 0.5), ("pointer", "hand2", "hand1", "pointing_hand")),
                             ("beam", (0.5, 0.5), ("text", "xterm", "ibeam")),
                             ("cross", (0.5, 0.5), ("crosshair", "cross", "tcross"))):
        for name in names:                           # copies, not links: they survive any checkout
            xcursor(os.path.join(base, "cursors", name), kind, hot)
    print(base)


# ------------------------------------------------------------------ sounds
RATE = 44100


def tone(parts, path, volume=0.22):
    """parts: (seconds, start Hz, end Hz) played in turn, each with a quick fade in and out."""
    data = array("h")
    phase = 0.0
    for dur, f0, f1 in parts:
        n = int(dur * RATE)
        for i in range(n):
            t = i / n
            f = f0 + (f1 - f0) * t
            phase += 2 * math.pi * f / RATE
            env = min(1.0, i / (0.004 * RATE)) * (1 - t) ** 1.5
            v = math.sin(phase) * 0.8 + math.sin(phase * 2) * 0.2      # a little edge, still soft
            data.append(int(v * env * volume * 32767))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes() if sys.byteorder == "little" else (data.byteswap() or data).tobytes())
    print(path)


THEMES = {
    "arc-hud": dict(accent=(0x35, 0xd0, 0xff), bg_in=(0x0a, 0x1c, 0x2a), bg_out=(0x02, 0x05, 0x08), dark=(6, 11, 16),
                    walls=(wallpaper_core, wallpaper_horizon, wallpaper_schematic),
                    cursors=("Osprey-HUD", "Osprey HUD", "Arc HUD")),
    "amber": dict(accent=(0xff, 0xb0, 0x00), bg_in=(0x1e, 0x12, 0x02), bg_out=(0x05, 0x03, 0x00), dark=(12, 8, 0),
                  walls=(wallpaper_terrain, wallpaper_schematic, wallpaper_horizon),
                  cursors=("Osprey-HUD-Amber", "Osprey HUD Amber", "Amber terminal")),
}


def use(t):
    global ACCENT, BG_IN, BG_OUT, DARK
    ACCENT, BG_IN, BG_OUT, DARK = t["accent"], t["bg_in"], t["bg_out"], t["dark"]


def main(names):
    for tid in names or THEMES:
        t = THEMES[tid]
        use(t)
        theme = os.path.join(OSPREY, "themes", tid)
        for i, make in enumerate(t["walls"], 1):
            c, focus = make()
            png(os.path.join(theme, "wallpapers", f"{i}.png"), W, H, c.rows(focus))
        lr = lock_ring()
        png(os.path.join(theme, "lock-ring.png"), lr.w, lr.h, lr.rows((420, 420), alpha=True), alpha=True)
        cursors(*t["cursors"])
    png(os.path.join(OSPREY, "hud", "scanline.png"), 1, 3, scanline(), alpha=True)
    snd = os.path.join(OSPREY, "sounds")
    tone([(0.05, 1400, 1700), (0.06, 2100, 2300)], os.path.join(snd, "open.wav"), 0.16)
    tone([(0.09, 880, 880), (0.16, 1320, 1320)], os.path.join(snd, "notify.wav"))
    tone([(0.30, 900, 300)], os.path.join(snd, "lock.wav"))
    tone([(0.55, 180, 1200), (0.12, 1600, 1600), (0.2, 2400, 2400)], os.path.join(snd, "intro.wav"), 0.18)


if __name__ == "__main__":
    main(sys.argv[1:])
