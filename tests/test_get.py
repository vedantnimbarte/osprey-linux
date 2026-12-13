"""Checks osprey-get and the catalog: entries are well-formed, sets point at real items, installed state comes
from Flathub/Debian/mise, web apps get a safe launcher, removing refuses what others need. Runs osprey-get
against stub commands (flatpak, dpkg, pkexec, mise…) in a temporary home. Run: python3 tests/test_get.py"""
import json
import os
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "../config/includes.chroot")
GET = os.path.join(ROOT, "usr/bin/osprey-get")
CATALOG = os.path.join(ROOT, "usr/share/osprey/catalog.json")
SETS = os.path.join(ROOT, "usr/share/osprey/sets.json")

# ------------------------------------------------------------------ the catalog itself
items = json.load(open(CATALOG, encoding="utf-8"))
ids = [i["id"] for i in items]
assert len(ids) == len(set(ids)), "duplicate ids"
CATEGORIES = {"Apps", "Editors & Terminals", "Gaming", "Media & Creative", "Productivity & Chat", "Web Apps", "Services",
              "Development", "AI", "GPU", "Languages"}
CUSTOM = {"steam", "dev-tools", "mise", "node", "uv", "docker", "lazydocker", "db-postgres", "db-mysql", "db-redis",
          "db-mongodb", "claude-code", "codex", "gemini-cli", "opencode", "ollama", "lmstudio", "dictation",
          "semantic-search", "cuda", "nvidia-container", "rocm", "tailscale", "chezmoi", "nerd-font",
          "flutter", "azure-cli"}
for i in items:
    assert {"id", "name", "detail", "icon", "category"} <= set(i), i
    assert i["category"] in CATEGORIES, i
    sources = [k for k in ("flatpak", "apt", "url", "mise") if k in i]
    assert len(sources) <= 1, i
    assert sources or i["id"] in CUSTOM or i["id"].startswith("im-"), f"{i['id']}: no way to install it"
    if "url" in i:
        assert i["id"].startswith("web-") and i["url"].startswith("https://"), i
sets = json.load(open(SETS, encoding="utf-8"))
for s in sets:
    for x in s["items"]:
        assert x in ids, f"set {s['id']}: unknown item {x}"

# ------------------------------------------------------------------ osprey-get with stub commands
home = tempfile.mkdtemp()
stubs = os.path.join(home, "stubs")
os.makedirs(stubs)
calls = os.path.join(home, "calls")
STUBS = {
    "flatpak": 'case "$1" in info) case " $FAKE_FLATPAKS " in *" $2 "*) exit 0 ;; esac; exit 1 ;; esac; echo "flatpak $*" >>"$CALLS"',
    "dpkg": 'case "$1" in -s) case " $FAKE_DEBS " in *" $2 "*) exit 0 ;; esac; exit 1 ;; esac',
    "pkexec": 'echo "pkexec $*" >>"$CALLS"',
    "notify-send": "echo 0",
    "osprey-policy": "exit 0",
    "mise": 'case "$1" in ls) case " $FAKE_MISE " in *" $3 "*) echo "$3 1.0" ;; esac ;; *) echo "mise $*" >>"$CALLS" ;; esac',
    "claude": "exit 0",
    "id": '[ "$1" = -u ] && { echo 1000; exit 0; }; exec /usr/bin/id "$@"',     # a normal account, even when run as root
}
for name, body in STUBS.items():
    with open(os.path.join(stubs, name), "w", newline="\n") as f:
        f.write("#!/bin/bash\n" + body + "\n")
    os.chmod(os.path.join(stubs, name), 0o755)

# The machine's own commands, minus the tools osprey-get takes as "installed" when it finds them
# (CI runners have docker, uv, az…), so the results don't depend on where the test runs.
HOST_TOOLS = {"docker", "uv", "az", "lazydocker", "codex", "gemini", "opencode", "whisper-ctranslate2", "nvcc",
              "nvidia-ctk", "rocminfo", "tailscale", "chezmoi", "starship", "zsh", "fish", "distrobox"}
hostbin = os.path.join(home, "hostbin")
os.makedirs(hostbin)
for d in ("/bin", "/usr/bin"):
    for name in os.listdir(d):
        if name not in HOST_TOOLS and not os.path.lexists(os.path.join(hostbin, name)):
            os.symlink(os.path.join(d, name), os.path.join(hostbin, name))


def get(*args, debs="", flatpaks="", mise=""):
    env = dict(os.environ, HOME=home, PATH=stubs + ":" + hostbin, CALLS=calls, FAKE_DEBS=debs,
               OSPREY_CATALOG=CATALOG, OSPREY_SETS=SETS,
               FAKE_FLATPAKS=flatpaks, FAKE_MISE=mise, DBUS_SESSION_BUS_ADDRESS="x")
    env.pop("XDG_CACHE_HOME", None)
    return subprocess.run(["bash", GET, *args], env=env, capture_output=True, text=True)


def called():
    try:
        with open(calls) as f:
            out = f.read()
    except FileNotFoundError:
        out = ""
    open(calls, "w").close()
    return out


# list: installed state from Flathub, Debian (every package of an entry) and mise.
r = get("list", "--json", flatpaks="com.visualstudio.code", debs="fzf ripgrep fd-find", mise="rust")
state = {i["id"]: i["installed"] for i in json.loads(r.stdout)}
assert len(state) == len(items), r.stderr
assert state["vscode"] and state["rust"] and not state["zed"] and not state["cli-tools"], state

# sets: names filled in for the screens that show them.
s = json.loads(get("sets", "--json").stdout)
assert [x["id"] for x in s] == [x["id"] for x in sets] and "Steam" in s[0]["names"], s[0]

# A web app needs Chromium first; tools from mise need mise.
assert get("plan", "web-gmail").stdout.split() == ["chromium", "web-gmail"]
assert get("plan", "rust").stdout.split() == ["rust"]          # mise (the stub) is there already
# Any tool from mise needs mise, kind needs Docker too, the Azure CLI comes with uv.
assert get("plan", "helm").stdout.split() == ["helm"]
assert get("plan", "kind").stdout.split() == ["docker", "kind"]
assert get("plan", "azure-cli").stdout.split() == ["uv", "azure-cli"]

# Your own web app: a launcher with the address quoted and the window class Chromium gives it.
r = get("webapp", "My Mail", "https://mail.example.com/inbox", debs="chromium")
assert r.returncode == 0 and r.stdout.strip() == "web-my-mail", (r.stdout, r.stderr)
launcher = os.path.join(home, ".local/share/applications/osprey-web-my-mail.desktop")
text = open(launcher).read()
assert 'Exec=chromium --ozone-platform-hint=auto --app="https://mail.example.com/inbox"' in text, text
assert "StartupWMClass=chrome-mail.example.com__inbox-Default" in text and "Name=My Mail" in text
for bad in ('https://x.com/"; rm -rf ~', "javascript:alert(1)", "https://x.com/$(id)", "https://x.com/a b"):
    r = get("webapp", "Bad", bad, debs="chromium")
    assert r.returncode == 2, bad
assert not os.path.exists(os.path.join(home, ".local/share/applications/osprey-web-bad.desktop"))

# Removing: a web app is just its launcher; an app from Flathub goes through the root helper.
called()
mine = [i for i in json.loads(get("list", "--json").stdout) if i.get("custom")]
assert [(i["id"], i["name"], i["detail"], i["installed"]) for i in mine] == [("web-my-mail", "My Mail", "https://mail.example.com/inbox", True)], mine
assert get("remove", "web-my-mail").returncode == 0 and not os.path.exists(launcher)
assert get("remove", "vlc", flatpaks="org.videolan.VLC").returncode == 0
assert "pkexec /usr/lib/osprey/osprey-get-root remove vlc" in called()
# …but not something another installed item needs (claude-code uses node).
r = get("remove", "node", mise="node")
assert r.returncode == 4 and "Claude Code" in r.stderr, (r.returncode, r.stderr)
assert get("remove", "no-such-thing").returncode == 2
# Removing mise is refused while a tool from it (here kubectl) is installed.
r = get("remove", "mise", mise="kubectl")
assert r.returncode == 4 and "kubectl" in r.stderr, (r.returncode, r.stderr)

# Installing a data-only entry: its system part through the root helper.
called()
assert get("install", "obs").returncode == 0
assert "pkexec /usr/lib/osprey/osprey-get-root obs" in called()
# A shell's root part makes it the login shell; removing it goes through the root helper too (back to bash).
assert get("install", "zsh").returncode == 0 and "osprey-get-root zsh" in called()
assert get("remove", "zsh", debs="zsh").returncode == 0 and "osprey-get-root remove zsh" in called()
print("osprey-get: all checks passed")
