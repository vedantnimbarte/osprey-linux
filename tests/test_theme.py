"""Checks osprey-theme: bundled themes load, apply writes every target, user choices are respected.
Run: python3 tests/test_theme.py"""
import json
import os
import re
import tempfile
from importlib.machinery import SourceFileLoader

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "../config/includes.chroot")
t = SourceFileLoader("osprey_theme", os.path.join(ROOT, "usr/bin/osprey-theme")).load_module()

home = tempfile.mkdtemp()
t.HOME = home
t.SYSTEM = os.path.realpath(os.path.join(ROOT, "usr/share/osprey/themes"))
t.USER = os.path.join(home, ".local/share/osprey/themes")
t.CONF = os.path.join(home, ".config/osprey")
t.SETTINGS = os.path.join(t.CONF, "settings.json")
t.CURRENT = os.path.join(t.CONF, "theme.json")
calls = []
t.run = lambda *cmd: calls.append(list(cmd))
gs = {("org.gnome.Ptyxis", "default-profile-uuid"): "p1"}       # pretend Ptyxis has one profile, palette "gnome"
t.gsettings_get = lambda schema, key: gs.get((schema, key), "gnome" if key == "palette" else None)


def settings(d):
    os.makedirs(t.CONF, exist_ok=True)
    with open(t.SETTINGS, "w") as f:
        json.dump(d, f)


def read(p):
    with open(os.path.join(home, p)) as f:
        return f.read()


# Every bundled theme is valid and has a wallpaper.
themes = t.all_themes()
assert [x["id"] for x in themes][:2] == ["osprey-dark", "osprey-light"] and len(themes) == 10, [x["id"] for x in themes]
assert all(x["wallpapers"] for x in themes if not x["id"].startswith("osprey-")), "theme without wallpaper"

# Old settings (appearance) map to themes; auto follows the clock.
assert t.chosen({"appearance": "light"}) == "osprey-light" and t.chosen({}) == "osprey-dark"
assert t.resolve("auto") in ("osprey-light", "osprey-dark") and t.resolve("nope") == "osprey-dark"

# Bad values never reach config files.
try:
    t.validate({"colors": {"background": "red;}"}}, "/x")
    raise AssertionError("invalid colour accepted")
except ValueError:
    pass
v = t.validate({"colors": dict.fromkeys(t.COLORS, "#112233"), "style": {"font": "x\"; rm", "radius": 999}}, "/x")
assert v["style"]["font"] == "Inter" and v["style"]["radius"] == 32 and len(v["terminal"]) == 16
v = t.validate({"colors": dict.fromkeys(t.COLORS, "#112233"), "style": {"hud": "yes", "displayFont": "x\"; rm"}}, "/x")
assert v["style"]["hud"] is False and v["style"]["displayFont"] == "Inter" and v["lockRing"] == ""

# Apply: shell, Hyprland, kitty, GTK, Neovim, btop, VS Code and Zed.
os.makedirs(os.path.join(home, ".config/gtk-4.0"))
with open(os.path.join(home, ".config/gtk-4.0/gtk.css"), "w") as f:      # Osprey's old stylesheet gets replaced
    f.write("/* Osprey: macOS-style traffic-light window buttons (GTK 4 / libadwaita). */\nwindowcontrols { }\n")
os.makedirs(os.path.join(home, ".var/app/com.visualstudio.code"))
os.makedirs(os.path.join(home, ".var/app/dev.zed.Zed/config/zed"))
with open(os.path.join(home, ".var/app/dev.zed.Zed/config/zed/settings.json"), "w") as f:
    f.write('// Zed settings\n{\n  "ui_font_size": 16, // big\n  "url": "https://x//y",\n}\n')
settings({"theme": "nord", "wallpaper": "default"})
t.apply()
cur = json.loads(read(".config/osprey/theme.json"))
assert cur["id"] == "nord" and cur["colors"]["accent"] == "#88c0d0"
assert "radius = 10" in read(".config/osprey/theme.lua") and "rgba(88c0d099)" in read(".config/osprey/theme.lua")
assert "background #2e3440" in read(".config/kitty/osprey-colors.conf")
assert "@define-color accent_bg_color #88c0d0;" in read(".config/gtk-4.0/osprey-theme.css")
assert read(".config/gtk-3.0/gtk.css").startswith('@import url("osprey-theme.css");')
assert "traffic-light" not in read(".config/gtk-4.0/gtk.css") and read(".config/gtk-4.0/gtk.css").startswith("@import")
assert "windowcontrols:hover > button.close > image { background-color: #bf616a" in read(".config/gtk-4.0/osprey-theme.css")
assert "button.titlebutton.close" in read(".config/gtk-3.0/osprey-theme.css")
assert "#NautilusPathBar { border-radius: 999px" in read(".config/gtk-4.0/osprey-theme.css")      # Files restyle
assert "Nautilus" not in read(".config/gtk-3.0/osprey-theme.css")
assert "Background=#2e3440" in read(".local/share/org.gnome.Ptyxis/palettes/osprey-nord.palette")
assert ["gsettings", "set", "org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/p1/", "palette", "osprey-nord"] in calls
assert "glow" not in read(".config/osprey/theme.lua")      # focused windows get a plain shadow, no accent glow
assert 'red = "rgba(bf616aff)"' in read(".config/osprey/theme.lua")      # hyprbars title-bar buttons
assert 'vim.g.colors_name = "osprey"' in read(".config/osprey/theme/nvim.lua")
assert 'color_theme = "osprey"' in read(".config/btop/btop.conf")
vs = json.loads(read(".var/app/com.visualstudio.code/config/Code/User/settings.json"))
assert vs["workbench.colorCustomizations"]["editor.background"] == "#2e3440" and vs["osprey.theme"] == "nord"
zs = read(".var/app/dev.zed.Zed/config/zed/settings.json")
assert '"theme": "Osprey"' in zs and "// big" in zs and t.jsonc(zs)["url"] == "https://x//y"
assert any(c[:3] == ["osprey-settings", "set", "wallpaper"] and "/nord/" in c[3] for c in calls), calls
assert "standard lock screen" in read(".config/osprey/lock.conf")

# A HUD theme: the shell gets "hud" and the display font, the lock screen its HUD look and rings.
settings({"theme": "arc-hud", "wallpaper": "default"})
t.apply()
cur = json.loads(read(".config/osprey/theme.json"))
assert cur["style"]["hud"] is True and cur["style"]["displayFont"] == "Orbitron", cur["style"]
assert cur["lockRing"].endswith("/arc-hud/lock-ring.png") and os.path.isfile(cur["lockRing"])
assert os.path.isfile(os.path.join(ROOT, "usr/share/fonts/truetype/orbitron/Orbitron[wght].ttf"))   # its displayFont ships
lock = read(".config/osprey/lock.conf")
assert "$fieldRounding = 0" in lock and "path = " + cur["lockRing"] in lock
# Windows: an accent-to-blue border that turns and no glow, the HUD cursor (set live), Rajdhani a little larger.
lua = read(".config/osprey/theme.lua")
assert 'activeBorder = { colors = { "rgba(35d0ffee)", "rgba(3b8cffee)" }, angle = 45 }' in lua and "hud = true" in lua, lua
assert 'cursor = "Osprey-HUD"' in lua and "glow" not in lua and "shadow = false" in lua
assert ["gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", "Osprey-HUD"] in calls
assert cur["style"]["fontScale"] == 1.12 and cur["style"]["font"] == "Rajdhani"
assert os.path.isfile(os.path.join(ROOT, "usr/share/icons/Osprey-HUD/cursors/left_ptr"))
assert os.path.isfile(os.path.join(ROOT, "usr/share/fonts/truetype/rajdhani/Rajdhani-Medium.ttf"))
# Turning rings: only for the theme's own pictures, with four fractions each.
walls = cur["wallpapers"]
assert set(cur["rings"]) == {walls[0], walls[1]} and cur["rings"][walls[0]] == [0.62, 0.5, 0.365, 0.288]
v = t.validate({"colors": dict.fromkeys(t.COLORS, "#112233"), "rings": {"../x.png": [0, 0, 0, 0], "a.png": [2, 0, 0, 0]},
                "style": {"fontScale": 9}}, "/x")
assert v["rings"] == {} and v["style"]["fontScale"] == 1.5 and v["style"]["cursor"] == "Bibata-Modern-Classic"
assert "hud = false" in t.hypr_lua(t.load("nord"))
# Amber Terminal: the same HUD, amber, with its own cursors, rings over pictures 1 and 3, and lock-screen rings.
a = t.load("amber")
assert a["style"]["hud"] and a["style"]["cursor"] == "Osprey-HUD-Amber" and a["lockRing"].endswith("/amber/lock-ring.png")
assert set(a["rings"]) == {a["wallpapers"][0], a["wallpapers"][2]} and len(a["wallpapers"]) == 3
assert os.path.isfile(os.path.join(ROOT, "usr/share/icons/Osprey-HUD-Amber/cursors/left_ptr"))
assert 'activeBorder = { colors = { "rgba(ffb000ee)", "rgba(ff9a3cee)" }, angle = 45 }' in t.hypr_lua(a)
# Login screen: a bundled theme only, written for the greeter; off removes it.
t.LOGIN = os.path.join(home, "login-theme.json")
d = t.login_screen("arc-hud")
assert json.load(open(t.LOGIN))["hud"] is True and d["wallpaper"] == walls[0] and d["lockRing"] == cur["lockRing"]
for bad in ("../etc", "dracula"):
    try:
        t.login_screen(bad)
        raise AssertionError("login screen accepted " + bad)
    except ValueError:
        pass
t.login_screen("off")
assert not os.path.exists(t.LOGIN)
# Every variable lock.conf sets is one hyprlock.conf defines before sourcing it, and then uses.
with open(os.path.join(ROOT, "usr/share/osprey/hypr/hyprlock.conf")) as f:
    head, body = f.read().split("source = $HOME/.config/osprey/lock.conf")
for name in re.findall(r"^(\$\w+) =", lock, re.M):
    assert name + " =" in head and name in body, name

# Switching back to Osprey Dark: stock VS Code look, wallpaper follows; your own picture would stay.
calls.clear()
settings({"theme": "osprey-dark", "wallpaper": os.path.join(t.SYSTEM, "nord/wallpapers/1.jpg")})
t.apply()
vs = json.loads(read(".var/app/com.visualstudio.code/config/Code/User/settings.json"))
assert "workbench.colorCustomizations" not in vs and vs["workbench.colorTheme"] == "Default Dark Modern"
assert any(c[:3] == ["osprey-settings", "set", "wallpaper"] and c[3].endswith("/default.jpg") for c in calls), calls
calls.clear()
settings({"theme": "gruvbox", "wallpaper": "/home/me/Pictures/cat.jpg"})
t.apply()
assert not any(c[:3] == ["osprey-settings", "set", "wallpaper"] for c in calls), calls

# Apps with their own colour choices are left alone.
with open(os.path.join(home, ".var/app/com.visualstudio.code/config/Code/User/settings.json"), "w") as f:
    json.dump({"workbench.colorTheme": "Dracula"}, f)
settings({"theme": "tokyo-night"})
t.apply()
assert json.loads(read(".var/app/com.visualstudio.code/config/Code/User/settings.json")) == {"workbench.colorTheme": "Dracula"}
# Every theme has 3 wallpapers; "next" cycles through them and wraps; your own picture is never replaced.
assert all(len(x["wallpapers"]) == 3 for x in t.all_themes() if not x["id"].startswith("osprey-")), "photo count"
walls = t.load("nord")["wallpapers"]
for cur, want in ((walls[0], walls[1]), (walls[2], walls[0]), ("default", walls[0])):
    calls.clear()
    settings({"theme": "nord", "wallpaper": cur})
    assert t.next_wallpaper(quiet=True) == want, (cur, want)
    assert ["osprey-settings", "set", "wallpaper", want] in calls
settings({"theme": "nord", "wallpaper": walls[0]})
assert t.next_wallpaper(-1, quiet=True) == walls[2]
calls.clear()
settings({"theme": "nord", "wallpaper": "/home/me/Pictures/cat.jpg"})
assert t.next_wallpaper(quiet=True) is None and not any(c[:3] == ["osprey-settings", "set", "wallpaper"] for c in calls)

# The lock screen link points at the wallpaper (and can be moved).
pic = os.path.join(t.SYSTEM, "nord/wallpapers/1.jpg")
t.lock_wallpaper(os.path.join(t.SYSTEM, "gruvbox/wallpapers/1.jpg"))
t.lock_wallpaper(pic)
assert os.path.realpath(os.path.join(t.CONF, "lock-wallpaper")) == os.path.realpath(pic)

# Installing from a repository keeps only theme.json and pictures.
import shutil
import types
repo = tempfile.mkdtemp()
with open(os.path.join(repo, "theme.json"), "w") as f:
    json.dump({"name": "Dracula", "colors": dict.fromkeys(t.COLORS, "#282a36"), "wallpapers": ["/etc/passwd"]}, f)
os.makedirs(os.path.join(repo, "wallpapers"))
open(os.path.join(repo, "wallpapers", "a.png"), "wb").write(b"png")
open(os.path.join(repo, "install.sh"), "w").write("rm -rf ~")
real_run = t.subprocess.run
t.subprocess.run = lambda cmd, **kw: (shutil.copytree(repo, cmd[-1]), types.SimpleNamespace(returncode=0, stderr=""))[1]
d = t.install("https://github.com/someone/osprey-theme-dracula")
t.subprocess.run = real_run
assert d["id"] == "dracula" and d["user"] and [os.path.basename(w) for w in d["wallpapers"]] == ["a.png"], d
assert sorted(os.listdir(os.path.join(t.USER, "dracula"))) == ["theme.json", "wallpapers"]
try:
    t.install("file:///etc")
    raise AssertionError("non-https URL accepted")
except ValueError:
    pass
print("theme ok")
