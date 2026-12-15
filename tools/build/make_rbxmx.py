import uuid, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SRC = os.path.join(ROOT, "3-roblox-game", "scripts")
OUT = os.path.join(ROOT, "3-roblox-game", "FollowerCity-Phase4.rbxmx")

MAIN = ("Main", "Script", "1-Main.lua")
MODULES = [
    ("Config", "2-Config.lua"),
    ("Util", "3-Util.lua"),
    ("SupabaseClient", "4-SupabaseClient.lua"),
    ("CityLayout", "5-CityLayout.lua"),
    ("HouseBuilder", "6-HouseBuilder.lua"),
    ("FollowerSync", "7-FollowerSync.lua"),
    ("HouseInteraction", "8-HouseInteraction.lua"),
    ("Characters", "9-Characters.lua"),
    ("PlayerHomes", "10-PlayerHomes.lua"),
    ("Districts", "11-Districts.lua"),
    ("DayNight", "13-DayNight.lua"),
    ("FollowerBoard", "14-FollowerBoard.lua"),
    ("ClientSettings", "15-ClientSettings.lua"),
    ("StressTest", "16-StressTest.lua"),
]
GUI_NAME = "FollowerCityGui"
CLIENT = ("CityClient", "LocalScript", "12-CityClient.lua")


def referent(name):
    return "RBX" + uuid.uuid5(uuid.NAMESPACE_URL, "follower-city/" + name).hex.upper()


def read(fn):
    with open(os.path.join(SRC, fn), "rb") as f:
        data = f.read()
    text = data.decode("utf-8")
    assert "]]>" not in text, fn + " contains ]]>"
    assert "\r" not in text, fn + " has carriage returns"
    return text


def item(cls, name, fn, extra_props, children, indent):
    """One <Item>. fn = the file whose text becomes the script's Source (None for things without a script)."""
    t = "\t" * indent
    out = [f'{t}<Item class="{cls}" referent="{referent(name)}">',
           f'{t}\t<Properties>']
    for line in extra_props:
        out.append(f'{t}\t\t{line}')
    out.append(f'{t}\t\t<string name="Name">{name}</string>')
    if fn:
        out.append(f'{t}\t\t<ProtectedString name="Source"><![CDATA[{read(fn)}]]></ProtectedString>')
    out.append(f'{t}\t</Properties>')
    out.extend(children)
    out.append(f'{t}</Item>')
    return "\n".join(out)


# the screen script: a ScreenGui (never thrown away on respawn) with the LocalScript inside it
client = item(CLIENT[1], CLIENT[0], CLIENT[2], ['<bool name="Disabled">false</bool>'], [], 3)
gui = item("ScreenGui", GUI_NAME, None,
           ['<bool name="Enabled">true</bool>',
            '<bool name="ResetOnSpawn">false</bool>',
            '<token name="ZIndexBehavior">1</token>'],
           [client], 2)

children = [item("ModuleScript", n, fn, [], [], 2) for n, fn in MODULES] + [gui]
main = item(MAIN[1], MAIN[0], MAIN[2], ['<bool name="Disabled">false</bool>'], children, 1)

xml = ('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
       'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">\n'
       '\t<Meta name="ExplicitAutoJoints">true</Meta>\n'
       '\t<External>null</External>\n'
       '\t<External>nil</External>\n'
       + main + '\n</roblox>\n')
with open(OUT, "w", encoding="utf-8", newline="\n") as f:
    f.write(xml)
print("wrote", OUT, len(xml), "bytes")
