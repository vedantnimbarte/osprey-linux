"""Checks System Settings › About › Reset: which accounts, snapshots and home entries Erase All Content and
Settings deletes (erase-all), when it refuses, and Reset All Settings moving ~/.config/osprey (osprey-settings).
Run: python3 tests/test_reset.py"""
import io
import os
import shutil
import tempfile
import types
from contextlib import redirect_stderr, redirect_stdout

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "../config/includes.chroot")


def load(path, name):
    g = {"__name__": name}
    exec(open(os.path.join(ROOT, path), encoding="utf-8").read(), g)
    return g


e = load("usr/lib/osprey/erase-all", "erase_all")

# People's accounts: uid 1000-59999 only (not root, system accounts, nobody), malformed lines skipped.
passwd = """root:x:0:0:root:/root:/bin/bash
_greetd:x:999:999::/var/lib/greetd:/usr/sbin/nologin
ana:x:1000:1000:Ana:/home/ana:/bin/bash
admin:x:1001:1001:Administrator:/home/admin:/bin/bash
last:x:59999:59999::/home/last:/bin/bash
toohigh:x:60000:60000::/home/x:/bin/bash
nobody:x:65534:65534:nobody:/nonexistent:/usr/sbin/nologin
broken:x:abc:1::/home/b:/bin/bash
short:x:1002
"""
assert e["people"](passwd) == ["ana", "admin", "last"], e["people"](passwd)
assert e["NAME"].fullmatch("ana") and e["NAME"].fullmatch("host$")
assert not any(e["NAME"].fullmatch(n) for n in ("..", ".", "a/b", "-r", ""))

# Snapshots: every numbered folder but "Fresh install"; an unreadable info.xml doesn't make it kept.
snaps = tempfile.mkdtemp()
for n, desc in (("1", "Fresh install"), ("2", "Before update"), ("10", "Fresh installation")):
    os.makedirs(os.path.join(snaps, n))
    with open(os.path.join(snaps, n, "info.xml"), "w") as f:
        f.write(f"<?xml version=\"1.0\"?>\n<snapshot><type>single</type><num>{n}</num><description>{desc}</description></snapshot>\n")
os.makedirs(os.path.join(snaps, "3"))                        # no info.xml
os.makedirs(os.path.join(snaps, "4"))
open(os.path.join(snaps, "4", "info.xml"), "w").write("<snapshot><description>Fresh install")   # broken
os.makedirs(os.path.join(snaps, "0"))
os.makedirs(os.path.join(snaps, "notes"))
assert e["snapshots"](snaps, keep="Fresh install") == [2, 3, 4, 10], e["snapshots"](snaps, keep="Fresh install")
assert e["snapshots"](snaps) == [1, 2, 3, 4, 10]
assert e["snapshots"](os.path.join(snaps, "missing")) == []

# /home: everything but snapper's .snapshots, lost+found and other disks mounted there.
home = tempfile.mkdtemp()
for d in ("ana", ".snapshots", "lost+found", "old-account", "usb"):
    os.makedirs(os.path.join(home, d))
open(os.path.join(home, ".hidden"), "w").close()
mounts = e["mount_points"]("""22 1 0:21 / / rw - btrfs /dev/mapper/ospreyroot rw,subvol=/@
23 22 0:21 /@home /home rw - btrfs /dev/mapper/ospreyroot rw,subvol=/@home
40 23 8:17 / %s rw - ext4 /dev/sdb1 rw
41 23 8:18 / /home/my\\040disk rw - ext4 /dev/sdb2 rw
""" % os.path.join(home, "usb"))
assert mounts == {"/", "/home", os.path.join(home, "usb"), "/home/my disk"}, mounts
assert e["home_entries"](home, mounts) == [os.path.join(home, n) for n in (".hidden", "ana", "old-account")]

# main(): only with both markers; drops a marker left once Setup Assistant made the new account;
# deletes no files while an account is left.
tmp = tempfile.mkdtemp()
e["MARK"], e["PENDING"] = os.path.join(tmp, "erase-pending"), os.path.join(tmp, "setup-pending")
steps = []
e["erase_accounts"] = lambda: steps.append("accounts")
e["erase_files"] = lambda: steps.append("files")
os.geteuid = lambda: 0
os.sync = getattr(os, "sync", lambda: None)      # so this also runs on Windows
out = io.StringIO()
with redirect_stdout(out), redirect_stderr(out):
    assert e["main"]() == 0 and steps == []                         # nothing pending
    open(e["MARK"], "w").close()
    assert e["main"]() == 0 and steps == [] and not os.path.exists(e["MARK"])     # setup already done: dropped
    open(e["MARK"], "w").close()
    open(e["PENDING"], "w").close()
    e["erase_accounts"] = lambda: (steps.append("accounts"), e["failed"].append("userdel ana: busy"))
    assert e["main"]() == 1 and steps == ["accounts"] and os.path.exists(e["MARK"])   # fail closed, tried again
    e["failed"].clear()
    steps.clear()
    e["erase_accounts"] = lambda: steps.append("accounts")
    assert e["main"]() == 0 and steps == ["accounts", "files"] and not os.path.exists(e["MARK"])
    assert os.path.exists(e["PENDING"])                             # Setup Assistant opens next

# Reset All Settings: ~/.config/osprey moves to a dated backup, a new account's defaults come back, the theme
# is applied again; with no settings yet, nothing is moved.
os.environ.pop("HYPRLAND_INSTANCE_SIGNATURE", None)
s = load("usr/bin/osprey-settings", "osprey_settings")
h = tempfile.mkdtemp()
conf = s["DIR"] = os.path.join(h, ".config", "osprey")             # never the real ~/.config/osprey
skel = tempfile.mkdtemp()
open(os.path.join(skel, "dock.json"), "w").write("[]")
s["SKEL"] = skel
ran = []
s["subprocess"] = types.SimpleNamespace(run=lambda cmd, **k: ran.append(cmd), DEVNULL=None,
                                        Popen=lambda cmd, **k: ran.append(cmd))
os.makedirs(conf)
open(os.path.join(conf, "settings.json"), "w").write('{"theme": "amber"}')
out = io.StringIO()
with redirect_stdout(out), redirect_stderr(out):
    assert s["main"](["osprey-settings", "reset"]) == 0
backup = out.getvalue().strip()
assert backup.startswith(conf + "-backup-") and open(os.path.join(backup, "settings.json")).read() == '{"theme": "amber"}'
assert sorted(os.listdir(conf)) == ["dock.json"], os.listdir(conf)
assert ran == [["osprey-theme", "apply"]], ran                      # not in Hyprland: no shell restart

shutil.rmtree(conf)
out = io.StringIO()
with redirect_stdout(out), redirect_stderr(out):
    assert s["reset"]() == 0
assert out.getvalue().strip() == "" and os.listdir(conf) == ["dock.json"]
print("reset: ok")
