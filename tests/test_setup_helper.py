"""Checks setup-helper's account checks: names, passwords, the separate administrator account.
Run: python3 tests/test_setup_helper.py"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
h = {"__name__": "setup_helper"}
exec(open(os.path.join(HERE, "../config/includes.chroot/usr/lib/osprey/setup-helper"), encoding="utf-8").read(), h)

# A pretend system: these accounts/groups exist; no catalog, any time zone file is "missing" except UTC.
taken = {"root", "_greetd", "admin", "sudo"}
h["user_exists"] = lambda n: n in taken
h["group_exists"] = lambda n: n in taken
h["catalog_ids"] = lambda: set()
secure = [False]
h["secure_edition"] = lambda: secure[0]
real_isfile = os.path.isfile
h["os"].path.isfile = lambda p: p == "/usr/share/zoneinfo/UTC" or real_isfile(p)


def err(req):
    try:
        h["validate"](req)
    except ValueError as e:
        return str(e)
    return None


def req(name="ada", pw="secret", admin=None, full="Ada Lovelace"):
    return {"user": {"name": name, "fullName": full, "password": pw}, "admin": admin, "timezone": "UTC"}


assert err(req()) is None
assert err(req(name="Ada")) == "invalid account name"
assert err(req(name="admin")) == "that account name is taken"
assert err(req(name="sudo")) == "that account name is taken"
assert err(req(pw="")) == "a password is required"
assert err(req(pw="a\nroot:x")) == "that password can't be used"
assert err(req(full="A" * 65)) == "the full name is too long"
assert err(req(full="Ada, L")) and err(req(full="Ada\x07"))

# Separate administrator: 8+ characters, not the person's password; required in the Secure edition.
assert err(req(admin={"password": "longenough"})) is None
assert "at least 8" in err(req(admin={"password": "short"}))
assert err(req(admin={"password": "samesame1"}, pw="samesame1")) == "use a different password for the administrator"
assert err(req(admin="x")) and err(req(admin={}))
secure[0] = True
assert "Secure edition" in err(req())
assert err(req(admin={"password": "longenough"})) is None
secure[0] = False

# Its name: admin, or the next free one.
assert h["admin_name"]("ada") == "admin2"
taken.discard("admin")
assert h["admin_name"]("ada") == "admin" and h["admin_name"]("admin") == "admin2"

# Git name and email (optional), an SSH key only when asked with true.
assert h["validate"](req())[-1] == {"name": "", "email": "", "sshKey": False}
assert h["validate"](dict(req(), git={"name": " Ada L ", "email": "ada@example.com", "sshKey": True}))[-1] == \
    {"name": "Ada L", "email": "ada@example.com", "sshKey": True}
assert h["validate"](dict(req(), git={"sshKey": "yes"}))[-1]["sshKey"] is False
for bad in [{"email": "not an email"}, {"email": "a@b\n[core]"}, {"name": "Ada\nx"}, {"name": 5}, {"name": "A" * 101}]:
    assert err(dict(req(), git=bad)) == "that Git name or email can't be used", bad
print("ok")
