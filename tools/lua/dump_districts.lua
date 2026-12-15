-- Builds the three districts (and some houses at the city edge for context) and writes every part as JSON for the renderer.
-- Where am I? Works from any folder:  HERE = tools/lua,  ROOT = the project folder.
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local ROOT = HERE .. "/../.."
local SP = HERE .. "/.." -- the tools folder
local SCRIPTS = ROOT .. "/3-roblox-game/scripts"
local Shim = dofile(SP .. "/lua/shim.lua")
Shim.setQuiet(true)

local function num(v) return string.format("%.4f", v) end
local function jstr(s) return '"' .. tostring(s):gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"' end

local function dumpPart(p)
  local pos = p.CFrame.Position
  local M = p.CFrame.m
  local s = p.Size
  local c = p.Color
  local shape = p._props.Shape and p._props.Shape.Name or "Block"
  local mat = p._props.Material and p._props.Material.Name or "Plastic"
  local t = p._props.Transparency or 0
  local sign = "null"
  local gui = p:FindFirstChild("SignText")
  if gui and (gui._props.Face.Name == "Front" or gui._props.Face.Name == "Back") then
    local labels = {}
    for _, ch in ipairs(gui._children) do
      if ch._class == "TextLabel" then
        local pp, ss, col = ch._props.Position, ch._props.Size, ch._props.TextColor3
        labels[#labels + 1] = string.format('{"text":%s,"x":%s,"y":%s,"w":%s,"h":%s,"c":[%.0f,%.0f,%.0f]}', jstr(ch._props.Text), num(pp.X.Scale), num(pp.Y.Scale), num(ss.X.Scale), num(ss.Y.Scale), col.R * 255, col.G * 255, col.B * 255)
      end
    end
    sign = string.format('{"face":%s,"cw":%d,"ch":%d,"labels":[%s]}', jstr(gui._props.Face.Name), gui._props.CanvasSize.X, gui._props.CanvasSize.Y, table.concat(labels, ","))
  end
  local rot = {}
  for i = 1, 3 do for j = 1, 3 do rot[#rot + 1] = num(M[i][j]) end end
  return string.format('{"n":%s,"shape":%s,"mat":%s,"t":%s,"s":[%s,%s,%s],"p":[%s,%s,%s],"m":[%s],"c":[%.0f,%.0f,%.0f],"sign":%s}',
    jstr(p.Name), jstr(shape), jstr(mat), num(t), num(s.X), num(s.Y), num(s.Z), num(pos.X), num(pos.Y), num(pos.Z),
    table.concat(rot, ","), c.R * 255, c.G * 255, c.B * 255, sign)
end

local function dumpTree(root, filter)
  local items = {}
  local function visit(p)
    if (p._class == "Part" or p._class == "SpawnLocation" or p._class == "WedgePart") and (not filter or filter(p)) then items[#items + 1] = dumpPart(p) end
  end
  visit(root)
  Shim.walk(root, visit)
  return items
end

local out = {}
for _, night in ipairs({ false, true }) do
  Shim.newGame()
  local ws = game:GetService("Workspace")
  local main = Shim.buildMain(SCRIPTS)
  local cfg = Shim.require(main.Config)
  cfg.SupabaseUrl = "https://abcdefghijkl.supabase.co"
  cfg.SupabasePublishableKey = "sb_publishable_TESTKEY0123456789"
  cfg.PretendFollowerCount = 1000
  cfg.ShowCharacters = false
  -- 100 real followers so the edge of the city has houses
  local rows = {}
  for i = 1, 100 do rows[i] = string.format('{"id":%d,"display_name":"neighbor_%d","roblox_username":null,"roblox_user_id":null,"house_style":%d,"plot_number":%d,"created_at":"2026-03-05T08:00:00+00:00"}', i, i, (i - 1) % 6 + 1, i) end
  Shim.httpBackend = function(req)
    if req.Url:find("public_followers", 1, true) then
      return { Success = true, StatusCode = 200, StatusMessage = "ok", Headers = {}, Body = "[" .. table.concat(rows, ",") .. "]" }
    end
    return { Success = false, StatusCode = 404, StatusMessage = "x", Headers = {}, Body = '{"code":"PGRST205","message":"Could not find the table"}' }
  end
  Shim.runScript(main)
  Shim.advance(60)
  local HB = Shim.require(main.HouseBuilder)
  local D = Shim.require(main.Districts)
  local CL = Shim.require(main.CityLayout)
  -- night comes the way it does in the real game: the clock moves and the watcher thread switches the lamps and windows
  game:GetService("Lighting").ClockTime = night and 22 or 12
  Shim.advance(30)
  local half = CL.getHalfSize()
  local built = D.getBuilt()
  local dirs = { Beach = { 0, 0, 1 }, Hill = { 1, 0, 0 }, Park = { 0, 0, -1 } }
  for _, name in ipairs({ "Beach", "Hill", "Park" }) do
    local state = built[name]
    local a = state.anchor
    local d = dirs[name]
    local ax, az = d[1] * half, d[3] * half
    local anchorM = {}
    for i = 1, 3 do for j = 1, 3 do anchorM[#anchorM + 1] = num(a.m[i][j]) end end
    local near = function(p)
      local q = p.Position
      return math.abs(q.X - ax) < 150 and math.abs(q.Z - az) < 150
    end
    local parts = dumpTree(state.model)
    local context = {}
    for _, f in ipairs({ "Ground", "Plots", "Houses" }) do
      for _, it in ipairs(dumpTree(ws.FollowerCity[f], near)) do context[#context + 1] = it end
    end
    local sp = {}
    out[#out + 1] = string.format('{"name":%s,"night":%s,"half":%s,"anchor":{"p":[%s,%s,%s],"m":[%s]},"parts":[%s],"context":[%s]}',
      jstr(name), tostring(night), num(half), num(a.Position.X), num(a.Position.Y), num(a.Position.Z), table.concat(anchorM, ","),
      table.concat(parts, ","), table.concat(context, ","))
  end
end
local f = assert(io.open(SP .. "/render/districts.json", "w"))
f:write('{"districts":[' .. table.concat(out, ",") .. ']}')
f:close()
io.write("wrote ", #out, " district scenes\n")
