# Run: python3 tests/test_git_credential.py   (git-credential-keyring, against a fake secret-tool)
import json
import os
import subprocess
import sys
import tempfile

TOOL = os.path.join(os.path.dirname(__file__), "../config/includes.chroot/usr/lib/osprey/git-credential-keyring")

# A keyring in a JSON file: items are [attributes, secret]; an item matches when it has every attribute asked.
FAKE = r'''
import json, os, sys
db = os.environ["KEYRING"]
items = json.load(open(db)) if os.path.exists(db) else []
cmd, args = sys.argv[1], sys.argv[2:]
if cmd == "store":
    args = args[2:]                                      # --label LABEL
if cmd == "search":
    args = [a for a in args if a != "--unlock"]
want = dict(zip(args[::2], args[1::2]))
hits = [i for i in items if all(i[0].get(k) == v for k, v in want.items())]
if cmd == "store":
    items = [i for i in items if i[0] != want] + [[want, sys.stdin.read()]]
elif cmd == "lookup" and hits:
    sys.stdout.write(hits[0][1])
elif cmd == "search" and hits:
    print("[/org/freedesktop/secrets/collection/login/1]\nlabel = x\nsecret = " + hits[0][1])
    for k, v in hits[0][0].items():
        print(f"attribute.{k} = {v}")
elif cmd == "clear":
    items = [i for i in items if i not in hits]
json.dump(items, open(db, "w"))
sys.exit(0 if hits or cmd in ("store", "clear") else 1)
'''

with tempfile.TemporaryDirectory() as d:
    with open(os.path.join(d, "secret-tool"), "w") as f:
        f.write(f"#!/bin/sh\nexec {sys.executable} {os.path.join(d, 'fake.py')} \"$@\"\n")
    with open(os.path.join(d, "fake.py"), "w") as f:
        f.write(FAKE)
    os.chmod(os.path.join(d, "secret-tool"), 0o755)
    env = dict(os.environ, KEYRING=os.path.join(d, "keyring.json"), PATH=d + os.pathsep + os.environ["PATH"])

    def git(action, **cred):
        text = "".join(f"{k}={v}\n" for k, v in cred.items()) + "\n"
        r = subprocess.run(["sh", TOOL, action], input=text, capture_output=True, text=True, env=env)
        assert r.returncode == 0, r.stderr
        return r.stdout

    assert git("get", protocol="https", host="example.com") == "", "nothing saved yet"
    git("store", protocol="https", host="example.com:8443", username="ada", password="p=ss word=")
    saved = json.load(open(env["KEYRING"]))
    assert saved == [[{"protocol": "https", "server": "example.com", "port": "8443", "user": "ada"}, "p=ss word="]], saved
    assert git("get", protocol="https", host="example.com:8443") == "username=ada\npassword=p=ss word=\n", "the user name comes from the keyring"
    assert git("get", protocol="https", host="example.com:8443", username="bob") == ""
    git("store", protocol="https", host="[::1]:3000", path="org/repo.git", username="ada", password="x")
    assert git("get", protocol="https", host="[::1]:3000", path="org/repo.git") == "username=ada\npassword=x\n"
    assert json.load(open(env["KEYRING"]))[1][0]["server"] == "[::1]"
    git("erase", protocol="https", host="example.com:8443", username="ada")
    assert git("get", protocol="https", host="example.com:8443") == ""
    assert len(json.load(open(env["KEYRING"]))) == 1, "erase leaves the other server's password"
print("git-credential-keyring: all checks passed")
