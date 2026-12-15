-- Counts what the game builds: parts and instances per house style, per empty plot, and in the roads and ground.
-- Where am I? Works from any folder:  HERE = tools/lua,  ROOT = the project folder.
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local ROOT = HERE .. "/../.."
local SP = HERE .. "/.." -- the tools folder
local SCRIPTS = arg and arg[1] or (ROOT .. "/3-roblox-game/scripts")
local Shim = dofile(SP .. "/lua/shim.lua")
Shim.setQuiet(true)
Shim.newGame()
local ws = game:GetService("Workspace")
local main = Shim.buildMain(SCRIPTS)
local cfg = Shim.require(main.Config)
cfg.SupabaseUrl = "https://abcdefghijkl.supabase.co"
cfg.SupabasePublishableKey = "sb_publishable_TESTKEY0123456789"
cfg.ShowCharacters = false

local rows = {}
for i = 1, 12 do
  rows[i] = string.format('{"id":%d,"display_name":"neighbor_%d","roblox_username":null,"roblox_user_id":null,"house_style":%d,"plot_number":%d,"created_at":"2026-03-05T08:00:00+00:00"}', i, i, (i - 1) % 6 + 1, i)
end
Shim.httpBackend = function(req)
  if req.Url:find("public_followers", 1, true) then
    return { Success = true, StatusCode = 200, StatusMessage = "ok", Headers = {}, Body = "[" .. table.concat(rows, ",") .. "]" }
  end
  return { Success = false, StatusCode = 404, StatusMessage = "x", Headers = {}, Body = '{"code":"PGRST205","message":"Could not find the table"}' }
end
Shim.runScript(main)
Shim.advance(60)

local function census(root)
  local c = { parts = 0, instances = 0, byClass = {}, byName = {}, collide = 0, transparent = 0, noShadow = 0, noQuery = 0, neonOrGlass = 0, unanchored = 0 }
  local function visit(inst)
    c.instances = c.instances + 1
    c.byClass[inst._class] = (c.byClass[inst._class] or 0) + 1
    if inst:IsA("BasePart") then
      c.parts = c.parts + 1
      c.byName[inst.Name] = (c.byName[inst.Name] or 0) + 1
      if inst.CanCollide then c.collide = c.collide + 1 end
      if inst.Transparency > 0 then c.transparent = c.transparent + 1 end
      if inst.CastShadow == false then c.noShadow = c.noShadow + 1 end
      if inst.CanQuery == false then c.noQuery = c.noQuery + 1 end
      local m = inst.Material.Name
      if m == "Neon" or m == "Glass" then c.neonOrGlass = c.neonOrGlass + 1 end
      if not inst.Anchored then c.unanchored = c.unanchored + 1 end
    end
  end
  visit(root)
  Shim.walk(root, visit)
  return c
end

local function topNames(c, n)
  local list = {}
  for name, count in pairs(c.byName) do list[#list + 1] = { name, count } end
  table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  local out = {}
  for i = 1, math.min(n, #list) do out[#out + 1] = list[i][1] .. "x" .. list[i][2] end
  return table.concat(out, ", ")
end

local function classes(c)
  local list = {}
  for name, count in pairs(c.byClass) do if name ~= "Part" and name ~= "WedgePart" then list[#list + 1] = name .. "x" .. count end end
  table.sort(list)
  return table.concat(list, ", ")
end

io.write("== houses (one per style) ==\n")
local styles = ws.FollowerCity.Houses._children
local total = 0
for _, h in ipairs(styles) do
  local c = census(h)
  total = total + c.parts
  io.write(string.format("%-12s style %s: %3d parts, %3d instances, collide %2d, transparent %2d, noShadow %2d, noQuery %2d, neon/glass %2d, unanchored %d\n",
    h.Name, tostring(h:GetAttribute("HouseStyle")), c.parts, c.instances, c.collide, c.transparent, c.noShadow, c.noQuery, c.neonOrGlass, c.unanchored))
  io.write("     non-part: " .. classes(c) .. "\n")
  io.write("     most common: " .. topNames(c, 10) .. "\n")
end
io.write(string.format("average parts per house: %.1f\n", total / #styles))

io.write("\n== the rest of the city ==\n")
for _, child in ipairs(ws.FollowerCity._children) do
  local c = census(child)
  io.write(string.format("%-14s %6d parts, %6d instances  (%s)\n", child.Name, c.parts, c.instances, topNames(c, 6)))
end
local CL = Shim.require(main.CityLayout)
io.write(string.format("capacity %d plots, half size %.1f studs\n", CL.capacity(), CL.getHalfSize()))
