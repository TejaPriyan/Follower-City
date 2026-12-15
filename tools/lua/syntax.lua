-- Where am I? Works from any folder:  HERE = tools/lua,  ROOT = the project folder.
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local ROOT = HERE .. "/../.."
local dir = arg[1] or (ROOT .. "/3-roblox-game/scripts")
local files = { "1-Main", "2-Config", "3-Util", "4-SupabaseClient", "5-CityLayout", "6-HouseBuilder", "7-FollowerSync",
  "8-HouseInteraction", "9-Characters", "10-PlayerHomes", "11-Districts", "12-CityClient", "13-DayNight", "14-FollowerBoard", "15-ClientSettings", "16-StressTest" }
local bad = 0
for _, f in ipairs(files) do
  local fn, err = loadfile(dir .. "/" .. f .. ".lua")
  if fn then print("OK   " .. f) else print("FAIL " .. f .. ": " .. tostring(err)); bad = bad + 1 end
end
print(_VERSION, bad == 0 and "all compile" or (bad .. " files failed"))
os.exit(bad == 0 and 0 or 1)
