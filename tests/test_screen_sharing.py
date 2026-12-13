# Run: python3 tests/test_screen_sharing.py   (the wayvnc config osprey-screen-sharing writes for Screen Sharing)
import os
import shutil
import stat
import subprocess
import tempfile

TOOL = os.path.join(os.path.dirname(__file__), "../config/includes.chroot/usr/bin/osprey-screen-sharing")

with tempfile.TemporaryDirectory() as home:
    bin_dir = os.path.join(home, "bin")
    os.mkdir(bin_dir)
    with open(os.path.join(bin_dir, "systemctl"), "w") as f:   # no user manager here
        f.write("#!/bin/sh\nexit 0\n")
    os.chmod(os.path.join(bin_dir, "systemctl"), 0o755)
    env = dict(os.environ, HOME=home, XDG_CONFIG_HOME=os.path.join(home, ".config"),
               PATH=bin_dir + os.pathsep + os.environ["PATH"])

    def run(*args, stdin=""):
        return subprocess.run(["bash", TOOL, *args], input=stdin, capture_output=True, text=True, env=env)

    conf = os.path.join(home, ".config", "wayvnc", "config")
    key = os.path.join(home, ".config", "wayvnc", "rsa_key.pem")
    assert run("on").returncode != 0, "no password yet: can't turn on"
    for bad in ["short", " leading space", "trailing space "]:
        r = run("password", stdin=bad + "\n")
        assert r.returncode != 0 and not os.path.exists(conf), bad

    pw = "pa$$ w0rd=`x`"
    r = run("password", stdin=pw + "\n")
    if shutil.which("openssl"):
        assert r.returncode == 0, r.stderr
        assert open(key).read().startswith("-----BEGIN RSA PRIVATE KEY-----"), "wayvnc reads only PKCS#1"
        first = open(key).read()
        assert run("password", stdin="another one\n").returncode == 0
        assert open(key).read() == first, "the key is made once"
        lines = open(conf).read().splitlines()
        assert "password=another one" in lines and "enable_auth=true" in lines and "port=5900" in lines, lines
        assert "address=0.0.0.0" in lines and f"rsa_private_key_file={key}" in lines, lines
        if os.name == "posix":
            assert stat.S_IMODE(os.stat(conf).st_mode) == 0o600, oct(os.stat(conf).st_mode)
            assert stat.S_IMODE(os.stat(key).st_mode) == 0o600
        assert run("password", stdin=pw + "\n").returncode == 0
        assert f"password={pw}" in open(conf).read().splitlines(), "no shell expansion of the password"
        assert run("status").stdout.splitlines()[1] == "password"
    else:
        print("(openssl not installed: key and config not checked)")
print("screen sharing: all checks passed")
