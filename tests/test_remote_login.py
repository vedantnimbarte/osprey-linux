# Run: python3 tests/test_remote_login.py   (Remote Login's sshd drop-in: who may sign in, and how)
import os
import shutil
import subprocess
import tempfile

ROOT = os.path.join(os.path.dirname(__file__), "../config/includes.chroot/etc")
DROPIN = os.path.join(ROOT, "ssh/sshd_config.d/osprey.conf")
UNIT = os.path.join(ROOT, "systemd/system/ssh.service.d/osprey.conf")

lines = [l.split() for l in open(DROPIN) if l.strip() and not l.startswith("#")]
want = {"permitrootlogin": "no", "permitemptypasswords": "no", "denyusers": "guest", "kbdinteractiveauthentication": "no"}
assert {l[0].lower(): l[1] for l in lines} == want, lines
assert "ConditionPathExists=/etc/osprey/remote-login" in open(UNIT).read().splitlines()

sshd = shutil.which("sshd") or ("/usr/sbin/sshd" if os.path.exists("/usr/sbin/sshd") else None)
if sshd:
    # As on Debian: sshd_config includes the drop-ins first, then sets its own (looser) values, which lose.
    with tempfile.TemporaryDirectory() as d:
        key = os.path.join(d, "key")
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-f", key], check=True)
        conf = os.path.join(d, "sshd_config")
        with open(conf, "w") as f:
            f.write(f"Include {os.path.abspath(DROPIN)}\nKbdInteractiveAuthentication yes\nPermitRootLogin yes\n"
                    "PermitEmptyPasswords yes\nUsePAM yes\n")
        out = subprocess.run([sshd, "-T", "-f", conf, "-h", key], capture_output=True, text=True, check=True).stdout
        eff = dict(l.split(" ", 1) for l in out.splitlines() if " " in l)
        for k, v in want.items():
            assert eff.get(k) == v, (k, eff.get(k))
        assert eff.get("passwordauthentication") == "yes", "passwords work out of the box"
else:
    print("(sshd not installed: effective config not checked)")
print("remote login: all checks passed")
