#!/usr/bin/env python3
"""Offline checks for the Follower City Roblox game. No Roblox and no internet needed.

Run it from anywhere:
    python3 tools/check.py                 syntax check + ALL test sections
    python3 tools/check.py daynight        syntax check + one test section (names below)
    python3 tools/check.py --build         also rebuild FollowerCity-Phase4.rbxmx and verify it
    python3 tools/check.py --scripts DIR   check another copy of the scripts folder

It needs a Lua 5.3 interpreter: `texlua` (part of TeX Live), `lua5.3`, `lua53` or `lua`.
To force one:   LUA=/usr/bin/lua5.3 python3 tools/check.py

Test section names:
    layout config main changes noversion errors grow junk big night geometry headers
    samepoll fuzz avatars avatars2 interact homes districts client idle daynight board
    music perf privacy

Exit code 0 means everything passed. The suite takes about 10 seconds.
"""
import os
import re
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
SECTIONS = ("layout config main changes noversion errors grow junk big night geometry headers "
            "samepoll fuzz avatars avatars2 interact homes districts client idle daynight board "
            "music perf privacy").split()


def find_lua():
    forced = os.environ.get("LUA")
    if forced:
        return forced
    for name in ("texlua", "lua5.3", "lua53", "lua"):
        found = shutil.which(name)
        if found:
            return found
    return None


def run(cmd, title):
    print("\n$ " + " ".join(cmd))
    result = subprocess.run(cmd, capture_output=True, text=True)
    out = (result.stdout or "") + (result.stderr or "")
    print(out.rstrip())
    if result.returncode != 0:
        print("\nFAILED: " + title + " (exit code %d)" % result.returncode)
    return result.returncode == 0, out


def main(argv):
    args = list(argv)
    build = "--build" in args
    if build:
        args.remove("--build")
    scripts = os.path.join(ROOT, "3-roblox-game", "scripts")
    if "--scripts" in args:
        i = args.index("--scripts")
        scripts = os.path.abspath(args[i + 1])
        del args[i:i + 2]
    section = args[0] if args else None
    if section and section not in SECTIONS:
        print("Unknown test section '%s'. Choose one of: %s" % (section, " ".join(SECTIONS)))
        return 2

    lua = find_lua()
    if not lua:
        print("No Lua interpreter found. Install Lua 5.3 (or TeX Live, which has `texlua`), or set LUA=/path/to/lua.")
        return 2

    ok_all = True
    ok, out = run([lua, os.path.join(HERE, "lua", "syntax.lua"), scripts], "syntax check")
    ok_all = ok_all and ok
    version = re.search(r"(Lua \d\.\d)", out)
    if version and version.group(1) != "Lua 5.3":
        print("Note: the tests were written and run with Lua 5.3; %s is untested." % version.group(1))

    cmd = [lua, os.path.join(HERE, "lua", "tests.lua"), scripts]
    if section:
        cmd.append(section)
    ok, out = run(cmd, "tests")
    ok_all = ok_all and ok
    summary = re.search(r"(\d+) checks passed, (\d+) failed", out)
    if not summary:
        ok_all = False

    if not section:
        ok, _ = run([sys.executable, os.path.join(HERE, "check_consistency.py")], "cross-file consistency checks")
        ok_all = ok_all and ok

    if build:
        ok, _ = run([sys.executable, os.path.join(HERE, "build", "make_rbxmx.py")], "building the .rbxmx")
        ok_all = ok_all and ok
        if ok:
            ok, _ = run([sys.executable, os.path.join(HERE, "build", "verify_rbxmx.py")], "verifying the .rbxmx")
            ok_all = ok_all and ok

    print("\n" + ("ALL GOOD" if ok_all else "SOMETHING FAILED (see above)"))
    return 0 if ok_all else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
