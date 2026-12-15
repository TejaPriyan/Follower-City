-- prints what the Output window would show during a normal start (simulator)
-- Where am I? Works from any folder:  HERE = tools/lua,  ROOT = the project folder.
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local ROOT = HERE .. "/../.."
local SP = HERE .. "/.." -- the tools folder
local SCRIPTS = ROOT .. "/3-roblox-game/scripts"
local Shim = dofile(SP .. "/lua/shim.lua")
Shim.setQuiet(false)
Shim.newGame()
local main = Shim.buildMain(SCRIPTS)
local cfg = Shim.require(main.Config)
cfg.SupabaseUrl = "https://abcdefghijkl.supabase.co"
cfg.SupabasePublishableKey = "sb_publishable_TESTKEY0123456789"
local extra = arg[1]
if extra == "music" then cfg.MusicId = "1837879082" end
if extra == "fake" then cfg.FakeFollowers = 600 end
local rows = {}
for i = 1, 5 do
  rows[i] = string.format('{"id":%d,"display_name":"neighbor_%d","roblox_username":null,"roblox_user_id":null,"house_style":%d,"plot_number":%d,"created_at":"2026-03-05T08:00:00+00:00"}', i, i, (i - 1) % 6 + 1, i)
end
Shim.httpBackend = function(req)
  if req.Url:find("public_followers", 1, true) then
    return { Success = true, StatusCode = 200, StatusMessage = "ok", Headers = {}, Body = "[" .. table.concat(rows, ",") .. "]" }
  end
  return { Success = false, StatusCode = 404, StatusMessage = "x", Headers = {}, Body = '{"code":"PGRST205","message":"Could not find the table"}' }
end
Shim.runScript(main)
Shim.advance(120)
