import xml.etree.ElementTree as ET, os, re, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SRC = os.path.join(ROOT, "3-roblox-game", "scripts")
F = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "3-roblox-game", "FollowerCity-Phase4.rbxmx")

tree = ET.parse(F)  # raises if the XML is not well-formed
root = tree.getroot()
assert root.tag == "roblox" and root.get("version") == "4"
items = root.findall("Item")
assert len(items) == 1, "expected exactly one top-level item"
main = items[0]


def props(it):
    d = {}
    for p in it.find("Properties"):
        d[p.get("name")] = (p.tag, p.text)
    return d


refs = []


def walk(it):
    refs.append(it.get("referent"))
    for ch in it.findall("Item"):
        walk(ch)


walk(main)
assert len(refs) == 17 and len(set(refs)) == 17, "17 items with unique referents expected, got %d" % len(refs)
assert all(re.fullmatch(r"RBX[0-9A-F]{32}", r) for r in refs), "referents must look like RBX + 32 hex digits"

FILES = {"Main": "1-Main.lua", "Config": "2-Config.lua", "Util": "3-Util.lua", "SupabaseClient": "4-SupabaseClient.lua",
         "CityLayout": "5-CityLayout.lua", "HouseBuilder": "6-HouseBuilder.lua", "FollowerSync": "7-FollowerSync.lua",
         "HouseInteraction": "8-HouseInteraction.lua", "Characters": "9-Characters.lua", "PlayerHomes": "10-PlayerHomes.lua",
         "Districts": "11-Districts.lua", "CityClient": "12-CityClient.lua", "DayNight": "13-DayNight.lua",
         "FollowerBoard": "14-FollowerBoard.lua", "ClientSettings": "15-ClientSettings.lua", "StressTest": "16-StressTest.lua"}


def check_script(it, cls):
    p = props(it)
    name = p["Name"][1]
    assert it.get("class") == cls, f"{name}: class {it.get('class')} != {cls}"
    assert p["Source"][0] == "ProtectedString"
    disk = open(os.path.join(SRC, FILES[name]), encoding="utf-8").read()
    assert p["Source"][1] == disk, f"{name}: source differs from {FILES[name]}"
    if cls in ("Script", "LocalScript"):
        assert p["Disabled"] == ("bool", "false"), f"{name} must not be disabled"
    print(f"OK  {cls:<13} {name:<17} {len(disk):>6} chars  == {FILES[name]}")


# the top: Script "Main"
assert props(main)["Name"][1] == "Main"
check_script(main, "Script")

# inside Main: the fourteen modules (in this order), then the screen script
kids = main.findall("Item")
names = [props(k)["Name"][1] for k in kids]
expected = ["Config", "Util", "SupabaseClient", "CityLayout", "HouseBuilder", "FollowerSync",
            "HouseInteraction", "Characters", "PlayerHomes", "Districts", "DayNight", "FollowerBoard", "ClientSettings",
            "StressTest", "FollowerCityGui"]
assert names == expected, names
for k in kids[:-1]:
    check_script(k, "ModuleScript")
    assert k.findall("Item") == [], "a module must not have children"

# the ScreenGui with its LocalScript
gui = kids[-1]
gp = props(gui)
assert gui.get("class") == "ScreenGui"
assert gp["ResetOnSpawn"] == ("bool", "false"), "the gui must survive respawns"
assert gp["Enabled"] == ("bool", "true")
assert gp["ZIndexBehavior"] == ("token", "1"), "Sibling"
assert "Source" not in gp, "a ScreenGui has no script text"
gkids = gui.findall("Item")
assert len(gkids) == 1 and props(gkids[0])["Name"][1] == "CityClient"
check_script(gkids[0], "LocalScript")
assert gkids[0].findall("Item") == []

# every script is plain text a person can open: no tabs-vs-spaces surprises, no BOM, no carriage returns
for fn in FILES.values():
    raw = open(os.path.join(SRC, fn), "rb").read()
    assert not raw.startswith(b"\xef\xbb\xbf"), fn + " has a BOM"
    assert b"\r" not in raw, fn + " has carriage returns"

print("rbxmx is well-formed: 1 Script + 14 ModuleScripts + 1 ScreenGui + 1 LocalScript, sources identical to the numbered files")
