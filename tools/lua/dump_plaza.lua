-- Builds the city three ways and writes the town square, the big board and the houses around it as JSON for the renderer.
-- usage: texlua lua/dump_plaza.lua
-- Where am I? Works from any folder:  HERE = tools/lua,  ROOT = the project folder.
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local ROOT = HERE .. "/../.."
local SP = HERE .. "/.." -- the tools folder
local SCRIPTS = ROOT .. "/3-roblox-game/scripts"
local Shim = dofile(SP .. "/lua/shim.lua")
Shim.setQuiet(true)

local function num(v) return string.format("%.4f", v) end
local function jstr(s) return '"' .. tostring(s):gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"' end
local function color255(c) return string.format("[%.0f,%.0f,%.0f]", c.R * 255, c.G * 255, c.B * 255) end

-- the content of one SurfaceGui: text labels and plain rectangles, in canvas fractions
local function guiItems(node, ox, oy, ow, oh, out)
  for _, ch in ipairs(node._children) do
    local pp, ss = ch._props.Position, ch._props.Size
    if pp and ss then
      local x, y = ox + pp.X.Scale * ow, oy + pp.Y.Scale * oh
      local w, h = ss.X.Scale * ow, ss.Y.Scale * oh
      if ch._class == "TextLabel" then
        out[#out + 1] = string.format('{"t":"text","text":%s,"x":%s,"y":%s,"w":%s,"h":%s,"c":%s,"font":%s}',
          jstr(ch._props.Text), num(x), num(y), num(w), num(h), color255(ch._props.TextColor3), jstr(ch._props.Font and ch._props.Font.Name or "Gotham"))
      elseif ch._class == "Frame" then
        local round = ch:FindFirstChildOfClass("UICorner") ~= nil
        local transparency = ch._props.BackgroundTransparency or 0
        if transparency < 1 then
          out[#out + 1] = string.format('{"t":"rect","x":%s,"y":%s,"w":%s,"h":%s,"c":%s,"round":%s}',
            num(x), num(y), num(w), num(h), color255(ch._props.BackgroundColor3), tostring(round))
        end
        local stroke = ch:FindFirstChildOfClass("UIStroke")
        if stroke then
          out[#out + 1] = string.format('{"t":"stroke","x":%s,"y":%s,"w":%s,"h":%s,"c":%s,"thick":%s}',
            num(x), num(y), num(w), num(h), color255(stroke._props.Color), num(stroke._props.Thickness or 1))
        end
        guiItems(ch, x, y, w, h, out)
      end
    end
  end
end

local function dumpPart(p)
  local pos = p.CFrame.Position
  local M = p.CFrame.m
  local s = p.Size
  local c = p.Color
  local shape = p._props.Shape and p._props.Shape.Name or "Block"
  local mat = p._props.Material and p._props.Material.Name or "Plastic"
  local t = p._props.Transparency or 0
  local guis = {}
  for _, g in ipairs(p._children) do
    if g._class == "SurfaceGui" then
      local face = g._props.Face.Name
      if face == "Front" or face == "Back" then
        local items = {}
        guiItems(g, 0, 0, 1, 1, items)
        guis[#guis + 1] = string.format('{"face":%s,"cw":%d,"ch":%d,"items":[%s]}', jstr(face), g._props.CanvasSize.X, g._props.CanvasSize.Y, table.concat(items, ","))
      end
    end
  end
  local rot = {}
  for i = 1, 3 do for j = 1, 3 do rot[#rot + 1] = num(M[i][j]) end end
  return string.format('{"n":%s,"shape":%s,"mat":%s,"t":%s,"s":[%s,%s,%s],"p":[%s,%s,%s],"m":[%s],"c":[%.0f,%.0f,%.0f],"guis":[%s]}',
    jstr(p.Name), jstr(shape), jstr(mat), num(t), num(s.X), num(s.Y), num(s.Z), num(pos.X), num(pos.Y), num(pos.Z),
    table.concat(rot, ","), c.R * 255, c.G * 255, c.B * 255, table.concat(guis, ","))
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

local SCENES = {
  { name = "small", night = false, real = 43, pretend = 0 },
  { name = "mid", night = true, real = 43, pretend = 705 },
  { name = "full", night = false, real = 43, pretend = 1234 },
  { name = "mid-day", night = false, real = 43, pretend = 705 },
  { name = "small-night", night = true, real = 43, pretend = 0 },
}

local out = {}
for _, scene in ipairs(SCENES) do
  Shim.newGame()
  local ws = game:GetService("Workspace")
  local main = Shim.buildMain(SCRIPTS)
  local cfg = Shim.require(main.Config)
  cfg.SupabaseUrl = "https://abcdefghijkl.supabase.co"
  cfg.SupabasePublishableKey = "sb_publishable_TESTKEY0123456789"
  cfg.PretendFollowerCount = scene.pretend
  cfg.ShowCharacters = false
  cfg.DayCycle = false
  cfg.StartHour = scene.night and 22 or 12
  local rows = {}
  for i = 1, scene.real do
    rows[i] = string.format('{"id":%d,"display_name":"neighbor_%d","roblox_username":null,"roblox_user_id":null,"house_style":%d,"plot_number":%d,"created_at":"2026-03-05T08:00:00+00:00"}', i, i, (i - 1) % 6 + 1, i)
  end
  Shim.httpBackend = function(req)
    if req.Url:find("public_followers", 1, true) then
      return { Success = true, StatusCode = 200, StatusMessage = "ok", Headers = {}, Body = "[" .. table.concat(rows, ",") .. "]" }
    end
    return { Success = false, StatusCode = 404, StatusMessage = "x", Headers = {}, Body = '{"code":"PGRST205","message":"Could not find the table"}' }
  end
  Shim.runScript(main)
  Shim.advance(90)
  game:GetService("Lighting").ClockTime = scene.night and 22 or 12
  Shim.advance(30)
  local near = function(p)
    local q = p.Position
    return math.abs(q.X) < 170 and math.abs(q.Z) < 170
  end
  local parts = {}
  for _, it in ipairs(dumpTree(ws.FollowerCity, near)) do parts[#parts + 1] = it end
  local board = ws.FollowerCity:FindFirstChild("FollowerBoard")
  local face = board and board.BoardScreen:FindFirstChild("BoardTextFront")
  local texts = {}
  if face then
    for _, ch in ipairs(face._children) do if ch._class == "TextLabel" then texts[#texts + 1] = ch.Name .. "=" .. ch._props.Text end end
  end
  io.write(string.format("%s: %d parts near the square; board says: %s\n", scene.name, #parts, table.concat(texts, " | ")))
  out[#out + 1] = string.format('{"name":%s,"night":%s,"parts":[%s]}', jstr(scene.name), tostring(scene.night), table.concat(parts, ","))
end
local f = assert(io.open(SP .. "/render/plaza.json", "w"))
f:write('{"scenes":[' .. table.concat(out, ",") .. ']}')
f:close()
io.write("wrote ", #out, " scenes\n")
