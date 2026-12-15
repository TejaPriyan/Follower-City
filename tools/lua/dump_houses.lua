-- Builds one house of every style on plot 1 and writes the parts (in the plot's own coordinates) as JSON.
-- Where am I? Works from any folder:  HERE = tools/lua,  ROOT = the project folder.
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local ROOT = HERE .. "/../.."
local SP = HERE .. "/.." -- the tools folder
local SCRIPTS = ROOT .. "/3-roblox-game/scripts"
local PLOT = tonumber(arg[1]) or 1
local Shim = dofile(SP .. "/lua/shim.lua")
Shim.setQuiet(true)
Shim.newGame()
local main = Shim.buildMain(SCRIPTS)
local CL = Shim.require(main.CityLayout)
local HB = Shim.require(main.HouseBuilder)
CL.init()
local plot = CL.plotInfo(PLOT)
local R = plot.root.m          -- columns: right, up, back
local o = plot.root.Position

local function num(v) return string.format("%.4f", v) end
local function jstr(s) return '"' .. tostring(s):gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"' end

local function localPos(p)
  local d = p - o
  return { d.X * R[1][1] + d.Y * R[2][1] + d.Z * R[3][1],
           d.X * R[1][2] + d.Y * R[2][2] + d.Z * R[3][2],
           d.X * R[1][3] + d.Y * R[2][3] + d.Z * R[3][3] }
end
-- local rotation = R^T * M
local function localRot(M)
  local out = {}
  for i = 1, 3 do for j = 1, 3 do
    out[#out + 1] = R[1][i] * M[1][j] + R[2][i] * M[2][j] + R[3][i] * M[3][j]
  end end
  return out
end

local function dumpPart(p)
  local pos = localPos(p.CFrame.Position)
  local rot = localRot(p.CFrame.m)
  local s = p.Size
  local c = p.Color
  local shape = p._props.Shape and p._props.Shape.Name or "Block"
  local mat = p._props.Material and p._props.Material.Name or "Plastic"
  local t = p._props.Transparency or 0
  local sign = "null"
  local gui = p:FindFirstChild("SignText")
  if gui then
    local labels = {}
    for _, ch in ipairs(gui._children) do
      if ch._class == "TextLabel" then
        local pp, ss, col = ch._props.Position, ch._props.Size, ch._props.TextColor3
        labels[#labels + 1] = string.format('{"text":%s,"x":%s,"y":%s,"w":%s,"h":%s,"c":[%.0f,%.0f,%.0f]}', jstr(ch._props.Text), num(pp.X.Scale), num(pp.Y.Scale), num(ss.X.Scale), num(ss.Y.Scale), col.R * 255, col.G * 255, col.B * 255)
      end
    end
    sign = string.format('{"face":%s,"cw":%d,"ch":%d,"labels":[%s]}', jstr(gui._props.Face.Name), gui._props.CanvasSize.X, gui._props.CanvasSize.Y, table.concat(labels, ","))
  end
  local rotStr = {}
  for i = 1, 9 do rotStr[i] = num(rot[i]) end
  return string.format('{"n":%s,"shape":%s,"mat":%s,"t":%s,"s":[%s,%s,%s],"p":[%s,%s,%s],"m":[%s],"c":[%.0f,%.0f,%.0f],"sign":%s}',
    jstr(p.Name), jstr(shape), jstr(mat), num(t), num(s.X), num(s.Y), num(s.Z), num(pos[1]), num(pos[2]), num(pos[3]),
    table.concat(rotStr, ","), c.R * 255, c.G * 255, c.B * 255, sign)
end

local function dumpModel(model)
  local items = {}
  Shim.walk(model, function(p) if p._class == "Part" or p._class == "SpawnLocation" then items[#items + 1] = dumpPart(p) end end)
  return "[" .. table.concat(items, ",") .. "]"
end

local out = {}
local ws = game:GetService("Workspace")
local padModel = ws.FollowerCity.Plots:FindFirstChild("Plot_" .. PLOT)
local padJson = dumpModel(padModel)
for _, night in ipairs({ false, true }) do
  for style = 1, 6 do
    local model = HB.build({ id = 41 + style, display_name = "your_name_" .. style, house_style = style, created_at = "2026-01-05T00:00:00+00:00" }, plot)
    model.Parent = ws.FollowerCity.Houses
    HB.setNight(night)
    Shim.advance(60) -- lets the batching finish
    out[#out + 1] = string.format('{"style":%d,"name":%s,"night":%s,"parts":%s}', style, jstr(HB.STYLE_NAMES[style]), tostring(night), dumpModel(model))
    model:Destroy()
  end
end
local f = assert(io.open(SP .. "/render/houses.json", "w"))
f:write('{"pad":' .. padJson .. ',"houses":[' .. table.concat(out, ",") .. ']}')
f:close()
io.write("wrote ", #out, " houses\n")
