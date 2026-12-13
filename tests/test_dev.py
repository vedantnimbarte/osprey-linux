# Run: python3 tests/test_dev.py   (osprey-dev cert: which names a certificate covers, and where it goes; stub mkcert)
import os
import subprocess
import tempfile

DEV = os.path.join(os.path.dirname(__file__), "../config/includes.chroot/usr/bin/osprey-dev")
home = tempfile.mkdtemp()
stubs = os.path.join(home, "stubs")
os.makedirs(stubs)
# mkcert: -CAROOT prints a folder with a CA in it; otherwise writes -cert-file/-key-file and logs the names.
with open(os.path.join(stubs, "mkcert"), "w", newline="\n") as f:
    f.write("""#!/bin/bash
[ "$1" = -CAROOT ] && { echo "$HOME/ca"; exit 0; }
echo "$5 $6 $7" >> "$HOME/made"; echo cert > "$2"; echo key > "$4"
""")
os.chmod(os.path.join(stubs, "mkcert"), 0o755)
os.makedirs(os.path.join(home, "ca"))
open(os.path.join(home, "ca/rootCA.pem"), "w").close()
# trusted() looks for the system copy of the CA: point it at a test file by naming this account's copy.
user = subprocess.run(["id", "-un"], capture_output=True, text=True).stdout.strip()
script = open(DEV, encoding="utf-8").read().replace("/usr/local/share/ca-certificates", os.path.join(home, "sys"))
os.makedirs(os.path.join(home, "sys"))
open(os.path.join(home, "sys/osprey-dev-%s.crt" % user), "w").close()
dev = os.path.join(home, "osprey-dev")
open(dev, "w", newline="\n").write(script)


def run(*args):
    env = dict(os.environ, HOME=home, PATH=stubs + ":/usr/bin:/bin")
    env.pop("XDG_DATA_HOME", None)
    return subprocess.run(["bash", dev, *args], env=env, capture_output=True, text=True)


certs = os.path.join(home, ".local/share/osprey/certs")
r = run("cert", "MyApp", "api.osprey", "localhost")
assert r.returncode == 0, r.stderr
assert r.stdout.split() == [f"{certs}/myapp.osprey.pem", f"{certs}/myapp.osprey-key.pem",
                            f"{certs}/api.osprey.pem", f"{certs}/api.osprey-key.pem",
                            f"{certs}/localhost.pem", f"{certs}/localhost-key.pem"], r.stdout
made = open(os.path.join(home, "made")).read().split("\n")
assert made[:3] == ["myapp.osprey *.myapp.osprey ", "api.osprey *.api.osprey ", "localhost 127.0.0.1 ::1"], made

r = run("cert", "myapp")     # already there: printed, not made again
assert r.returncode == 0 and len(open(os.path.join(home, "made")).read().splitlines()) == 3, r.stderr

for bad in ["../x", "-x", "a b", "x.", "*"]:
    assert run("cert", bad).returncode != 0, bad
assert run("cert").returncode == 2
print("osprey-dev: all checks passed")
