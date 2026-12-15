-- Where am I? Works from any folder:  HERE = tools/lua,  ROOT = the project folder.
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local ROOT = HERE .. "/../.."
local SP = HERE
local SCRIPTS = arg[1] or (ROOT .. "/3-roblox-game/scripts")
local ONLY = arg[2]
local Shim = dofile(SP .. "/shim.lua")
Shim.setQuiet(true)

local passed, failed = 0, 0
local function check(name, cond, extra)
  if cond then passed = passed + 1
  else failed = failed + 1; io.write("  FAIL: " .. name .. (extra ~= nil and (" -> " .. tostring(extra)) or "") .. "\n") end
end
local function section(name) io.write("== " .. name .. "\n") end
local function near(a, b, eps) return math.abs(a - b) <= (eps or 1e-6) end

----------------------------------------------------------------------
-- fake Supabase
----------------------------------------------------------------------
local KEY = "sb_publishable_TESTKEY0123456789"
local URL = "https://abcdefghijkl.supabase.co"
local function enc(v) return Shim.jsonEncodeValue(v) end

local function newDb()
  return { rows = {}, nextId = 1, hasVersionView = true, key = KEY, legacy = false, script = {}, down = nil }
end
local function addRow(db, name, o)
  o = o or {}
  local used = {}
  for _, r in ipairs(db.rows) do used[r.plot_number] = true end
  local plot = 1
  while used[plot] do plot = plot + 1 end
  local row = { id = o.id or db.nextId, display_name = name, roblox_username = o.roblox, roblox_user_id = o.rid,
    house_style = o.style or 1, plot_number = o.plot or plot, hidden = o.hidden or false,
    created_at = o.created or "2026-11-22T10:15:30.123456+00:00" }
  db.nextId = db.nextId + 1
  db.rows[#db.rows + 1] = row
  return row
end
local function visible(db)
  local out = {}
  for _, r in ipairs(db.rows) do if not r.hidden then out[#out + 1] = r end end
  return out
end
local function versionOf(db)
  local vis = visible(db)
  table.sort(vis, function(a, b) return tostring(a.id) < tostring(b.id) end)
  local parts = {}
  for _, r in ipairs(vis) do
    parts[#parts + 1] = table.concat({ tostring(r.id), tostring(r.display_name), r.roblox_username or "", tostring(r.roblox_user_id or ""), tostring(r.house_style), tostring(r.plot_number) }, "|")
  end
  return "v" .. #parts .. ":" .. table.concat(parts, ",")
end
local function resp(status, body, headers)
  return { Success = status >= 200 and status < 300, StatusCode = status, StatusMessage = "x", Headers = headers or {}, Body = body }
end
local function backend(db)
  return function(req)
    if db.down then error(db.down, 0) end
    if #db.script > 0 then
      local entry = table.remove(db.script, 1)
      if type(entry) == "function" then return entry(req) end
      return entry
    end
    local path, query = req.Url:match("^https://[^/]+(/[^?]*)%??(.*)$")
    local h = req.Headers or {}
    if db.rejectHeaders and (h.apikey or h.Authorization) then error("HttpError: the header 'apikey' is not allowed", 0) end
    if db.stripHeaders then h = {} end
    local params = {}
    for pair in query:gmatch("[^&]+") do
      local k, v = pair:match("^([^=]+)=(.*)$")
      if k then params[k] = v end
    end
    local sentKey = h.apikey or params.apikey
    if sentKey == nil then return resp(401, '{"message":"No API key found in request","hint":"No `apikey` request header or url param was found."}') end
    if sentKey ~= db.key then return resp(401, '{"message":"Invalid API key"}') end
    if db.legacy and h.Authorization ~= "Bearer " .. db.key then return resp(401, '{"message":"Invalid JWT"}') end
    if (not db.legacy) and h.Authorization then db.sawAuth = true end
    if path == "/rest/v1/public_followers" then
      local allowed = { id = 1, display_name = 1, roblox_username = 1, roblox_user_id = 1, house_style = 1, plot_number = 1, created_at = 1 }
      local cols = {}
      for col in (params.select or ""):gmatch("[^,]+") do
        if not allowed[col] then return resp(400, '{"message":"column ' .. col .. ' does not exist"}') end
        cols[#cols + 1] = col
      end
      local after = tonumber((params.plot_number or ""):match("^gt%.(%d+)$")) or 0
      local limit = math.min(tonumber(params.limit) or 1000, 1000)
      local rows = {}
      for _, r in ipairs(visible(db)) do if type(r.plot_number) == "number" and r.plot_number > after then rows[#rows + 1] = r end end
      table.sort(rows, function(a, b) return a.plot_number < b.plot_number end)
      local items = {}
      for i = 1, math.min(limit, #rows) do
        local fields = {}
        for _, col in ipairs(cols) do fields[#fields + 1] = enc(col) .. ":" .. enc(rows[i][col]) end
        items[#items + 1] = "{" .. table.concat(fields, ",") .. "}"
      end
      return resp(200, "[" .. table.concat(items, ",") .. "]")
    elseif path == "/rest/v1/public_city_version" then
      if not db.hasVersionView then return resp(404, '{"code":"PGRST205","message":"Could not find the table public.public_city_version"}') end
      local vis = visible(db)
      local maxPlot = 0
      for _, r in ipairs(vis) do if type(r.plot_number) == "number" and r.plot_number > maxPlot then maxPlot = r.plot_number end end
      return resp(200, '[{"total":' .. #vis .. ',"max_plot":' .. maxPlot .. ',"version":' .. enc(versionOf(db)) .. '}]')
    end
    return resp(404, '{"message":"not found"}')
  end
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local function b64url(s)
  local out = {}
  for i = 1, #s, 3 do
    local a, b, c = s:byte(i, i + 2)
    local n = (a << 16) | ((b or 0) << 8) | (c or 0)
    local chars = { (n >> 18) & 63, (n >> 12) & 63, (n >> 6) & 63, n & 63 }
    local count = b and (c and 4 or 3) or 2
    for k = 1, count do out[#out + 1] = B64:sub(chars[k] + 1, chars[k] + 1) end
  end
  return table.concat(out)
end
local function jwt(role)
  return b64url('{"alg":"HS256","typ":"JWT"}') .. "." .. b64url('{"iss":"supabase","role":"' .. role .. '","exp":2000000000}') .. ".sig"
end

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------
local function start(db, overrides, preload, noConfig)
  Shim.newGame()
  local ws = game:GetService("Workspace")
  local base = Instance.new("Part"); base.Name = "Baseplate"; base.Parent = ws
  local sp = Instance.new("SpawnLocation"); sp.Name = "SpawnLocation"; sp.Parent = ws
  local main = Shim.buildMain(SCRIPTS)
  local cfg = Shim.require(main.Config)
  if not noConfig then
    cfg.SupabaseUrl = URL
    cfg.SupabasePublishableKey = db.key
  end
  cfg.DayCycle = false -- the old tests set Lighting.ClockTime themselves; the day/night tests switch the cycle on
  for k, v in pairs(overrides or {}) do cfg[k] = v end
  Shim.httpBackend = backend(db)
  if preload then preload(main) end
  Shim.runScript(main)
  return main, ws
end
local function houses(ws) return ws.FollowerCity.Houses end
local function houseCount(ws) return #houses(ws):GetChildren() end
local function houseByPlot(ws, n) return houses(ws):FindFirstChild(string.format("House_%d", n)) end
local function signText(h) return h:FindFirstChild("NameSign").SignText.Line1.Text end
local function noThreadErrors(label) check(label .. ": no uncaught errors", #Shim.errors == 0, Shim.errors[1]) end
local function taggedWindows() return game:GetService("CollectionService"):GetTagged("CityWindow") end
local function taggedLamps() return game:GetService("CollectionService"):GetTagged("CityLamp") end
local function allMaterial(list, name)
  for _, p in ipairs(list) do if p.Material.Name ~= name then return false end end
  return #list > 0
end
local function demoDb(n)
  local db = newDb()
  for i = 1, n or 12 do
    addRow(db, "demo_" .. string.char(96 + i), { style = (i - 1) % 6 + 1, roblox = (i == 2) and "Roblox" or nil, rid = (i == 3) and 156 or nil })
  end
  return db
end

local function should(name) return (not ONLY) or ONLY == name end

-- Every attribute below `root` that mentions a Roblox name or id (a privacy leak).
local ROBLOX_WORDS = { roblox = true, builderman = true, shedletsky = true, kai_builds = true }
local function robloxLeaks(root)
  local found = {}
  local function look(inst)
    for name, value in pairs(inst._attrs) do
      local lname = name:lower()
      if lname:find("roblox", 1, true) or lname:find("userid", 1, true) or lname:find("username", 1, true) then
        found[#found + 1] = inst.Name .. "." .. name
      elseif type(value) == "string" and ROBLOX_WORDS[(value:lower():gsub("^@", ""))] then
        found[#found + 1] = inst.Name .. "." .. name .. "=" .. value
      end
    end
  end
  look(root)
  Shim.walk(root, look)
  return found
end

----------------------------------------------------------------------
if should("layout") then
  section("1. spiral layout math (against an independent turtle walk)")
  Shim.newGame()
  local main = Shim.buildMain(SCRIPTS)
  local CL = Shim.require(main.CityLayout)
  local cells, x, z, d, run = {}, 0, 0, 1, 1
  local dirs = { { 1, 0 }, { 0, 1 }, { -1, 0 }, { 0, -1 } }
  while #cells < 3000 do
    for _ = 1, 2 do
      for _ = 1, run do x = x + dirs[d][1]; z = z + dirs[d][2]; cells[#cells + 1] = { x, z } end
      d = d % 4 + 1
    end
    run = run + 1
  end
  local seen, bad, badRing, badAdj, badFace = {}, 0, 0, 0, 0
  for n = 1, 3000 do
    local gx, gz = CL.cellOf(n)
    if gx ~= cells[n][1] or gz ~= cells[n][2] then bad = bad + 1 end
    local key = gx .. "," .. gz
    if seen[key] or (gx == 0 and gz == 0) then bad = bad + 1 end
    seen[key] = true
    if CL.ringOf(n) ~= math.max(math.abs(gx), math.abs(gz)) then badRing = badRing + 1 end
    if n > 1 then
      local px, pz = CL.cellOf(n - 1)
      if math.abs(px - gx) + math.abs(pz - gz) ~= 1 then badAdj = badAdj + 1 end
    end
    local dx, dz = CL.facingOf(gx, gz)
    local before = math.abs(gx) + math.abs(gz)
    local after = math.abs(gx + dx) + math.abs(gz + dz)
    if after ~= before - 1 or (dx ~= 0 and dz ~= 0) then badFace = badFace + 1 end
  end
  check("cellOf matches the turtle walk for 3000 plots, no repeats, never the center", bad == 0, bad)
  check("ringOf equals the cell's distance from the center", badRing == 0, badRing)
  check("every plot touches the previous plot", badAdj == 0, badAdj)
  check("every house faces toward the center (one step closer)", badFace == 0, badFace)
  check("ringsForPlots(0)=0, 1=1, 8=1, 9=2, 100=5, 120=5, 121=6",
    CL.ringsForPlots(0) == 0 and CL.ringsForPlots(1) == 1 and CL.ringsForPlots(8) == 1 and CL.ringsForPlots(9) == 2
    and CL.ringsForPlots(100) == 5 and CL.ringsForPlots(120) == 5 and CL.ringsForPlots(121) == 6)
  local Util = Shim.require(main.Util)
  check("formatDate", Util.formatDate("2026-11-22T10:15:30.123456+00:00") == "Nov 22, 2026" and Util.formatDate("2026-11-99T00:00:00+00:00") == "" and Util.formatDate(nil) == "" and Util.formatDate("garbage") == "")
  check("formatNumber handles NaN safely", Util.formatNumber(0 / 0) == "0" and Util.formatNumber(1234567) == "1,234,567")
  local same = true
  for seed = 1, 50 do for salt = 1, 5 do
    local a, b = Util.rand(seed, salt, 7), Util.rand(seed, salt, 7)
    if a ~= b or a < 1 or a > 7 then same = false end
  end end
  check("Util.rand is repeatable and in range", same)
  local hit = {}
  for seed = 1, 200 do hit[Util.rand(seed, 1, 4)] = true end
  check("Util.rand uses all 4 choices", hit[1] and hit[2] and hit[3] and hit[4])
end

----------------------------------------------------------------------
if should("config") then
  section("2. config problems are explained, secrets are refused")
  local db = demoDb(3)
  local main, ws = start(db, nil, nil, true) -- placeholders left in Config
  Shim.advance(2)
  check("empty city still built", ws:FindFirstChild("FollowerCity") ~= nil and #ws.FollowerCity.Plots:GetChildren() == 120)
  check("asks for the URL", Shim.hasOutput("paste your Supabase project URL", "W"))
  check("no web request made", #Shim.httpLog == 0)
  check("template Baseplate and SpawnLocation removed", ws:FindFirstChild("Baseplate") == nil and ws:FindFirstChild("SpawnLocation") == nil)
  check("our spawn exists", ws.FollowerCity.TownSquare:FindFirstChild("CitySpawn") ~= nil)
  noThreadErrors("placeholders")

  main, ws = start(db, { SupabasePublishableKey = "PASTE-YOUR-PUBLISHABLE-KEY-HERE" }); Shim.advance(2)
  check("asks for the key", Shim.hasOutput("PUBLISHABLE key", "W") and #Shim.httpLog == 0)

  main, ws = start(db, { SupabasePublishableKey = "sb_secret_abcdef" }); Shim.advance(2)
  check("sb_secret key refused", Shim.hasOutput("SECRET key", "W") and #Shim.httpLog == 0)

  main, ws = start(db, { SupabasePublishableKey = jwt("service_role") }); Shim.advance(2)
  check("service_role JWT refused", Shim.hasOutput("SECRET key", "W") and #Shim.httpLog == 0)

  main, ws = start(db, { SupabaseUrl = "http://abcdefghijkl.supabase.co" }); Shim.advance(2)
  check("http:// URL explained", Shim.hasOutput("must start with https://", "W") and #Shim.httpLog == 0)

  main, ws = start(db, { SupabaseUrl = "  https://abcdefghijkl.supabase.co/rest/v1/  " }); Shim.advance(2)
  check("URL with spaces and /rest/v1/ is cleaned up", houseCount(ws) == 3, houseCount(ws))
  check("request URL is clean", Shim.httpLog[1] and Shim.httpLog[1].Url:find("^https://abcdefghijkl%.supabase%.co/rest/v1/public_city_version") ~= nil, Shim.httpLog[1] and Shim.httpLog[1].Url)

  local adb = demoDb(4)
  adb.key = jwt("anon"); adb.legacy = true
  main, ws = start(adb); Shim.advance(2)
  check("legacy anon JWT works (both headers sent)", houseCount(ws) == 4, houseCount(ws))
  local pdb = demoDb(4)
  main, ws = start(pdb); Shim.advance(2)
  check("publishable key is sent in apikey only (no Authorization)", not pdb.sawAuth and houseCount(ws) == 4)

  -- Decimal or invalid Config values must fall back safely instead of crashing
  local tdb = demoDb(2)
  main, ws = start(tdb, {
    SyncIntervalSeconds = 45.5,
    PretendFollowerCount = 100.5,
    BuildsPerStep = 0,
    PlotsAhead = "lots",
    StartingPlots = "abc",
    OldTownRings = "abc",
    LotSize = "abc",
    SidewalkWidth = "abc",
    StreetWidth = "abc",
    OuterMargin = "abc",
    InfoPanelDistance = "abc",
    AvatarLoadsAtOnce = "abc",
    WelcomeTitle = false,
    SignPrefix = 123,
  })
  Shim.advance(2)
  check("invalid/decimal Config settings fall back cleanly without crashes", houseCount(ws) == 2 and #Shim.errors == 0, Shim.errors[1] or houseCount(ws))
  noThreadErrors("config")
end

----------------------------------------------------------------------
if should("main") then
  section("3. first sync, quiet polling, placement")
  local db = demoDb(12)
  local main, ws = start(db)
  Shim.advance(1)
  check("12 houses built", houseCount(ws) == 12, houseCount(ws))
  check("log line", Shim.hasOutput("Synced with Supabase: 12 houses (added 12, updated 0, removed 0).", "P"))
  check("first poll = version + list (2 requests)", #Shim.httpLog == 2, #Shim.httpLog)
  check("list request asks only for public columns", Shim.httpLog[2].Url:find("select=id,display_name,roblox_username,roblox_user_id,house_style,plot_number,created_at", 1, true) ~= nil)
  check("never asks for hidden/other columns", Shim.httpLog[2].Url:find("hidden", 1, true) == nil)
  local CL = Shim.require(main.CityLayout)
  local okPlace, okFace, okSign, okAttr = true, true, true, true
  for _, row in ipairs(db.rows) do
    local h = houseByPlot(ws, row.plot_number)
    if not h then okPlace = false else
      local gx, gz = CL.cellOf(row.plot_number)
      local p = h.PrimaryPart.CFrame.Position
      if not (near(p.X, gx * 56) and near(p.Z, gz * 56) and near(p.Y, 0.7)) then okPlace = false end
      local dx, dz = CL.facingOf(gx, gz)
      local look = h.PrimaryPart.CFrame.LookVector
      if not (near(look.X, dx, 1e-9) and near(look.Z, dz, 1e-9)) then okFace = false end
      if signText(h) ~= "@" .. row.display_name then okSign = false end
      if h:GetAttribute("PlotNumber") ~= row.plot_number or h:GetAttribute("DisplayName") ~= row.display_name
        or h:GetAttribute("HouseStyle") ~= row.house_style or h:GetAttribute("JoinedText") ~= "Nov 22, 2026"
        or h:GetAttribute("FollowerId") ~= row.id then okAttr = false end
    end
  end
  check("every house is on its plot", okPlace)
  check("every house faces the center", okFace)
  check("every sign shows @name", okSign)
  check("attributes are filled in", okAttr)
  local FS3 = Shim.require(main.FollowerSync)
  local function dataOfPlot(n) for _, e in pairs(FS3.getHouses()) do if e.data.plot_number == n then return e.data end end end
  check("the Roblox name / id stay in the sync data", dataOfPlot(2).roblox_username == "Roblox" and dataOfPlot(3).roblox_user_id == 156 and dataOfPlot(1).roblox_username == nil)
  check("privacy: nothing about Roblox names or ids is written on any house", #robloxLeaks(ws.FollowerCity.Houses) == 0, robloxLeaks(ws.FollowerCity.Houses)[1])
  Shim.advance(60)
  check("quiet poll = 1 tiny request", #Shim.httpLog == 3, #Shim.httpLog)
  check("no duplicate sync line", Shim.countOutput("Synced with Supabase") == 1)
  Shim.advance(600)
  check("11 more quiet polls, still tiny", #Shim.httpLog >= 12 and #Shim.httpLog <= 20, #Shim.httpLog)
  local lastUrl = Shim.httpLog[#Shim.httpLog].Url
  check("only the version endpoint was used while nothing changed", lastUrl:find("public_city_version", 1, true) ~= nil)
  noThreadErrors("main")
end

----------------------------------------------------------------------
if should("changes") then
  section("4. new, hidden, deleted, renamed, restyled followers; listeners")
  local db = demoDb(12)
  local FSchanges
  local events = { added = 0, updated = 0, removed = 0 }
  local main, ws = start(db, nil, function(m)
    local FS = Shim.require(m.FollowerSync)
    FSchanges = FS
    FS.onHouseAdded(function() events.added = events.added + 1 end)
    FS.onHouseUpdated(function() events.updated = events.updated + 1 end)
    FS.onHouseRemoved(function() events.removed = events.removed + 1 end)
  end)
  Shim.advance(1)
  check("listener saw 12 adds", events.added == 12, events.added)

  addRow(db, "newbie", { style = 3 })
  Shim.advance(60)
  check("new follower gets plot 13", houseCount(ws) == 13 and houseByPlot(ws, 13) ~= nil and signText(houseByPlot(ws, 13)) == "@newbie")
  check("log says added 1", Shim.hasOutput("(added 1, updated 0, removed 0)", "P"))

  db.rows[3].hidden = true -- demo_c on plot 3
  Shim.advance(60)
  check("hidden follower's house disappears", houseByPlot(ws, 3) == nil and houseCount(ws) == 12)
  check("remove listener fired", events.removed == 1, events.removed)
  local r = addRow(db, "after_hide")
  check("hidden follower keeps their plot reserved (new one goes to 14)", r.plot_number == 14)
  Shim.advance(60)
  check("house on plot 14", houseByPlot(ws, 14) ~= nil)

  local fiveId
  for i, row in ipairs(db.rows) do if row.plot_number == 5 then fiveId = i end end
  table.remove(db.rows, fiveId)
  Shim.advance(60)
  check("deleted follower's house disappears", houseByPlot(ws, 5) == nil)
  local reuse = addRow(db, "reuse")
  check("freed plot 5 is reused", reuse.plot_number == 5, reuse.plot_number)
  Shim.advance(60)
  check("new follower builds on the freed plot", houseByPlot(ws, 5) and signText(houseByPlot(ws, 5)) == "@reuse")

  local target = houseByPlot(ws, 7)
  local row7
  for _, row in ipairs(db.rows) do if row.plot_number == 7 then row7 = row end end
  row7.display_name = "renamed_x"
  row7.roblox_username = "Builderman"
  row7.created_at = "2027-01-09T12:00:00+00:00"
  Shim.advance(60)
  local after = houseByPlot(ws, 7)
  check("rename keeps the same house object", after == target)
  local rowData
  for _, e in pairs(FSchanges.getHouses()) do if e.data.plot_number == 7 then rowData = e.data end end
  check("rename updates the sign + attributes + date", signText(after) == "@renamed_x" and after:GetAttribute("DisplayName") == "renamed_x" and after:GetAttribute("JoinedText") == "Jan 9, 2027" and rowData and rowData.roblox_username == "Builderman")
  check("update listener fired", events.updated >= 1)

  local oldStyle = row7.house_style
  row7.house_style = (oldStyle % 9) + 1
  Shim.advance(60)
  local rebuilt = houseByPlot(ws, 7)
  check("style change rebuilds the house", rebuilt ~= nil and rebuilt ~= after and rebuilt:GetAttribute("HouseStyle") == row7.house_style and signText(rebuilt) == "@renamed_x")

  -- renaming into and out of the signature palace name rebuilds cleanly
  row7.display_name = "teja_priyan_007"
  Shim.advance(60)
  local sigHouse = houseByPlot(ws, 7)
  check("renaming to teja_priyan_007 rebuilds into the signature palace", sigHouse ~= nil and sigHouse ~= rebuilt and sigHouse:FindFirstChild("GrandDome") ~= nil and sigHouse:FindFirstChild("InfinityWater") ~= nil and signText(sigHouse) == "@teja_priyan_007")
  row7.display_name = "renamed_x"
  Shim.advance(60)
  local restored = houseByPlot(ws, 7)
  check("renaming away from teja_priyan_007 restores the regular house", restored ~= nil and restored ~= sigHouse and restored:FindFirstChild("GrandDome") == nil and signText(restored) == "@renamed_x")

  db.rows[3].hidden = false
  Shim.advance(60)
  check("unhide brings the house back", houseByPlot(ws, 3) ~= nil)
  local names = {}
  local dup = false
  for _, h in ipairs(houses(ws):GetChildren()) do
    if names[h.Name] then dup = true end
    names[h.Name] = true
  end
  check("no two houses share a plot", not dup)
  check("house count equals visible rows", houseCount(ws) == #visible(db), houseCount(ws) .. " vs " .. #visible(db))
  noThreadErrors("changes")
end

----------------------------------------------------------------------
if should("noversion") then
  section("5. works without the optional 04-city-version view")
  local db = demoDb(5)
  db.hasVersionView = false
  local main, ws = start(db)
  Shim.advance(1)
  check("5 houses", houseCount(ws) == 5, houseCount(ws))
  check("tip printed once", Shim.countOutput("04-city-version.sql") == 1)
  check("first poll = failed version check + list", #Shim.httpLog == 2, #Shim.httpLog)
  Shim.advance(60)
  check("later polls go straight to the list", #Shim.httpLog == 3 and Shim.httpLog[3].Url:find("public_followers", 1, true) ~= nil, #Shim.httpLog)
  addRow(db, "late_one")
  Shim.advance(60)
  check("changes still arrive", houseCount(ws) == 6)
  check("tip not repeated", Shim.countOutput("04-city-version.sql") == 1)
  noThreadErrors("noversion")
end

----------------------------------------------------------------------
if should("errors") then
  section("6. problems: web requests off, rate limits, bad key, server errors, junk")
  local db = demoDb(12)
  local main, ws = start(db)
  db.down = "Http requests are not enabled. Enable via game settings"
  main, ws = start(db)
  Shim.advance(1)
  check("explains how to turn web requests on", Shim.hasOutput("Allow HTTP Requests", "W") and Shim.hasOutput("File > Experience Settings > Security", "W"))
  check("no houses yet, city exists", houseCount(ws) == 0 and ws.FollowerCity ~= nil)
  Shim.advance(60)
  check("backs off (no second try within 61s)", #Shim.httpLog == 1, #Shim.httpLog)
  db.down = nil
  Shim.advance(200)
  check("recovers by itself", houseCount(ws) == 12, houseCount(ws))
  check("says it is working again", Shim.hasOutput("Supabase is answering again.", "P"))
  noThreadErrors("http off")

  db = demoDb(12)
  db.script = { resp(429, '{"message":"too many"}', { ["Retry-After"] = "200" }) }
  main, ws = start(db)
  Shim.advance(1)
  check("429 explained", Shim.hasOutput("asking too often", "W"))
  Shim.advance(149)
  check("waits for Retry-After (no retry before 150s)", #Shim.httpLog == 1, #Shim.httpLog)
  Shim.advance(130)
  check("then recovers", houseCount(ws) == 12, houseCount(ws))
  noThreadErrors("429")

  db = demoDb(4)
  main, ws = start(db, { SupabasePublishableKey = "sb_publishable_WRONG" })
  Shim.advance(1)
  check("401 says the key was refused", Shim.hasOutput("refused the key", "W") and houseCount(ws) == 0)

  db = demoDb(4)
  db.script = { resp(500, "oops") }
  main, ws = start(db)
  Shim.advance(1)
  check("500 explained", Shim.hasOutput("problem on its side", "W"))
  Shim.advance(120)
  check("500 recovers", houseCount(ws) == 4, houseCount(ws))

  db = demoDb(4)
  db.script = { resp(200, "<html>not json</html>") }
  main, ws = start(db)
  Shim.advance(1)
  check("html answer explained", Shim.hasOutput("not a list", "W"))
  db = demoDb(4)
  db.script = { resp(200, '{"message":"hello"}') }
  main, ws = start(db)
  Shim.advance(1)
  check("object answer refused", Shim.hasOutput("not a list", "W") and houseCount(ws) == 0)

  db = demoDb(4)
  db.script = { resp(404, '{"message":"x"}'), resp(404, '{"code":"PGRST205","message":"Could not find the table public.public_followers"}') }
  main, ws = start(db)
  Shim.advance(1)
  check("missing table explained", Shim.hasOutput("Run the SQL files", "W"))

  db = demoDb(4)
  db.script = { function() error("HttpError: ConnectFail", 0) end }
  main, ws = start(db)
  Shim.advance(1)
  check("network error explained", Shim.hasOutput("Could not reach Supabase", "W"))

  -- one answer that says "nobody" must not wipe the city
  db = demoDb(12)
  main, ws = start(db)
  Shim.advance(1)
  db.rows = {}
  Shim.advance(60)
  check("single empty answer does not wipe the city", houseCount(ws) == 12 and Shim.hasOutput("Checking again before removing", "W"), houseCount(ws))
  Shim.advance(130)
  check("second empty answer is believed", houseCount(ws) == 0, houseCount(ws))
  noThreadErrors("errors")

  -- one house fails to build; the rest are fine; it is retried next time
  db = demoDb(12)
  local HB, orig
  main, ws = start(db, nil, function(m)
    HB = Shim.require(m.HouseBuilder)
    orig = HB.build
    HB.build = function(f, p)
      if f.display_name == "demo_c" then error("boom") end
      return orig(f, p)
    end
  end)
  Shim.advance(1)
  check("11 built, 1 failed", houseCount(ws) == 11, houseCount(ws))
  check("failure is explained", Shim.hasOutput("Could not build the house for @demo_c", "W") and Shim.hasOutput("1 could not be built", "P"))
  check("no leftover pieces from the failed house", #houses(ws):GetChildren() == 11)
  HB.build = orig
  Shim.advance(60)
  check("failed house is retried and built", houseCount(ws) == 12, houseCount(ws))
  noThreadErrors("build failure")
end

----------------------------------------------------------------------
if should("grow") then
  section("7. the city grows by whole rings; ground pieces stay under 2048")
  local db = demoDb(12)
  addRow(db, "far_away", { plot = 118 })
  local main, ws = start(db)
  Shim.advance(2)
  check("ring 6 added (168 plots)", #ws.FollowerCity.Plots:GetChildren() == 168, #ws.FollowerCity.Plots:GetChildren())
  check("house on plot 118", houseByPlot(ws, 118) ~= nil)
  check("city-grew message", Shim.hasOutput("The city grew: it now has 168 plots.", "P"))
  local road = ws.FollowerCity.Ground:FindFirstChild("Road")
  check("road covers ring 6 (13 cells*56+12 = 740)", road and near(road.Size.X, 740) and near(road.Size.Z, 740), road and road.Size.X)
  check("road top is at height 0", road and near(road.CFrame.Position.Y + road.Size.Y / 2, 0))

  local db2 = demoDb(3)
  addRow(db2, "very_far", { plot = 1250 })
  main, ws = start(db2)
  Shim.advance(2)
  local biggest, roads = 0, 0
  for _, p in ipairs(ws.FollowerCity.Ground:GetChildren()) do
    biggest = math.max(biggest, p.Size.X, p.Size.Z)
    if p.Name == "Road" then roads = roads + 1 end
  end
  check("huge city: ground split into pieces under 2048", biggest <= 2048 and roads == 4, biggest .. "/" .. roads)
  check("huge city: house built", houseByPlot(ws, 1250) ~= nil)
  noThreadErrors("grow")
end

----------------------------------------------------------------------
if should("junk") then
  section("8. rows that look wrong are skipped, not trusted")
  local db = newDb()
  addRow(db, "good_one", { style = 2 })
  addRow(db, "Bad Name")
  addRow(db, "UPPER")
  addRow(db, "id_is_text", { id = "7" })
  addRow(db, "plot_zero", { plot = 0 })
  addRow(db, "plot_half", { plot = 1.5 })
  addRow(db, "style_nine", { style = 9 })
  addRow(db, "style_high", { style = 15, roblox = "ab", rid = -5 })
  addRow(db, "dup_a", { plot = 9 })
  addRow(db, "dup_b", { plot = 9 })
  addRow(db, "evil<script>")
  local main, ws = start(db)
  Shim.advance(2)
  check("only good rows built (good_one, style_nine, style_high, one of the duplicates)", houseCount(ws) == 4, houseCount(ws))
  local nine, high
  for _, h in ipairs(houses(ws):GetChildren()) do
    if h:GetAttribute("DisplayName") == "style_nine" then nine = h end
    if h:GetAttribute("DisplayName") == "style_high" then high = h end
  end
  check("style 9 is accepted without clamping", nine and nine:GetAttribute("HouseStyle") == 9)
  check("style 15 is clamped to 9", high and high:GetAttribute("HouseStyle") == 9)
  local highData
  for _, e in pairs(Shim.require(main.FollowerSync).getHouses()) do if e.data.display_name == "style_high" then highData = e.data end end
  check("bad roblox name/id are dropped", highData and highData.roblox_username == nil and highData.roblox_user_id == nil)
  check("skipped rows are mentioned", Shim.hasOutput("rows skipped because they looked wrong", "P"))
  noThreadErrors("junk")
end

----------------------------------------------------------------------
if should("big") then
  section("9. 1001 followers: two pages, many houses")
  local db = newDb()
  for i = 1, 1001 do addRow(db, "u" .. i, { style = (i % 6) + 1 }) end
  local t0 = os.clock()
  local main, ws = start(db)
  Shim.advance(30)
  check("1001 houses", houseCount(ws) == 1001, houseCount(ws))
  check("3 requests: version + 2 pages", #Shim.httpLog == 3, #Shim.httpLog)
  check("second page starts after plot 1000", Shim.httpLog[3] and Shim.httpLog[3].Url:find("plot_number=gt.1000", 1, true) ~= nil)
  check("city has enough plots (1001 + 20 spare -> 16 rings = 1088 plots)", #ws.FollowerCity.Plots:GetChildren() == 1088, #ws.FollowerCity.Plots:GetChildren())
  local parts = Shim.count(ws.FollowerCity, "Part")
  io.write(string.format("  info: %d parts total, %.1f parts per house, built in %.1fs of real time\n", parts, (parts - 2 * 1088 - 8) / 1001, os.clock() - t0))
  noThreadErrors("big")
end

----------------------------------------------------------------------
if should("night") then
  section("10. windows and lamps follow Lighting.ClockTime")
  local db = demoDb(12)
  local main, ws = start(db)
  Shim.advance(2)
  local w, l = taggedWindows(), taggedLamps()
  check("windows exist and are glass by day", #w > 40 and allMaterial(w, "Glass"), #w)
  check("one lamp per house, plain by day", #l == 12 and allMaterial(l, "SmoothPlastic"), #l)
  game:GetService("Lighting").ClockTime = 22
  Shim.advance(3)
  check("night: windows glow (Neon)", allMaterial(taggedWindows(), "Neon"))
  check("night: lamps glow", allMaterial(taggedLamps(), "Neon"))
  addRow(db, "midnight_arrival", { style = 6 })
  Shim.advance(60)
  check("a house built at night already glows", allMaterial(taggedWindows(), "Neon") and #taggedWindows() > #w)
  game:GetService("Lighting").ClockTime = 12
  Shim.advance(3)
  check("day again: glass", allMaterial(taggedWindows(), "Glass") and allMaterial(taggedLamps(), "SmoothPlastic"))
  game:GetService("Lighting").ClockTime = 5.5
  Shim.advance(3)
  check("before 6:00 counts as night", allMaterial(taggedWindows(), "Neon"))
  game:GetService("Lighting").ClockTime = 18
  Shim.advance(3)
  check("18:00 counts as night", allMaterial(taggedWindows(), "Neon"))
  -- deleting a house removes its windows from the tag list
  local before = #taggedWindows()
  db.rows[1].hidden = true
  Shim.advance(60)
  check("removed house's windows leave the tag list", #taggedWindows() < before)

  -- rapid setNight reversal during batched restyle leaves everything consistent
  local bigDb = newDb()
  for i = 1, 120 do addRow(bigDb, "nt_" .. i, { style = (i % 6) + 1 }) end
  local m2 = start(bigDb, { ShowCharacters = false })
  Shim.advance(20)
  local HB2 = Shim.require(m2.HouseBuilder)
  task.spawn(function() HB2.setNight(true) end)
  task.spawn(function() HB2.setNight(false) end)
  Shim.advance(2)
  check("rapid setNight toggle does not leave mixed day/night windows or lamps", allMaterial(taggedWindows(), "Glass") and allMaterial(taggedLamps(), "SmoothPlastic"))
  -- luxury styles 7..9 and signature palace glow cleanly at night and return to glass/plastic by day
  local luxDb = newDb()
  addRow(luxDb, "lux_villa", { style = 7 })
  addRow(luxDb, "lux_pent", { style = 8 })
  addRow(luxDb, "lux_palace", { style = 9 })
  addRow(luxDb, "teja_priyan_007", { style = 1 })
  local mlux, wlux = start(luxDb, { ShowCharacters = false })
  Shim.advance(2)
  local lw, ll = taggedWindows(), taggedLamps()
  local namedWin = 0
  for _, h in ipairs(houses(wlux):GetChildren()) do
    Shim.walk(h, function(p) if p._class == "Part" and p.Name == "Window" then namedWin = namedWin + 1 end end)
  end
  check("luxury styles & signature palace: every Window is tagged and Glass by day", #lw == namedWin and #lw >= 35 and allMaterial(lw, "Glass"), #lw .. "/" .. namedWin)
  check("luxury styles & signature palace: all lamps are SmoothPlastic by day", #ll >= 16 and allMaterial(ll, "SmoothPlastic"), #ll)
  game:GetService("Lighting").ClockTime = 22
  Shim.advance(3)
  check("luxury styles & signature palace: windows and lamps glow (Neon) at night", allMaterial(taggedWindows(), "Neon") and allMaterial(taggedLamps(), "Neon"))
  addRow(luxDb, "night_palace", { style = 9 })
  Shim.advance(60)
  check("a luxury house built at night glows immediately", allMaterial(taggedWindows(), "Neon") and allMaterial(taggedLamps(), "Neon") and #taggedWindows() > #lw)
  game:GetService("Lighting").ClockTime = 12
  Shim.advance(3)
  check("luxury styles & signature palace: day restores Glass and SmoothPlastic", allMaterial(taggedWindows(), "Glass") and allMaterial(taggedLamps(), "SmoothPlastic"))
  noThreadErrors("night")
end

----------------------------------------------------------------------
if should("geometry") then
  section("11. every style stays inside its lot; signs face the street")
  Shim.newGame()
  local main = Shim.buildMain(SCRIPTS)
  local CL = Shim.require(main.CityLayout)
  local HB = Shim.require(main.HouseBuilder)
  local expectedNames = { "Cozy cottage", "Modern box", "Townhouse", "Farmhouse", "Tall tower", "Seaside villa", "Luxury villa", "Glass penthouse", "Royal palace" }
  local namesMatch = (HB.STYLE_COUNT == 9 and #HB.STYLE_NAMES == 9)
  for i = 1, 9 do if HB.STYLE_NAMES[i] ~= expectedNames[i] then namesMatch = false end end
  check("HouseBuilder exposes all 9 canonical styles", namesMatch, tostring(HB.STYLE_COUNT))
  local function local3(plot, w)
    local o = plot.root.Position
    local d = w - o
    local back = -plot.root.LookVector
    return d:Dot(plot.root.RightVector), d:Dot(plot.root.UpVector), d:Dot(back)
  end
  local function inspectModel(model, plot, limitXZ)
    local minx, maxx, miny, maxy, minz, maxz = 1e9, -1e9, 1e9, -1e9, 1e9, -1e9
    local tinyOrNan, smallShadow, npcBlocked, badText, wallShadow, n = 0, 0, 0, 0, false, 0
    local function textForbidden(s)
      local l = tostring(s or ""):lower()
      return l:find("owner", 1, true) ~= nil or l:find("my house", 1, true) ~= nil
    end
    Shim.walk(model, function(inst)
      if textForbidden(inst.Name) then badText = badText + 1 end
      for k, v in pairs(inst._attrs) do
        if textForbidden(k) or textForbidden(v) then badText = badText + 1 end
      end
      if inst._class == "TextLabel" and textForbidden(inst.Text) then badText = badText + 1 end
      if inst._class ~= "Part" then return end
      n = n + 1
      local s = inst.Size
      if not (s.X >= 0.05 and s.Y >= 0.05 and s.Z >= 0.05) or s.X ~= s.X or s.Y ~= s.Y or s.Z ~= s.Z then tinyOrNan = tinyOrNan + 1 end
      if math.max(s.X, s.Y, s.Z) <= 2.5 and inst.CastShadow ~= false then smallShadow = smallShadow + 1 end
      if inst.Name:find("Wall") and inst.CastShadow then wallShadow = true end
      local pMinX, pMaxX, pMinY, pMaxY, pMinZ, pMaxZ = 1e9, -1e9, 1e9, -1e9, 1e9, -1e9
      for _, sx in ipairs({ -1, 1 }) do for _, sy in ipairs({ -1, 1 }) do for _, sz in ipairs({ -1, 1 }) do
        local c = inst.CFrame * Vector3.new(sx * s.X / 2, sy * s.Y / 2, sz * s.Z / 2)
        local lx, ly, lz = local3(plot, c)
        minx, maxx = math.min(minx, lx), math.max(maxx, lx)
        miny, maxy = math.min(miny, ly), math.max(maxy, ly)
        minz, maxz = math.min(minz, lz), math.max(maxz, lz)
        pMinX, pMaxX = math.min(pMinX, lx), math.max(pMaxX, lx)
        pMinY, pMaxY = math.min(pMinY, ly), math.max(pMaxY, ly)
        pMinZ, pMaxZ = math.min(pMinZ, lz), math.max(pMaxZ, lz)
      end end end
      if inst.Name ~= "NpcSpot" and pMaxY > 0.25 and pMaxX > -8.5 and pMinX < -6.5 and pMaxZ > -13.5 and pMinZ < -11.5 then
        npcBlocked = npcBlocked + 1
      end
    end)
    local okBounds = minx >= -limitXZ and maxx <= limitXZ and minz >= -limitXZ and maxz <= limitXZ and miny >= -0.5 and maxy <= 40 and tinyOrNan == 0
    return okBounds, { minx = minx, maxx = maxx, miny = miny, maxy = maxy, minz = minz, maxz = maxz, parts = n, tiny = tinyOrNan, smallShadow = smallShadow, npcBlocked = npcBlocked, badText = badText, wallShadow = wallShadow }
  end
  local worst = {}
  for style = 1, HB.STYLE_COUNT do
    local limitXZ = (style >= 7) and 19.81 or 20.01
    for seed = 1, 24 do
      local plotNumber = ({ 1, 3, 5, 7, 2, 12, 20, 33 })[(seed % 8) + 1]
      local plot = CL.plotInfo(plotNumber)
      local model = HB.build({ id = seed, display_name = "style" .. style .. "_s" .. seed, house_style = style, created_at = "2026-01-05T00:00:00+00:00" }, plot)
      model.Parent = game:GetService("Workspace")
      local okBounds, m = inspectModel(model, plot, limitXZ)
      local w = worst[style] or { minx = 1e9, maxx = -1e9, minz = 1e9, maxz = -1e9, maxy = 0, miny = 1e9 }
      w.minx, w.maxx = math.min(w.minx, m.minx), math.max(w.maxx, m.maxx)
      w.minz, w.maxz = math.min(w.minz, m.minz), math.max(w.maxz, m.maxz)
      w.maxy, w.miny = math.max(w.maxy, m.maxy), math.min(w.miny, m.miny)
      w.parts = m.parts
      worst[style] = w
      check(string.format("style %d seed %d: inside the lot, above ground", style, seed),
        okBounds and m.smallShadow == 0 and m.npcBlocked == 0 and m.badText == 0,
        string.format("x[%.2f,%.2f] y[%.2f,%.2f] z[%.2f,%.2f] bad=%d sh=%d npc=%d txt=%d", m.minx, m.maxx, m.miny, m.maxy, m.minz, m.maxz, m.tiny, m.smallShadow, m.npcBlocked, m.badText))
      if style >= 7 then
        check(string.format("style %d seed %d: parked metallic car and wall shadow", style, seed),
          model:FindFirstChild("CarBody") ~= nil and m.wallShadow)
      end
      local sign = model:FindFirstChild("NameSign")
      local look = sign.CFrame.LookVector
      check(string.format("style %d seed %d: sign faces the street", style, seed), near(look.X, plot.front.X, 1e-9) and near(look.Z, plot.front.Z, 1e-9))
      local spot = model:FindFirstChild("NpcSpot")
      check("npc spot exists and is invisible", spot and spot.Transparency == 1)
      model:Destroy()
    end
  end
  for style = 1, HB.STYLE_COUNT do
    local w = worst[style]
    io.write(string.format("  style %d (%s): %d parts, x[%.1f,%.1f] z[%.1f,%.1f] height up to %.1f\n", style, HB.STYLE_NAMES[style], w.parts, w.minx, w.maxx, w.minz, w.maxz, w.maxy))
  end

  -- signature palace geometry & stealth checks across plot orientations, styles and name casing
  local sigWorst = { minx = 1e9, maxx = -1e9, minz = 1e9, maxz = -1e9, maxy = 0, parts = 0 }
  for i, plotNumber in ipairs({ 1, 3, 5, 7, 2, 12, 20, 33 }) do
    local plot = CL.plotInfo(plotNumber)
    local disp = (i % 2 == 0) and "Teja_Priyan_007" or "teja_priyan_007"
    local model = HB.build({ id = 700 + i, display_name = disp, house_style = ((i - 1) % 9) + 1, created_at = "2026-01-05T00:00:00+00:00" }, plot)
    model.Parent = game:GetService("Workspace")
    local okBounds, m = inspectModel(model, plot, 19.81)
    sigWorst.minx, sigWorst.maxx = math.min(sigWorst.minx, m.minx), math.max(sigWorst.maxx, m.maxx)
    sigWorst.minz, sigWorst.maxz = math.min(sigWorst.minz, m.minz), math.max(sigWorst.maxz, m.maxz)
    sigWorst.maxy, sigWorst.parts = math.max(sigWorst.maxy, m.maxy), m.parts
    check("signature palace plot " .. plotNumber .. ": strictly inside [-19.8,19.8], clean shadows, clear NpcSpot, zero forbidden text",
      okBounds and m.smallShadow == 0 and m.npcBlocked == 0 and m.badText == 0 and m.wallShadow
      and model:FindFirstChild("GrandDome") ~= nil and model:FindFirstChild("InfinityWater") ~= nil and model:FindFirstChild("CarCrest") ~= nil,
      string.format("x[%.2f,%.2f] y[%.2f,%.2f] z[%.2f,%.2f] sh=%d npc=%d txt=%d", m.minx, m.maxx, m.miny, m.maxy, m.minz, m.maxz, m.smallShadow, m.npcBlocked, m.badText))
    local sign = model:FindFirstChild("NameSign")
    local look = sign.CFrame.LookVector
    check("signature palace plot " .. plotNumber .. ": sign faces the street and NpcSpot exists",
      near(look.X, plot.front.X, 1e-9) and near(look.Z, plot.front.Z, 1e-9) and model:FindFirstChild("NpcSpot") ~= nil)
    model:Destroy()
  end
  io.write(string.format("  signature palace (teja_priyan_007): %d parts, x[%.1f,%.1f] z[%.1f,%.1f] height up to %.1f\n",
    sigWorst.parts, sigWorst.minx, sigWorst.maxx, sigWorst.minz, sigWorst.maxz, sigWorst.maxy))
  noThreadErrors("geometry")
end

----------------------------------------------------------------------
if should("headers") then
  section("14. if Roblox ever drops the apikey header, the key goes in the web address")
  local db = demoDb(6)
  local main, ws = start(db)
  Shim.advance(1)
  check("normal case: key travels in the header, never in the web address", houseCount(ws) == 6 and Shim.httpLog[1].Headers.apikey == KEY and not Shim.httpLog[1].Url:find("apikey", 1, true))

  db = demoDb(6)
  db.stripHeaders = true
  main, ws = start(db)
  Shim.advance(1)
  check("header silently removed: houses still load", houseCount(ws) == 6, houseCount(ws))
  check("explained once", Shim.countOutput("sent inside the web address") == 1)
  check("first poll: failed try + url version + url list = 3 requests", #Shim.httpLog == 3, #Shim.httpLog)
  check("the retry carries the key in the web address", Shim.httpLog[2].Url:find("apikey=" .. KEY, 1, true) ~= nil)
  Shim.advance(60)
  check("later polls go straight to the web-address style (1 request, no failed try)", #Shim.httpLog == 4 and Shim.httpLog[4].Url:find("apikey=", 1, true) ~= nil, #Shim.httpLog)
  addRow(db, "after_switch")
  Shim.advance(60)
  check("changes still arrive", houseCount(ws) == 7)
  check("no repeated messages", Shim.countOutput("sent inside the web address") == 1)
  noThreadErrors("stripped headers")

  db = demoDb(6)
  db.rejectHeaders = true
  main, ws = start(db)
  Shim.advance(1)
  check("header refused with an error: houses still load", houseCount(ws) == 6, houseCount(ws))
  noThreadErrors("rejected headers")

  db = demoDb(6)
  db.down = "Http requests are not enabled. Enable via game settings"
  main, ws = start(db)
  Shim.advance(1)
  check("'web requests are off' is NOT mistaken for a header problem", Shim.hasOutput("Allow HTTP Requests", "W") and not Shim.hasOutput("sent inside the web address"))

  db = demoDb(6)
  main, ws = start(db, { SupabasePublishableKey = "sb_publishable_WRONG" })
  Shim.advance(1)
  check("a wrong key is still reported as a wrong key", Shim.hasOutput("refused the key", "W") and not Shim.hasOutput("sent inside the web address"))
end

----------------------------------------------------------------------
if should("samepoll") then
  section("12. several changes inside one 45-second window")
  local db = demoDb(12)
  local main, ws = start(db)
  Shim.advance(1)

  -- delete the follower on plot 5 and add a new one before the game looks again: the new one takes plot 5
  for i, row in ipairs(db.rows) do if row.plot_number == 5 then table.remove(db.rows, i); break end end
  local fresh = addRow(db, "same_plot_new")
  check("the new follower was given the freed plot", fresh.plot_number == 5, fresh.plot_number)
  Shim.advance(60)
  check("old house gone, new house on plot 5", houseByPlot(ws, 5) and signText(houseByPlot(ws, 5)) == "@same_plot_new" and houseCount(ws) == 12, houseCount(ws))

  -- two followers swap plots (only possible by editing the table by hand)
  local a, b
  for _, row in ipairs(db.rows) do
    if row.plot_number == 3 then a = row end
    if row.plot_number == 7 then b = row end
  end
  a.plot_number, b.plot_number = 7, 3
  Shim.advance(60)
  check("swapped plots: each house is on its new plot", signText(houseByPlot(ws, 7)) == "@" .. a.display_name and signText(houseByPlot(ws, 3)) == "@" .. b.display_name)
  check("swapped plots: still 12 houses", houseCount(ws) == 12, houseCount(ws))

  -- hide, restyle, rename and add all at once
  db.rows[1].hidden = true
  db.rows[2].house_style = (db.rows[2].house_style % 6) + 1
  db.rows[4].display_name = "multi_rename"
  addRow(db, "multi_add_1"); addRow(db, "multi_add_2")
  Shim.advance(60)
  local vis = visible(db)
  check("count matches after a mixed batch", houseCount(ws) == #vis, houseCount(ws) .. " vs " .. #vis)
  local allMatch = true
  for _, row in ipairs(vis) do
    local h = houseByPlot(ws, row.plot_number)
    if not h or signText(h) ~= "@" .. row.display_name or h:GetAttribute("HouseStyle") ~= row.house_style then allMatch = false end
  end
  check("every visible follower has the right house", allMatch)
  noThreadErrors("samepoll")
end

----------------------------------------------------------------------
if should("fuzz") then
  section("13. 60 rounds of random changes: the city must always match the table")
  local db = demoDb(20)
  local main, ws = start(db)
  Shim.advance(1)
  local seed = 12345
  local function rnd(n) seed = (seed * 48271) % 2147483647; return (seed % n) + 1 end
  local names = 0
  local mismatches = 0
  for round = 1, 60 do
    for _ = 1, rnd(3) do
      local op = rnd(7)
      local row = db.rows[rnd(#db.rows)]
      if op == 1 or op == 2 then names = names + 1; addRow(db, "fz" .. names, { style = rnd(9) })
      elseif op == 3 and #db.rows > 5 then
        for i, r in ipairs(db.rows) do if r == row then table.remove(db.rows, i); break end end
      elseif op == 4 then row.hidden = not row.hidden
      elseif op == 5 then names = names + 1; row.display_name = "rn" .. names
      elseif op == 6 then row.house_style = rnd(9)
      else row.roblox_username = (rnd(2) == 1) and "Roblox" or nil end
    end
    Shim.advance(60)
    local vis = visible(db)
    local ok = (houseCount(ws) == #vis)
    local synced = Shim.require(main.FollowerSync).getHouses()
    for _, r in ipairs(vis) do
      local h = houseByPlot(ws, r.plot_number)
      if not h or signText(h) ~= "@" .. r.display_name or h:GetAttribute("HouseStyle") ~= r.house_style
        or not synced[r.id] or synced[r.id].data.roblox_username ~= r.roblox_username then ok = false end
    end
    if not ok then mismatches = mismatches + 1; io.write("  mismatch in round " .. round .. "\n") end
  end
  check("city matched the table after every one of 60 rounds", mismatches == 0, mismatches)
  local tagged, houseWindows = #taggedWindows(), 0
  for _, h in ipairs(houses(ws):GetChildren()) do
    Shim.walk(h, function(p) if p._class == "Part" and p.Name == "Window" then houseWindows = houseWindows + 1 end end)
  end
  check("no stray windows left in the tag list after all those rebuilds", tagged == houseWindows, tagged .. " tagged vs " .. houseWindows .. " in houses")
  noThreadErrors("fuzz")
end


----------------------------------------------------------------------
-- Phase 3 helpers
----------------------------------------------------------------------
local function mods(main)
  return { FS = Shim.require(main.FollowerSync), Chars = Shim.require(main.Characters), Homes = Shim.require(main.PlayerHomes),
    Districts = Shim.require(main.Districts), HI = Shim.require(main.HouseInteraction), CL = Shim.require(main.CityLayout),
    HB = Shim.require(main.HouseBuilder), Config = Shim.require(main.Config), Util = Shim.require(main.Util),
    DN = Shim.require(main.DayNight), Board = Shim.require(main.FollowerBoard), CS = Shim.require(main.ClientSettings), ST = Shim.require(main.StressTest) }
end
local function npcOf(ws, id) return ws.FollowerCity.Characters:FindFirstChild("Follower_" .. tostring(id)) end
local function npcCount(ws) return #ws.FollowerCity.Characters:GetChildren() end
local function rootOf(model) return model:FindFirstChild("HumanoidRootPart") end
local function sole(model)
  local lo = 1e9
  for _, n in ipairs({ "LeftFoot", "RightFoot" }) do
    local f = model:FindFirstChild(n)
    lo = math.min(lo, f.Position.Y - f.Size.Y / 2)
  end
  return lo
end
local function countLog(kind, value)
  local n = 0
  for _, v in ipairs(Shim.roblox.log[kind]) do if v == value then n = n + 1 end end
  return n
end
local function userSetup(users) -- for the "preload" argument of start()
  return function() for name, id in pairs(users) do Shim.roblox.users[name:lower()] = id end end
end

----------------------------------------------------------------------
if should("avatars") then
  section("15. characters: real avatars, plain characters, caching, placement")
  local db = newDb()
  local plain = addRow(db, "plain_a", { style = 1 })
  local real = addRow(db, "real_b", { style = 2, roblox = "Roblox" })
  local byId = addRow(db, "id_c", { style = 3, rid = 156 })
  local ghost = addRow(db, "ghost_d", { style = 4, roblox = "NoSuchUserXyz" })
  local twin = addRow(db, "twin_e", { style = 5, roblox = "roblox" })
  local both = addRow(db, "both_f", { style = 6, roblox = "Roblox", rid = 156 })
  local main, ws = start(db)
  local M = mods(main)
  Shim.advance(20)
  check("one character per house", npcCount(ws) == 6, npcCount(ws))
  check("plain follower: default character", npcOf(ws, plain.id) and Shim.avatarOf(npcOf(ws, plain.id)) == nil and npcOf(ws, plain.id):GetAttribute("RealAvatar") == false)
  check("username given: that user's real avatar (user 1)", Shim.avatarOf(npcOf(ws, real.id)) == 1 and npcOf(ws, real.id):GetAttribute("RealAvatar") == true)
  check("same Roblox user, other capitalization: same avatar", Shim.avatarOf(npcOf(ws, twin.id)) == 1)
  check("user id given: that avatar (user 156)", Shim.avatarOf(npcOf(ws, byId.id)) == 156)
  check("id AND name given: the id wins", Shim.avatarOf(npcOf(ws, both.id)) == 156)
  check("unknown username: plain character for now", npcOf(ws, ghost.id) and Shim.avatarOf(npcOf(ws, ghost.id)) == nil)
  local upper = npcOf(ws, real.id):FindFirstChild("UpperTorso")
  check("the real avatar's colors come from Roblox", upper and upper.Color == Shim.avatarColor(1))
  check("the real avatar has its face", npcOf(ws, real.id).Head:FindFirstChild("face") ~= nil)
  check("the plain character gets a face too", npcOf(ws, plain.id).Head:FindFirstChild("face") ~= nil)

  check("name lookups: Roblox once (cached for the twin), NoSuchUserXyz once; none for id-only followers",
    #Shim.roblox.log.userId == 2 and countLog("userId", "Roblox") == 1 and countLog("userId", "NoSuchUserXyz") == 1 and countLog("userId", "roblox") == 0, #Shim.roblox.log.userId)
  check("avatar descriptions fetched once per Roblox user (cache): users 1 and 156 only",
    #Shim.roblox.log.description == 2 and countLog("description", 1) == 1 and countLog("description", 156) == 1, #Shim.roblox.log.description)
  check("the failure was explained", Shim.hasOutput("Could not load the Roblox avatar of @ghost_d", "W") and Shim.hasOutput("trying again in about 1 minute", "W"))
  check("the ready report is printed", Shim.hasOutput("Characters ready: 4 with a real Roblox avatar, 2 plain.", "P") or Shim.hasOutput("Characters ready: 4 with a real Roblox avatar, 2 plain", "P"))

  -- placement next to the house, facing the street, feet on the lawn
  local okPos, okFace, okFeet, okAnchor, okHum, okClick, okTag, okAttrs, okFolder = true, true, true, true, true, true, true, true, true
  for _, row in ipairs(db.rows) do
    local h = houseByPlot(ws, row.plot_number)
    local m = npcOf(ws, row.id)
    local spot = h:FindFirstChild("NpcSpot")
    local r = rootOf(m)
    if not (near(r.Position.X, spot.Position.X, 1e-6) and near(r.Position.Z, spot.Position.Z, 1e-6)) then okPos = false end
    if not (near(r.CFrame.LookVector.X, spot.CFrame.LookVector.X, 1e-6) and near(r.CFrame.LookVector.Z, spot.CFrame.LookVector.Z, 1e-6)) then okFace = false end
    if not near(sole(m), spot.Position.Y - spot.Size.Y / 2 + 0.03, 0.01) then okFeet = false end
    local anchoredOthers = 0
    for _, d in ipairs(m:GetDescendants()) do if d._class == "Part" and d.Name ~= "HumanoidRootPart" and d.Anchored then anchoredOthers = anchoredOthers + 1 end end
    if not (r.Anchored and anchoredOthers == 0) then okAnchor = false end
    local hum = m:FindFirstChildOfClass("Humanoid")
    if not (hum.DisplayDistanceType == Enum.HumanoidDisplayDistanceType.None and hum.HealthDisplayType == Enum.HumanoidHealthDisplayType.AlwaysOff
      and hum:FindFirstChildOfClass("Animator") ~= nil and m.PrimaryPart == r) then okHum = false end
    local det = m:FindFirstChild("InfoClick")
    if not (det and det.MaxActivationDistance == 200 and det._class == "ClickDetector") then okClick = false end
    if not (game:GetService("CollectionService"):HasTag(m, "FollowerCharacter") or m:HasTag("FollowerCharacter")) then okTag = false end
    if not (m:GetAttribute("FollowerId") == row.id and m:GetAttribute("IsFollowerCharacter") == true and m.Name == "Follower_" .. row.id) then okAttrs = false end
    if m.Parent ~= ws.FollowerCity.Characters or m.ModelStreamingMode ~= Enum.ModelStreamingMode.Atomic then okFolder = false end
  end
  check("each character stands at its house's NPC spot", okPos)
  check("each character faces the street like its house", okFace)
  check("feet are 0.03 above the lawn", okFeet)
  check("only the root part is anchored", okAnchor)
  check("name tag and health bar hidden, Animator present, PrimaryPart set", okHum)
  check("every character has a click detector (200 studs)", okClick)
  check("every character carries the FollowerCharacter tag", okTag)
  check("name, attributes and folder", okAttrs and okFolder)
  check("characters folder tells the client how far to animate", ws.FollowerCity.Characters:GetAttribute("AnimationDistance") == 160)
  check("privacy: no Roblox names or ids on any character or house", #robloxLeaks(ws.FollowerCity) == 0, robloxLeaks(ws.FollowerCity)[1])
  noThreadErrors("avatars basic")

  -- retry schedule 60 s / 5 min / 30 min / 2 h; the plain character stays (no flicker); success swaps it
  local ghostModel = npcOf(ws, ghost.id)
  local ghostPos = rootOf(ghostModel).Position
  Shim.roblox.users["nosuchuserxyz"] = 777
  Shim.advance(30) -- t = 50
  check("no second try before a minute has passed", countLog("userId", "NoSuchUserXyz") == 1 and npcOf(ws, ghost.id) == ghostModel)
  Shim.advance(20) -- t = 70
  check("a minute later it tries again and the real avatar replaces the plain one", countLog("userId", "NoSuchUserXyz") == 2 and Shim.avatarOf(npcOf(ws, ghost.id)) == 777, countLog("userId", "NoSuchUserXyz"))
  check("the old plain character is gone, still exactly one character for that follower", ghostModel.Parent == nil and npcCount(ws) == 6)
  check("the new real character is placed at the same spot", near(rootOf(npcOf(ws, ghost.id)).Position.X, ghostPos.X, 1e-6) and near(rootOf(npcOf(ws, ghost.id)).Position.Z, ghostPos.Z, 1e-6))
  noThreadErrors("avatars retry")

  -- a user that never exists: tries at about 0 s, 1 min, 6 min, 36 min, 2 h 36 min
  db = newDb()
  local forever = addRow(db, "forever_g", { roblox = "ForeverMissing" })
  main, ws = start(db)
  Shim.advance(30)
  local function tries() return countLog("userId", "ForeverMissing") end
  local plainModel = npcOf(ws, forever.id)
  check("try 1 right away, plain character placed", tries() == 1 and plainModel ~= nil)
  Shim.advance(28); check("t=58: still 1 try", tries() == 1, tries())
  Shim.advance(8); check("t=66: 2 tries", tries() == 2, tries())
  Shim.advance(289); check("t=355: still 2 tries", tries() == 2, tries())
  Shim.advance(15); check("t=370: 3 tries", tries() == 3, tries())
  Shim.advance(1780); check("t=2150: still 3 tries", tries() == 3, tries())
  Shim.advance(25); check("t=2175: 4 tries", tries() == 4, tries())
  Shim.advance(7175); check("t=9350: still 4 tries", tries() == 4, tries())
  Shim.advance(30); check("t=9380: 5 tries", tries() == 5, tries())
  check("the same plain character stood there the whole time (no flicker)", npcOf(ws, forever.id) == plainModel and plainModel.Parent ~= nil)
  check("only the first two failures are shown as warnings", Shim.countOutput("Could not load the Roblox avatar of @forever_g") == 2, Shim.countOutput("Could not load the Roblox avatar of @forever_g"))
  noThreadErrors("avatars backoff")
end


----------------------------------------------------------------------
if should("avatars2") then
  section("16. characters: how many at once, nearest house first, rate limits, odd answers, updates")
  local function realCountOf(ws, db, base)
    local n = 0
    for _, row in ipairs(db.rows) do
      local m = npcOf(ws, row.id)
      local idx = tonumber(row.display_name:match("^%a+(%d+)_x$"))
      if m and idx and Shim.avatarOf(m) == base + idx then n = n + 1 end
    end
    return n
  end
  local function manyUsers(n, prefix, base)
    local db, users = newDb(), {}
    for i = 1, n do
      addRow(db, prefix:lower() .. i .. "_x", { style = (i % 6) + 1, roblox = prefix .. i })
      users[prefix .. i] = base + i
    end
    return db, users
  end

  -- how many load at the same time
  for _, case in ipairs({ { 1, 1 }, { 2, 2 }, { 99, 4 }, { 0, 1 }, { "many", 2 }, { 2.7, 2 } }) do
    local db, users = manyUsers(12, "Real", 3000)
    local main, ws = start(db, { AvatarLoadsAtOnce = case[1] }, userSetup(users))
    Shim.advance(120)
    check(string.format("AvatarLoadsAtOnce = %s: never more than %d Roblox calls at the same moment", tostring(case[1]), case[2]),
      Shim.roblox.maxActive == case[2], Shim.roblox.maxActive)
    check(string.format("AvatarLoadsAtOnce = %s: all 12 followers still get their own avatar", tostring(case[1])), realCountOf(ws, db, 3000) == 12, realCountOf(ws, db, 3000))
    noThreadErrors("throttle " .. tostring(case[1]))
  end

  -- the house nearest to a player is done first
  do
    local db, users = manyUsers(30, "Near", 4000)
    local main, ws = start(db, nil, userSetup(users))
    local player = Shim.addPlayer("watcher")
    local target = mods(main).CL.plotInfo(25).root.Position
    local where = Vector3.new(target.X + 5, target.Y + 3, target.Z + 5)
    Shim.spawnCharacter(player, where)
    Shim.advance(90)
    local expected = {}
    for _, row in ipairs(db.rows) do
      local h = houseByPlot(ws, row.plot_number)
      expected[#expected + 1] = { name = "Near" .. row.display_name:match("^near(%d+)_x$"), score = (h.PrimaryPart.Position - where).Magnitude + row.plot_number * 0.001 }
    end
    table.sort(expected, function(a, b) return a.score < b.score end)
    local okOrder = true
    for i = 1, 10 do if Shim.roblox.log.userId[i] ~= expected[i].name then okOrder = false end end
    check("with a player in the city, the 10 nearest houses are served first, nearest first", okOrder,
      table.concat({ tostring(Shim.roblox.log.userId[1]), tostring(Shim.roblox.log.userId[2]), tostring(Shim.roblox.log.userId[3]) }, ",") .. " vs " .. expected[1].name .. "," .. expected[2].name .. "," .. expected[3].name)
    check("...and everybody gets served in the end", realCountOf(ws, db, 4000) == 30)
    noThreadErrors("nearest first")

    db, users = manyUsers(12, "Plain", 4500)
    main, ws = start(db, nil, userSetup(users))
    Shim.advance(60)
    local okLow = true
    for i = 1, 12 do if Shim.roblox.log.userId[i] ~= "Plain" .. i then okLow = false end end
    check("with nobody in the game, the lowest plot number goes first", okLow, tostring(Shim.roblox.log.userId[1]))
  end

  -- Roblox says "too many requests": everybody waits a minute
  do
    local db, users = manyUsers(6, "Rate", 5000)
    local calls = 0
    local main, ws = start(db, nil, function(m)
      userSetup(users)(m)
      Shim.roblox.fail.userId = function()
        calls = calls + 1
        if calls <= 2 then return "HTTP 429 (Too Many Requests)" end
      end
    end)
    Shim.advance(50)
    check("the first two calls were refused (429) and then nothing more was asked for a while", calls == 2 and #Shim.roblox.log.userId == 2, calls)
    check("the two refused followers already have plain characters; nobody else has one yet", npcCount(ws) == 2, npcCount(ws))
    check("the refusal is explained", Shim.hasOutput("Too Many Requests", "W"))
    Shim.advance(75)
    check("after the pause everybody gets a real avatar", realCountOf(ws, db, 5000) == 6, realCountOf(ws, db, 5000))
    noThreadErrors("rate limit")
  end

  -- strange answers from Roblox never crash anything
  do
    local cases = {
      { "user id is not a number", function() Shim.roblox.fail.userId = function() return { ret = "banana" } end end },
      { "user id is negative", function() Shim.roblox.fail.userId = function() return { ret = -5 } end end },
      { "user id request returns nothing", function() Shim.roblox.fail.userId = function() return { ret = nil } end end },
      { "avatar description is a number", function() Shim.roblox.fail.description = function() return { ret = 42 } end end },
      { "avatar description is the wrong kind of object", function() Shim.roblox.fail.description = function() return { ret = Instance.new("Part") } end end },
      { "avatar description request fails", function() Shim.roblox.fail.description = function() return "HTTP 500 (Internal Server Error)" end end },
      { "character is a string", function() Shim.roblox.fail.model = function(d) if rawget(d, "_avatarUserId") then return { ret = "nope" } end end end },
      { "character is an empty model", function() Shim.roblox.fail.model = function(d) if rawget(d, "_avatarUserId") then return { ret = Instance.new("Model") } end end end },
      { "character request fails", function() Shim.roblox.fail.model = function(d) if rawget(d, "_avatarUserId") then return "Unable to load" end end end },
    }
    for _, case in ipairs(cases) do
      local db = newDb()
      local plainRow = addRow(db, "odd_plain")
      local realRow = addRow(db, "odd_real", { roblox = "Roblox" })
      local main, ws = start(db, nil, function() case[2]() end)
      Shim.advance(20)
      local m = npcOf(ws, realRow.id)
      check("odd answer (" .. case[1] .. "): the follower gets a plain character instead", m ~= nil and Shim.avatarOf(m) == nil and npcOf(ws, plainRow.id) ~= nil, m and "plain" or "none")
      noThreadErrors("odd answer: " .. case[1])
    end
  end

  -- Roblox's character maker is completely broken, then repaired
  do
    local db = newDb()
    for i = 1, 5 do addRow(db, "broken" .. i .. "_x", { roblox = (i % 2 == 0) and "Roblox" or nil }) end
    local main, ws = start(db, nil, function() Shim.roblox.fail.model = function() return "CreateHumanoidModelFromDescriptionAsync is not available" end end)
    Shim.advance(30)
    check("nothing can be made: no characters, but the houses are all there", npcCount(ws) == 0 and houseCount(ws) == 5)
    check("the plain-character problem is reported once, not once per follower", Shim.countOutput("Could not make the plain default character") == 1, Shim.countOutput("Could not make the plain default character"))
    Shim.roblox.fail.model = nil
    Shim.advance(70)
    check("when Roblox works again the characters appear by themselves", npcCount(ws) == 5, npcCount(ws))
    noThreadErrors("broken maker")
  end

  -- a house without a character spot (cannot happen with the built-in styles)
  do
    local db = newDb()
    local r1 = addRow(db, "nospot_a")
    local r2 = addRow(db, "nospot_b")
    local main, ws = start(db, nil, function(m)
      local FS = Shim.require(m.FollowerSync)
      FS.onHouseAdded(function(id, entry)
        if id == 1 then entry.model.NpcSpot:Destroy() end
      end)
    end)
    Shim.advance(20)
    check("no spot: no character for that house, the other house is fine", npcOf(ws, r1.id) == nil and npcOf(ws, r2.id) ~= nil)
    noThreadErrors("no spot")
  end

  -- switched off
  do
    local db = demoDb(4)
    local main, ws = start(db, { ShowCharacters = false })
    Shim.advance(20)
    check("ShowCharacters = false: no characters folder and no Roblox requests", ws.FollowerCity:FindFirstChild("Characters") == nil and #Shim.roblox.log.userId == 0 and #Shim.roblox.log.model == 0)
    check("...and the log says so", Shim.hasOutput("Characters are turned off", "P"))
    check("...houses can still be clicked", houseByPlot(ws, 1):FindFirstChild("InfoClick") ~= nil)
    noThreadErrors("characters off")
  end

  -- followers change while the game runs
  do
    local db = newDb()
    local a = addRow(db, "swap_a")
    local b = addRow(db, "swap_b", { roblox = "Roblox" })
    local c = addRow(db, "swap_c")
    local main, ws = start(db)
    Shim.advance(10)
    local npcA, npcB, npcC = npcOf(ws, a.id), npcOf(ws, b.id), npcOf(ws, c.id)
    check("start: plain, real, plain", npcCount(ws) == 3 and Shim.avatarOf(npcA) == nil and Shim.avatarOf(npcB) == 1 and Shim.avatarOf(npcC) == nil)
    local modelCalls = #Shim.roblox.log.model

    a.display_name = "swap_a2"
    Shim.advance(60)
    check("renamed: the same character stays, no new Roblox requests", npcOf(ws, a.id) == npcA and #Shim.roblox.log.model == modelCalls and #Shim.roblox.log.userId == 1)

    a.roblox_username = "ROBLOX"
    Shim.advance(60)
    local newA = npcOf(ws, a.id)
    check("got a Roblox name that another follower already uses: swapped to that avatar from the cache", Shim.avatarOf(newA) == 1 and newA ~= npcA and npcA.Parent == nil
      and #Shim.roblox.log.userId == 1 and #Shim.roblox.log.description == 1, #Shim.roblox.log.userId)
    check("still one character per follower", npcCount(ws) == 3)

    b.roblox_user_id = 156
    Shim.advance(60)
    local newB = npcOf(ws, b.id)
    check("a user id was added: that avatar is used (name lookup not needed)", Shim.avatarOf(newB) == 156 and newB ~= npcB and #Shim.roblox.log.userId == 1 and #Shim.roblox.log.description == 2)

    c.hidden = true
    Shim.advance(60)
    check("hidden: house and character are both gone", npcOf(ws, c.id) == nil and npcCount(ws) == 2 and houseByPlot(ws, c.plot_number) == nil)
    c.hidden = false
    Shim.advance(60)
    check("shown again: both come back", npcOf(ws, c.id) ~= nil and npcOf(ws, c.id) ~= npcC and houseByPlot(ws, c.plot_number) ~= nil)

    local before = npcOf(ws, b.id)
    b.house_style = 6
    Shim.advance(60)
    local after = npcOf(ws, b.id)
    local spotB = houseByPlot(ws, b.plot_number):FindFirstChild("NpcSpot")
    check("new house style: house rebuilt, the same avatar stands at the new house", after ~= before and Shim.avatarOf(after) == 156 and near(rootOf(after).Position.X, spotB.Position.X) and near(rootOf(after).Position.Z, spotB.Position.Z))
    check("...and without asking Roblox for the description again", #Shim.roblox.log.description == 2)

    local pa, pc = a.plot_number, c.plot_number
    a.plot_number, c.plot_number = pc, pa
    Shim.advance(60)
    local okSwap = true
    for _, row in ipairs({ a, c }) do
      local spot = houseByPlot(ws, row.plot_number):FindFirstChild("NpcSpot")
      local m = npcOf(ws, row.id)
      if not (m and near(rootOf(m).Position.X, spot.Position.X) and near(rootOf(m).Position.Z, spot.Position.Z)) then okSwap = false end
    end
    check("two followers swap plots: each character moves with its house", okSwap)

    table.remove(db.rows, 1) -- a row deleted for good
    Shim.advance(60)
    check("row deleted: character removed too", npcOf(ws, a.id) == nil and npcCount(ws) == 2, npcCount(ws))
    check("stats are consistent", Shim.require(main.Characters).getStats().real + Shim.require(main.Characters).getStats().plain == 2)
    check("privacy: nothing about Roblox on any house or character", #robloxLeaks(ws.FollowerCity) == 0)
    noThreadErrors("changes")
  end
end


----------------------------------------------------------------------
-- Phase 3: click card, messages, homes, districts, screen script
----------------------------------------------------------------------
local function pgui(pl) return pl.PlayerGui:FindFirstChild("FollowerCityGui") end
local function cardOf(pl) return pgui(pl):FindFirstChild("InfoCard") end
local function cardField(pl, name) return cardOf(pl):FindFirstChild(name).Text end
local function toastFrame(pl) return pgui(pl):FindFirstChild("Toast") end
local function toastText(pl) return toastFrame(pl):FindFirstChild("Text").Text end
local function keyCount(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end
local function shown(entry) return entry and entry.args[1] end

if should("interact") then
  section("17. clicking a house or a character: the info card, messages and the click limit")
  local db = newDb()
  local a = addRow(db, "card_a", { style = 3, created = "2026-03-05T08:00:00+00:00" })
  local b = addRow(db, "card_b", { style = 1, roblox = "Roblox", rid = 1 })
  local c = addRow(db, "card_c", { style = 6, created = "garbage" })
  local main, ws = start(db)
  local M = mods(main)
  Shim.advance(20)
  local houseA = houseByPlot(ws, a.plot_number)
  local p = Shim.addPlayer("visitor")
  Shim.spawnCharacter(p, houseA:GetPivot().Position + Vector3.new(0, 4, 30))
  Shim.advance(1)

  check("the player got the screen script", pgui(p) ~= nil and pgui(p).ResetOnSpawn == false and pgui(p):FindFirstChild("CityClient") ~= nil)
  check("the card and the message bar exist and start hidden", cardOf(p) ~= nil and cardOf(p).Visible == false and toastFrame(p) ~= nil and toastFrame(p).Visible == false)
  local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("FollowerCityRemotes")
  local names = {}
  for _, r in ipairs(remotes:GetChildren()) do names[#names + 1] = r.Name .. ":" .. r._class end
  table.sort(names)
  check("only two channels exist, both server -> player", table.concat(names, ",") == "ShowHouse:RemoteEvent,Toast:RemoteEvent", table.concat(names, ","))
  check("nobody listens on the server side (a player's computer can not talk to the server here)",
    #Shim.signalOf(remotes.ShowHouse, "OnServerEvent")._conns == 0 and #Shim.signalOf(remotes.Toast, "OnServerEvent")._conns == 0)
  check("3 houses + 3 characters = 6 click detectors", Shim.count(ws.FollowerCity, "ClickDetector") == 6, Shim.count(ws.FollowerCity, "ClickDetector"))

  local det = Shim.click(p, houseA)
  check("a click on the house reaches its click detector", det ~= nil and det.Name == "InfoClick" and det.Parent == houseA)
  Shim.advance(0.5)
  local sent = Shim.remotesSentTo(p, "ShowHouse")
  check("one card was sent, to the clicker only", #sent == 1 and sent[1].all == false, #sent)
  local pl = shown(sent[1]) or {}
  check("the card holds exactly five things: name, joined, plot, style, mine", keyCount(pl) == 5 and pl.name == "@card_a" and pl.joined == "Mar 5, 2026"
    and pl.plot == a.plot_number and pl.style == M.HB.STYLE_NAMES[3] and pl.mine == false, pl.name)
  check("the card is on the player's screen with the right words", cardOf(p).Visible == true and cardField(p, "Name") == "@card_a" and cardField(p, "Joined") == "Mar 5, 2026"
    and cardField(p, "Plot") == "#" .. a.plot_number and cardField(p, "Style") == "Townhouse" and cardField(p, "Mine") == "YOUR HOUSE" and cardOf(p):FindFirstChild("Mine").Visible == false)
  check("the card slid up into view", cardOf(p).Position.Y.Scale == 1 and cardOf(p).Position.Y.Offset == -24 and cardOf(p).Position.X.Scale == 0.5)
  Shim.advance(15)
  check("the card closes by itself after 15 seconds", cardOf(p).Visible == false)

  -- click limit: 4 per second per player
  local before = #Shim.remotesSentTo(p, "ShowHouse")
  Shim.click(p, houseA); Shim.click(p, houseA); Shim.click(p, houseA)
  check("three clicks in the same instant open one card", #Shim.remotesSentTo(p, "ShowHouse") == before + 1)
  Shim.advance(0.3)
  Shim.click(p, houseA)
  check("a click 0.3 s later is accepted again", #Shim.remotesSentTo(p, "ShowHouse") == before + 2)

  -- character click: same card, still no Roblox details
  Shim.advance(20)
  local npcB = npcOf(ws, b.id)
  Shim.click(p, npcB:FindFirstChild("Head"))
  Shim.advance(0.5)
  local sentB = Shim.remotesSentTo(p, "ShowHouse")
  local plB = shown(sentB[#sentB]) or {}
  check("clicking a character (its head) shows that follower's card", plB.name == "@card_b" and plB.plot == b.plot_number and plB.style == M.HB.STYLE_NAMES[1], plB.name)
  local leak = false
  for k, v in pairs(plB) do
    local text = tostring(v):lower()
    if text:find("roblox", 1, true) or tostring(v) == "1" and k ~= "plot" then leak = true end
  end
  check("privacy: the card of a follower who gave a Roblox name has no Roblox name or id", not leak and keyCount(plB) == 5)
  Shim.advance(0.5)
  check("the screen shows the second card", cardField(p, "Name") == "@card_b" and cardOf(p).Visible == true)
  Shim.advance(20)
  Shim.click(p, houseByPlot(ws, c.plot_number))
  Shim.advance(0.5)
  check("a follower whose date is unreadable shows 'unknown' instead of breaking", cardField(p, "Joined") == "unknown", cardField(p, "Joined"))

  -- a later click while the first card is still waiting for its 15 seconds
  Shim.advance(20)
  Shim.click(p, houseA)
  Shim.advance(10)
  Shim.click(p, npcB:FindFirstChild("Head"))
  Shim.advance(5.5) -- 15.5 s after the first click
  check("a newer card is not closed by the older card's timer", cardOf(p).Visible == true and cardField(p, "Name") == "@card_b")
  Shim.advance(10)
  check("...it closes 15 s after the newer click", cardOf(p).Visible == false)

  -- the X button
  Shim.click(p, houseA)
  Shim.advance(1)
  Shim.fireSignal(cardOf(p):FindFirstChild("Close"), "Activated")
  Shim.advance(0.4)
  check("the X button closes the card", cardOf(p).Visible == false)

  -- too far away: the click does not even get that far
  p.Character:PivotTo(CFrame.new(900, 5, 900))
  local far, why = Shim.click(p, houseA)
  check("200+ studs away the click is not delivered (Roblox checks the distance)", far == nil and why == "too far away")
  p.Character:PivotTo(CFrame.new(houseA:GetPivot().Position + Vector3.new(0, 4, 30)))

  -- bad input must not break anything
  local count = #Shim.remotesSentTo(nil, "ShowHouse")
  Shim.advance(1)
  M.HI.onClick(nil, a.id); M.HI.onClick("hello", a.id); M.HI.onClick(42, a.id); M.HI.onClick(p, 99999); M.HI.onClick(p, nil); M.HI.onClick(p, "x")
  check("clicks with wrong or unknown values send nothing and cause no error", #Shim.remotesSentTo(nil, "ShowHouse") == count)
  noThreadErrors("click card")

  -- "YOUR HOUSE": a player whose Roblox name matches follower b
  local visitorCards = #Shim.remotesSentTo(p, "ShowHouse")
  local q = Shim.addPlayer("roblox", 1)
  Shim.spawnCharacter(q)
  Shim.advance(2)
  Shim.click(q, houseByPlot(ws, b.plot_number), { ignoreDistance = true })
  Shim.advance(0.5)
  local sentQ = Shim.remotesSentTo(q, "ShowHouse")
  check("the owner of the house gets mine=true on their own house", #sentQ == 1 and shown(sentQ[1]).mine == true and cardOf(q):FindFirstChild("Mine").Visible == true)
  Shim.advance(0.3)
  Shim.click(q, houseA, { ignoreDistance = true })
  Shim.advance(0.5)
  check("...and mine=false on someone else's house", shown(Shim.remotesSentTo(q, "ShowHouse")[2]).mine == false and cardOf(q):FindFirstChild("Mine").Visible == false)
  check("the other player's clicks sent nothing to the visitor (cards are private to the clicker)", #Shim.remotesSentTo(p, "ShowHouse") == visitorCards, #Shim.remotesSentTo(p, "ShowHouse") .. " vs " .. visitorCards)
  check("visitor never received a card meant for roblox", (function()
    for _, e in ipairs(Shim.remotesSentTo(p, "ShowHouse")) do if e.player ~= p or e.all then return false end end
    return true end)())

  -- short messages (toasts)
  Shim.advance(30)
  M.HI.toast(p, "Hello there")
  Shim.advance(0.5)
  check("a message appears on that player's screen only", toastFrame(p).Visible == true and toastText(p) == "Hello there" and toastFrame(q).Visible == false)
  Shim.advance(5)
  check("the message goes away by itself", toastFrame(p).Visible == false)
  M.HI.toastAll("Everyone: hi")
  Shim.advance(0.5)
  check("toastAll reaches every player", toastText(p) == "Everyone: hi" and toastText(q) == "Everyone: hi" and toastFrame(q).Visible == true)
  Shim.advance(6)
  M.HI.toast(p, string.rep("x", 300))
  Shim.advance(0.5)
  check("a 300-letter message is cut to 140 letters", #toastText(p) == 140 and #Shim.remotesSentTo(p, "Toast")[#Shim.remotesSentTo(p, "Toast")].args[1] == 140)
  Shim.advance(6)
  local beforeBadToast = #Shim.remotesSentTo(p, "Toast")
  M.HI.toast(p, 42); M.HI.toast(p, nil); M.HI.toast(p, {}); M.HI.toast(nil, "x"); M.HI.toastAll(nil); M.HI.toast(p, "")
  Shim.advance(1)
  check("messages that are not text show nothing, send nothing, and break nothing", toastFrame(p).Visible == false and #Shim.remotesSentTo(p, "Toast") == beforeBadToast)
  -- six at once: the screen keeps the first one showing and at most four waiting (the oldest waiting one is dropped)
  for i = 1, 6 do M.HI.toast(p, "m" .. i) end
  Shim.advance(0.5)
  check("queue: first message shows at once", toastText(p) == "m1", toastText(p))
  Shim.advance(5.5)
  check("queue: next is m3 (m2 was dropped because only 4 can wait)", toastText(p) == "m3", toastText(p))
  Shim.advance(5.35); check("queue: m4", toastText(p) == "m4", toastText(p))
  Shim.advance(5.35); check("queue: m5", toastText(p) == "m5", toastText(p))
  Shim.advance(5.35); check("queue: m6", toastText(p) == "m6", toastText(p))
  Shim.advance(6)
  check("queue: then the bar is empty again", toastFrame(p).Visible == false)
  noThreadErrors("messages")

  -- a house that is rebuilt or deleted
  a.house_style = 5
  Shim.advance(50)
  Shim.click(p, houseByPlot(ws, a.plot_number), { ignoreDistance = true })
  Shim.advance(0.5)
  local last = shown(Shim.remotesSentTo(p, "ShowHouse")[#Shim.remotesSentTo(p, "ShowHouse")])
  check("after a style change the new house shows the new style", last.name == "@card_a" and last.style == M.HB.STYLE_NAMES[5], last.style)
  check("still exactly one click detector per house and per character", Shim.count(ws.FollowerCity, "ClickDetector") == 6)
  table.remove(db.rows, 3)
  Shim.advance(50)
  check("a deleted follower leaves no click detector behind", Shim.count(ws.FollowerCity, "ClickDetector") == 4, Shim.count(ws.FollowerCity, "ClickDetector"))
  noThreadErrors("click card, changes")

  -- no @ when the prefix is switched off
  local db2 = newDb(); addRow(db2, "plain_p")
  local main2, ws2 = start(db2, { SignPrefix = "" })
  Shim.advance(20)
  local p2 = Shim.addPlayer("v2"); Shim.spawnCharacter(p2)
  Shim.click(p2, houseByPlot(ws2, 1), { ignoreDistance = true })
  Shim.advance(0.5)
  check("SignPrefix = '' : the card shows the name without @", shown(Shim.remotesSentTo(p2, "ShowHouse")[1]).name == "plain_p")

  -- the screen script is missing (someone forgot to import it)
  local db3 = newDb(); addRow(db3, "nogui_q")
  local main3, ws3 = start(db3, nil, function(m) m.FollowerCityGui:Destroy() end)
  Shim.advance(20)
  local p3 = Shim.addPlayer("v3"); Shim.spawnCharacter(p3)
  Shim.advance(2)
  Shim.click(p3, houseByPlot(ws3, 1), { ignoreDistance = true })
  Shim.advance(1)
  check("without the screen script: a clear warning, no crash, the city still works", Shim.hasOutput("FollowerCityGui is missing", "W") and houseCount(ws3) == 1 and #Shim.errors == 0, Shim.errors[1])
  check("...and the player simply gets no screen items", pgui(p3) == nil)
end


if should("homes") then
  section("18. a player who is a follower starts at their own house")
  local db = newDb()
  local f1 = addRow(db, "home_a")                                         -- plot 1
  local f2 = addRow(db, "home_b", { roblox = "Builderman" })              -- plot 2
  local f3 = addRow(db, "home_c", { rid = 4242 })                         -- plot 3
  local f4 = addRow(db, "home_d", { roblox = "SharedName" })              -- plot 4
  local f5 = addRow(db, "home_e", { roblox = "sharedname" })              -- plot 5: same name, higher plot
  local f6 = addRow(db, "home_f", { roblox = "NameOnlyX", rid = 777 })    -- plot 6
  local f7 = addRow(db, "home_g", { roblox = "Dup" })                     -- plot 7: found by name
  local f8 = addRow(db, "home_h", { rid = 999 })                          -- plot 8: found by id
  local main, ws = start(db)
  local M = mods(main)
  local early = Shim.addPlayer("EarlyBuilder")  -- joins before the first sync has built any house
  Shim.spawnCharacter(early)
  Shim.advance(1)
  check("before the first sync nothing is known yet: the player simply stands in the town square", pgui(early):GetAttribute("HomePlot") == nil
    and math.abs(early.Character.HumanoidRootPart.Position.X) < 1 and math.abs(early.Character.HumanoidRootPart.Position.Z - 12) < 1)
  Shim.advance(20)

  local function stand(plot, character)
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local root = character:FindFirstChild("HumanoidRootPart")
    if not humanoid or not root then return nil end -- a character that was already removed from the game
    local lift = math.max(3, humanoid.HipHeight + root.Size.Y / 2) + 0.5
    return M.CL.homeStand(plot) * CFrame.new(0, lift, 0)
  end
  local function at(character, plot)
    local goal = stand(plot, character)
    if not goal then return false end
    local want = goal.Position
    local got = character.HumanoidRootPart.Position
    return near(got.X, want.X, 0.05) and near(got.Y, want.Y, 0.05) and near(got.Z, want.Z, 0.05)
  end
  local function atSpawn(character)
    local pos = character.HumanoidRootPart.Position
    return math.abs(pos.X) < 1 and math.abs(pos.Z - 12) < 1
  end
  local function joinAs(name, id)
    local pl = Shim.addPlayer(name, id)
    local ch = Shim.spawnCharacter(pl)
    Shim.advance(1)
    return pl, ch
  end
  local function homeOf(pl) return pgui(pl):GetAttribute("HomePlot") end

  local p2, c2 = joinAs("BUILDERMAN") -- other capitalization
  check("Roblox name matches (any capitalization): the player's screen knows plot 2, the name and that it should glow",
    homeOf(p2) == f2.plot_number and pgui(p2):GetAttribute("HomeName") == "@home_b" and pgui(p2):GetAttribute("HomeHighlight") == true)
  check("...and the character stands in front of that house", at(c2, f2.plot_number))
  local toHouse = (M.CL.plotInfo(f2.plot_number).center - c2.HumanoidRootPart.Position)
  toHouse = Vector3.new(toHouse.X, 0, toHouse.Z).Unit
  check("...looking at it", c2.HumanoidRootPart.CFrame.LookVector:Dot(toHouse) > 0.99, c2.HumanoidRootPart.CFrame.LookVector:Dot(toHouse))
  local flat = M.CL.plotInfo(f2.plot_number).center - c2.HumanoidRootPart.Position
  check("...about 21 studs from the middle of the plot (on the sidewalk)", near(Vector3.new(flat.X, 0, flat.Z).Magnitude, 21, 0.05), Vector3.new(flat.X, 0, flat.Z).Magnitude)
  check("the early builder found their house after the first sync too (only matches by name were set up for others)", homeOf(early) == nil)

  local p3, c3 = joinAs("someone", 4242)
  check("Roblox user id matches", homeOf(p3) == f3.plot_number and at(c3, f3.plot_number))
  local p4, c4 = joinAs("sharedNAME")
  check("two followers with the same Roblox name: the lower plot wins", homeOf(p4) == f4.plot_number and at(c4, f4.plot_number))
  local p6, c6 = joinAs("NameOnlyX", 111)
  check("name matches even when the id is unknown", homeOf(p6) == f6.plot_number and at(c6, f6.plot_number))
  local p6b, c6b = joinAs("another", 777)
  check("id matches even when the name differs", homeOf(p6b) == f6.plot_number and at(c6b, f6.plot_number))
  local p8, c8 = joinAs("Dup", 999)
  check("name says plot 7, id says plot 8: the id wins", homeOf(p8) == f8.plot_number and at(c8, f8.plot_number), homeOf(p8))
  local ps, cs = joinAs("stranger")
  check("a player who is not a follower: no house, stays in the town square", homeOf(ps) == nil and atSpawn(cs) and pgui(ps):GetAttribute("HomeName") == nil and pgui(ps):GetAttribute("HomeHighlight") == nil)

  -- privacy: nothing about the link "this Roblox account = this Instagram name" is stored on anything the other players receive
  local leakers = {}
  for _, pl in ipairs(game:GetService("Players"):GetChildren()) do
    if next(pl._attrs) ~= nil then leakers[#leakers + 1] = pl.Name end
    if pl.Character and next(pl.Character._attrs) ~= nil then leakers[#leakers + 1] = pl.Name .. "'s character" end
  end
  check("privacy: no player and no character carries any attribute (everything goes to the owner's own screen)", #leakers == 0, leakers[1])
  check("privacy: the Workspace (everyone's view of the city) mentions no Roblox name or id", #robloxLeaks(ws) == 0, robloxLeaks(ws)[1])

  -- respawn: back in front of the house, not in the town square
  local r1 = Shim.respawn(p2)
  Shim.advance(1)
  check("after dying and respawning the player is taken home again", at(p2.Character, f2.plot_number) and p2.Character ~= c2)

  -- walking away is respected
  p2.Character:PivotTo(CFrame.new(300, 5, 300))
  Shim.advance(120) -- several syncs
  local posAway = p2.Character.HumanoidRootPart.Position
  check("a player who walked away is NOT dragged home by later syncs", near(posAway.X, 300, 0.01) and near(posAway.Z, 300, 0.01), posAway.X)

  -- a house that appears while the player is already standing in the town square
  local pl, cl = joinAs("Latecomer")
  check("no house yet: stays in the square", homeOf(pl) == nil and atSpawn(cl))
  local late = addRow(db, "late_i", { roblox = "Latecomer" })
  Shim.advance(70)
  check("the house appears later: the waiting player is taken there", houseByPlot(ws, late.plot_number) ~= nil and homeOf(pl) == late.plot_number and at(cl, late.plot_number), homeOf(pl))
  cl:PivotTo(cl:GetPivot() * CFrame.new(3, 0, 0))
  local moved = cl.HumanoidRootPart.Position
  Shim.advance(120)
  check("...and only once: later syncs leave them where they are", near(cl.HumanoidRootPart.Position.X, moved.X, 0.01) and near(cl.HumanoidRootPart.Position.Z, moved.Z, 0.01))

  -- late house, but the player already walked off
  local pw, cw = joinAs("Wanderer")
  cw:PivotTo(CFrame.new(250, 5, -250))
  local lost = addRow(db, "wander_j", { roblox = "Wanderer" })
  Shim.advance(70)
  check("a player who already walked away keeps their place, but their house is marked (glow)", homeOf(pw) == lost.plot_number and near(cw.HumanoidRootPart.Position.X, 250, 0.01) and near(cw.HumanoidRootPart.Position.Z, -250, 0.01))

  -- hiding and showing the follower
  lost.hidden = true
  Shim.advance(70)
  check("house hidden by the admin: the marker is removed from the player's screen", homeOf(pw) == nil and pgui(pw):GetAttribute("HomeName") == nil and pgui(pw):GetAttribute("HomeHighlight") == nil)
  lost.hidden = false
  Shim.advance(70)
  check("house visible again: the marker returns", homeOf(pw) == lost.plot_number)
  check("...without moving the player", near(cw.HumanoidRootPart.Position.X, 250, 0.01))
  -- changing the Roblox name in the admin site
  f2.roblox_username = "SomebodyNew"
  Shim.advance(70)
  check("the follower's Roblox name was changed: the old player loses the marker", homeOf(p2) == nil)
  local pn, cn = joinAs("somebodynew")
  check("...and the new name gets it", homeOf(pn) == f2.plot_number and at(cn, f2.plot_number))
  check("the style of a house can change without losing the marker", (function()
    f2.house_style = 4
    Shim.advance(70)
    return homeOf(pn) == f2.plot_number end)())
  noThreadErrors("homes")

  -- a player leaves or respawns while the game waits for the city to load around them (StreamingEnabled)
  Shim.roblox.latency.stream = 1
  local logBefore = #Shim.roblox.log.stream
  local pq, cq = Shim.addPlayer("Builderman"), nil
  f2.roblox_username = "Builderman"
  Shim.advance(70)
  cq = Shim.spawnCharacter(pq)
  Shim.advance(0.2)
  Shim.removePlayer(pq)
  Shim.advance(3)
  check("a player who leaves while the area loads: nothing happens, no error", #Shim.errors == 0 and #Shim.roblox.log.stream > logBefore, Shim.errors[1])
  local pr = Shim.addPlayer("Builderman")
  local c1 = Shim.spawnCharacter(pr)
  Shim.advance(0.3)
  local c2b = Shim.respawn(pr) -- respawns while the first move is still waiting
  Shim.advance(4)
  check("respawning while the area loads: the new character is the one that ends up at the house", at(c2b, f2.plot_number) and not at(c1, f2.plot_number) or c1.Parent == nil)
  Shim.roblox.latency.stream = 0.1
  Shim.roblox.fail.stream = function() return "streaming is not available" end
  local pf = Shim.addPlayer("Builderman"); local cf = Shim.spawnCharacter(pf)
  Shim.advance(2)
  check("if Roblox refuses the 'load this area' request the player is still taken home", at(cf, f2.plot_number))
  Shim.roblox.fail.stream = nil
  noThreadErrors("homes, waiting")

  -- 40 players at once
  db = newDb()
  local list = {}
  for i = 1, 40 do list[i] = addRow(db, "crowd" .. i .. "_x", { roblox = "Crowd" .. i }) end
  main, ws = start(db)
  M = mods(main)
  Shim.advance(40)
  local crowd = {}
  for i = 1, 40 do crowd[i] = Shim.addPlayer("crowd" .. i) ; Shim.spawnCharacter(crowd[i]) end
  Shim.advance(3)
  local okAll = 0
  for i = 1, 40 do if homeOf(crowd[i]) == list[i].plot_number and at(crowd[i].Character, list[i].plot_number) then okAll = okAll + 1 end end
  check("40 players join: every one is at their own house", okAll == 40, okAll)
  noThreadErrors("homes, crowd")

  -- settings
  db = newDb(); local one = addRow(db, "set_k", { roblox = "Setter" })
  main, ws = start(db, { SpawnAtOwnHouse = false })
  M = mods(main)
  Shim.advance(20)
  local ps2, cs2 = joinAs("Setter")
  check("SpawnAtOwnHouse = false: the player stays in the square, the house is still marked", atSpawn(cs2) and homeOf(ps2) == one.plot_number)
  main, ws = start(db, { HighlightOwnHouse = false })
  M = mods(main)
  Shim.advance(20)
  local ps3, cs3 = joinAs("Setter")
  check("HighlightOwnHouse = false: the player still starts at home, but the screen is told not to glow", at(cs3, one.plot_number) and pgui(ps3):GetAttribute("HomeHighlight") == false)
  main, ws = start(db, { SignPrefix = "" })
  Shim.advance(20)
  local ps4 = joinAs("Setter")
  check("SignPrefix = '': the welcome name has no @", pgui(ps4):GetAttribute("HomeName") == "set_k")
  noThreadErrors("homes, settings")
end


local function districtNames(ws)
  local out = {}
  for _, m in ipairs(ws.FollowerCity.Districts:GetChildren()) do out[#out + 1] = m.Name end
  table.sort(out)
  return table.concat(out, ",")
end
local function signState(ws, name)
  local board = ws.FollowerCity.TownSquare:FindFirstChild("DistrictSignpost"):FindFirstChild(name .. "Board")
  local gui = board:FindFirstChild("SignText")
  return gui:FindFirstChild("Line2").Text, board.Color, gui:FindFirstChild("Line1").Text
end
local function isGreen(color) return color == Color3.fromRGB(13, 92, 69) end
local function boundsOf(model)
  local lo = Vector3.new(1e9, 1e9, 1e9)
  local hi = Vector3.new(-1e9, -1e9, -1e9)
  local parts, tiny, huge = 0, 0, 0
  local function visit(inst)
    if inst:IsA("BasePart") then
      parts = parts + 1
      local sz = inst.Size
      if math.min(sz.X, sz.Y, sz.Z) < 0.05 then tiny = tiny + 1 end
      if math.max(sz.X, sz.Y, sz.Z) > 2048 then huge = huge + 1 end
      for _, fx in ipairs({ -0.5, 0.5 }) do for _, fy in ipairs({ -0.5, 0.5 }) do for _, fz in ipairs({ -0.5, 0.5 }) do
        local pt = inst.CFrame * Vector3.new(sz.X * fx, sz.Y * fy, sz.Z * fz)
        lo = Vector3.new(math.min(lo.X, pt.X), math.min(lo.Y, pt.Y), math.min(lo.Z, pt.Z))
        hi = Vector3.new(math.max(hi.X, pt.X), math.max(hi.Y, pt.Y), math.max(hi.Z, pt.Z))
      end end end
    end
  end
  visit(model)
  Shim.walk(model, visit)
  return lo, hi, parts, tiny, huge
end

if should("districts") then
  section("19. milestone districts: beach at 100, hill at 500, park at 1000")

  -- A) the 100th follower arrives while the game runs
  local db = newDb()
  for i = 1, 99 do addRow(db, "town_" .. i) end
  local main, ws = start(db)
  local M = mods(main)
  local watcher = Shim.addPlayer("watcher"); Shim.spawnCharacter(watcher)
  local other = Shim.addPlayer("other"); Shim.spawnCharacter(other)
  Shim.advance(70)
  check("99 followers: 99 houses and no district yet", M.FS.getCount() == 99 and districtNames(ws) == "", districtNames(ws))
  local l1, c1, t1 = signState(ws, "Beach")
  local l2 = signState(ws, "Hill")
  local l3 = signState(ws, "Park")
  check("the signpost in the town square says when each one opens", l1 == "opens at 100 followers" and l2 == "opens at 500 followers" and l3 == "opens at 1000 followers" and t1 == "BEACH", l1 .. " / " .. l2 .. " / " .. l3)
  local signpost = ws.FollowerCity.TownSquare:FindFirstChild("DistrictSignpost")
  local pole = signpost and signpost:FindFirstChild("SignpostPole")
  local beachBoard = signpost and signpost:FindFirstChild("BeachBoard")
  local armGap = beachBoard and pole and ((beachBoard.Position.Z - beachBoard.Size.Z / 2) - (pole.Position.Z + pole.Size.Y / 2)) or 99
  check("signpost boards connect into the pole without an air gap", armGap <= 0.05, armGap)
  check("...and the boards are gray while closed", not isGreen(c1))
  check("no pop-up message so far", #Shim.remotesSentTo(watcher, "Toast") == 0)

  local hundred = addRow(db, "town_100")
  Shim.advance(70)
  check("the 100th follower: the Beach opens by itself", districtNames(ws) == "District_Beach", districtNames(ws))
  local beach = ws.FollowerCity.Districts:FindFirstChild("District_Beach")
  check("the beach is marked with its name and milestone", beach:GetAttribute("District") == "Beach" and beach:GetAttribute("OpensAt") == 100)
  l1, c1 = signState(ws, "Beach")
  check("the signpost now says OPEN with a green board (the others stay closed)", l1 == "OPEN - this way!" and isGreen(c1) and signState(ws, "Hill") == "opens at 500 followers", tostring(l1) .. " / " .. tostring(c1) .. " / " .. tostring(signState(ws, "Hill")))
  local function districtToasts(pl)
    local list = {}
    for _, t in ipairs(Shim.remotesSentTo(pl, "Toast")) do
      if string.find(t.args[1], "New district unlocked", 1, true) then list[#list + 1] = t end
    end
    return list
  end
  local toasts = districtToasts(watcher)
  check("every player got one pop-up message about it", #toasts == 1 and #districtToasts(other) == 1
    and toasts[1].args[1] == "New district unlocked: Beach! The city reached 100 followers.", toasts[1] and toasts[1].args[1])
  check("the beach log line is there", Shim.hasOutput("Beach district is open (100 followers)", "P"))
  noThreadErrors("districts, opening")

  -- stand a player on the beach, then hide a follower: 99 again -> the beach closes and the player is put back on the road
  local half = M.CL.getHalfSize()
  other.Character:PivotTo(CFrame.new(20, 4, half + 40))
  hundred.hidden = true
  Shim.advance(70)
  check("a follower is hidden (99): the beach closes again", districtNames(ws) == "", districtNames(ws))
  local rootO = other.Character.HumanoidRootPart.Position
  check("a player who stood on the beach is put back on the road, not left falling into nothing", near(rootO.X, 20, 0.01) and near(rootO.Z, half - 6, 0.01) and near(rootO.Y, 4, 0.01), rootO.Z)
  check("the signpost goes gray again", signState(ws, "Beach") == "opens at 100 followers" and not isGreen(select(2, signState(ws, "Beach"))))
  check("the 'closed' line is in the log", Shim.hasOutput("Beach district closed (fewer than 100 followers now)", "P"))
  hundred.hidden = false
  Shim.advance(70)
  check("unhidden: it opens again (and tells the players again)", districtNames(ws) == "District_Beach" and #districtToasts(watcher) == 2)
  noThreadErrors("districts, closing and reopening")

  -- B) a server that starts with 120 followers opens the beach quietly
  db = newDb()
  for i = 1, 120 do addRow(db, "old_" .. i) end
  main, ws = start(db)
  M = mods(main)
  local early = Shim.addPlayer("early"); Shim.spawnCharacter(early)
  Shim.advance(80)
  check("server start with 120 followers: the beach is there", districtNames(ws) == "District_Beach")
  check("...without a 'new district unlocked' message (it is not new)", #Shim.remotesSentTo(early, "Toast") == 0)
  noThreadErrors("districts, quiet start")

  -- C) all three, using the PretendFollowerCount test setting
  local function withPretend(n, extra)
    local d = newDb()
    for i = 1, 5 do addRow(d, "few_" .. i) end
    local o = { PretendFollowerCount = n }
    for k, v in pairs(extra or {}) do o[k] = v end
    local m, w = start(d, o)
    return m, w, mods(m)
  end
  local mm, w1 = withPretend(99)
  Shim.advance(5)
  check("pretend 99: nothing", districtNames(w1) == "")
  check("pretend count is announced in the log so you can not forget to turn it off", Shim.hasOutput("PretendFollowerCount is 99", "W"))
  mm, w1 = withPretend(100); Shim.advance(5)
  check("pretend 100: beach only", districtNames(w1) == "District_Beach")
  mm, w1 = withPretend(499); Shim.advance(5)
  check("pretend 499: beach only", districtNames(w1) == "District_Beach")
  mm, w1 = withPretend(500); Shim.advance(5)
  check("pretend 500: beach and hill", districtNames(w1) == "District_Beach,District_Hill", districtNames(w1))
  mm, w1 = withPretend(999); Shim.advance(5)
  check("pretend 999: beach and hill", districtNames(w1) == "District_Beach,District_Hill")
  local m3, w3, X = withPretend(1000); Shim.advance(5)
  check("pretend 1000: beach, hill and park", districtNames(w3) == "District_Beach,District_Hill,District_Park", districtNames(w3))
  check("pretend 1000 at server start: all open quietly", #Shim.remotesSentTo(nil, "Toast") == 0)
  noThreadErrors("districts, pretend")

  -- D) where they are: just outside the edge of the city, on the right sides, never on top of houses or each other
  local half3 = X.CL.getHalfSize()
  local D = w3.FollowerCity.Districts
  local loB, hiB, nB, tinyB, hugeB = boundsOf(D.District_Beach)
  local loH, hiH, nH, tinyH, hugeH = boundsOf(D.District_Hill)
  local loP, hiP, nP, tinyP, hugeP = boundsOf(D.District_Park)
  io.write(string.format("   (city half-size %.1f studs; beach %d parts z %.1f..%.1f x %.1f..%.1f | hill %d parts x %.1f..%.1f | park %d parts z %.1f..%.1f)\n",
    half3, nB, loB.Z, hiB.Z, loB.X, hiB.X, nH, loH.X, hiH.X, nP, loP.Z, hiP.Z))
  check("beach is on the +Z side, starting at the edge of the city", loB.Z >= half3 - 0.05 and loB.Z <= half3 + 1.5, loB.Z)
  check("hill is on the +X side, starting at the edge of the city", loH.X >= half3 - 0.05 and loH.X <= half3 + 6, loH.X)
  check("park is on the -Z side, starting at the edge of the city", hiP.Z <= -half3 + 0.05 and hiP.Z >= -half3 - 1.5, hiP.Z)
  check("beach never reaches into the city (z)", loB.Z >= half3 - 0.05)
  check("hill never reaches into the city (x)", loH.X >= half3 - 0.05)
  check("park never reaches into the city (z)", hiP.Z <= -half3 + 0.05)
  local reach = 160 + 0.5
  check("none of them goes further out than the outer margin (the grass around the city)", hiB.Z <= half3 + reach and hiH.X <= half3 + reach and loP.Z >= -half3 - reach, hiB.Z)
  check("none of them is buried or floating: lowest point is the ground, highest is below 40 studs", loB.Y >= -1.2 and loH.Y >= -1.2 and loP.Y >= -1.2 and hiB.Y < 40 and hiH.Y < 40 and hiP.Y < 40, hiH.Y)
  -- (beach x-range 300 and hill x-range overlap only if the z-ranges overlap too)
  check("the three districts do not overlap each other", (hiH.X < 0 or loH.X > half3 - 0.05) and loB.Z >= half3 - 0.05 and hiP.Z <= -half3 + 0.05 and math.abs(loH.Z) < half3 and math.abs(hiH.Z) < half3)
  check("part counts are reasonable (each under 700, all together under 1200)", nB < 700 and nH < 700 and nP < 700 and nB + nH + nP < 1200, nB .. "/" .. nH .. "/" .. nP)
  check("no part is tiny (< 0.05 studs) or huge (> 2048)", tinyB + tinyH + tinyP == 0 and hugeB + hugeH + hugeP == 0, tinyB .. "," .. tinyH .. "," .. tinyP .. " / " .. hugeB .. hugeH .. hugeP)
  local houseLo, houseHi = boundsOf(w3.FollowerCity.Houses)
  check("(houses are inside the city square the districts are measured from)", math.abs(houseLo.X) <= half3 and math.abs(houseHi.X) <= half3 and math.abs(houseLo.Z) <= half3 and math.abs(houseHi.Z) <= half3)

  -- every door-to-door route: the ground at the edge of the city meets the district ground (no step you can not climb)
  local function topAtEdge(model, partName) -- the LOWEST top among the parts with that name
    local best = nil
    Shim.walk(model, function(inst)
      if inst.Name == partName then
        local _, hi = boundsOf(inst) -- the highest point of the part in the world (cylinders are turned on their side)
        if not best or hi.Y < best then best = hi.Y end
      end
    end)
    return best
  end
  check("beach sand is level with the street", math.abs(topAtEdge(D.District_Beach, "Sand") - 0) < 0.3, topAtEdge(D.District_Beach, "Sand"))
  check("park lawn is level with the street", math.abs(topAtEdge(D.District_Park, "Lawn") - 0) < 0.3, topAtEdge(D.District_Park, "Lawn"))
  check("the first step of the hill is climbable (under 1 stud)", topAtEdge(D.District_Hill, "HillStep") ~= nil and topAtEdge(D.District_Hill, "HillStep") < 1)

  -- the hill's lamps stand ON the ground: the bottom of every post touches the top of the step (or summit stone) under it
  do
    local hill = D.District_Hill
    local steps = {}
    Shim.walk(hill, function(inst)
      if inst.Name == "HillStep" or inst.Name == "SummitStone" then steps[#steps + 1] = inst end
    end)
    local posts, bad, detail = 0, 0, ""
    Shim.walk(hill, function(inst)
      if inst.Name == "LampPost" then
        posts = posts + 1
        local lo = boundsOf(inst) -- the lowest point of the post in the world
        local p = inst.Position
        local topY = nil
        for _, st in ipairs(steps) do
          local c = st.Position
          local radius = st.Size.Y / 2 -- these cylinders lie on their side: Size = (height, diameter, diameter)
          if math.sqrt((c.X - p.X) ^ 2 + (c.Z - p.Z) ^ 2) <= radius - 0.25 then
            local top = c.Y + st.Size.X / 2
            if not topY or top > topY then topY = top end
          end
        end
        if not topY or math.abs(lo.Y - topY) > 0.01 then
          bad = bad + 1
          detail = detail .. string.format(" [post bottom %.2f, ground %s]", lo.Y, tostring(topY))
        end
      end
    end)
    check("the hill has 6 lamps (4 on the trail, 2 on top) and every post stands on the ground, none floats or sinks", posts == 6 and bad == 0, posts .. " posts" .. detail)
  end
  noThreadErrors("districts, geometry")

  -- E) the city grows: the districts move outward and carry the players standing in them
  db = newDb()
  for i = 1, 100 do addRow(db, "grow_" .. i) end
  main, ws = start(db)
  M = mods(main)
  local rider = Shim.addPlayer("rider"); Shim.spawnCharacter(rider)
  local rider2 = Shim.addPlayer("rider2"); Shim.spawnCharacter(rider2)
  Shim.advance(80)
  check("100 followers: the beach is open", districtNames(ws) == "District_Beach")
  local sameModel = ws.FollowerCity.Districts.District_Beach
  M.Districts.update(); M.Districts.update(true)
  check("looking again changes nothing (the same beach, not rebuilt)", ws.FollowerCity.Districts.District_Beach == sameModel)
  local halfBefore = M.CL.getHalfSize()
  local anchorBefore = M.Districts.getBuilt().Beach.anchor
  rider.Character:PivotTo(CFrame.new(20, 4, halfBefore + 40)) -- on the sand
  rider2.Character:PivotTo(CFrame.new(300, 4, 0))              -- somewhere else
  local relBefore = anchorBefore:PointToObjectSpace(rider.Character.HumanoidRootPart.Position)
  addRow(db, "far_away", { plot = 200 }) -- a follower on a far plot: the city has to grow
  Shim.advance(80)
  local halfAfter = M.CL.getHalfSize()
  check("the city grew", halfAfter > halfBefore, halfBefore .. " -> " .. halfAfter)
  local state = M.Districts.getBuilt().Beach
  check("exactly one beach exists and the old one is gone", districtNames(ws) == "District_Beach" and ws.FollowerCity.Districts.District_Beach ~= sameModel and sameModel.Parent == nil)
  check("the beach moved out with the edge of the city", near(state.half, halfAfter) and near(state.anchor.Position.Z, halfAfter, 0.01))
  local relAfter = state.anchor:PointToObjectSpace(rider.Character.HumanoidRootPart.Position)
  check("the player on the sand was carried along (same spot on the beach)", near(relAfter.X, relBefore.X, 0.01) and near(relAfter.Y, relBefore.Y, 0.01) and near(relAfter.Z, relBefore.Z, 0.01))
  check("a player somewhere else was left alone", near(rider2.Character.HumanoidRootPart.Position.X, 300, 0.01) and near(rider2.Character.HumanoidRootPart.Position.Z, 0, 0.01))
  local lo2 = boundsOf(ws.FollowerCity.Districts.District_Beach)
  check("the moved beach still starts exactly at the new edge", lo2.Z >= halfAfter - 0.05 and lo2.Z <= halfAfter + 1.5, lo2.Z)
  check("'moved outward' is in the log", Shim.hasOutput("The city grew, so the Beach district moved outward", "P"))
  noThreadErrors("districts, growing")

  -- F) your own numbers in Config
  db = newDb(); for i = 1, 6 do addRow(db, "cfg_" .. i) end
  main, ws = start(db, { BeachAt = 3, HillAt = 5, ParkAt = 8 })
  M = mods(main)
  Shim.advance(40)
  check("custom milestones 3 / 5 / 8 with 6 followers: beach and hill", districtNames(ws) == "District_Beach,District_Hill", districtNames(ws))
  check("...the sign and the entrance board use your numbers", signState(ws, "Park") == "opens at 8 followers" and ws.FollowerCity.Districts.District_Hill:GetAttribute("OpensAt") == 5)
  addRow(db, "cfg_7"); addRow(db, "cfg_8")
  Shim.advance(70)
  check("two more followers (8): the park opens", districtNames(ws) == "District_Beach,District_Hill,District_Park", districtNames(ws))
  db = newDb(); for i = 1, 3 do addRow(db, "odd_" .. i) end
  main, ws = start(db, { BeachAt = 0, HillAt = 2.7, ParkAt = "abc" })
  Shim.advance(40)
  check("odd numbers: 0 counts as 1, 2.7 as 2, text falls back to 1000", districtNames(ws) == "District_Beach,District_Hill" and signState(ws, "Park") == "opens at 1000 followers", districtNames(ws))
  noThreadErrors("districts, config")

  -- G) a problem in one district's builder must not stop the others or the city
  db = newDb(); for i = 1, 3 do addRow(db, "fail_" .. i) end
  local realPart
  main, ws = start(db, { BeachAt = 1, HillAt = 1, ParkAt = 1 }, function(m)
    local U = Shim.require(m.Util)
    realPart = U.part
    U.part = function(parent, spec)
      if spec.name == "FlagPole" then error("simulated problem in the hill") end
      return realPart(parent, spec)
    end
  end)
  M = mods(main)
  Shim.advance(40)
  check("the hill fails to build: beach and park are still there, no half-built hill is left behind", districtNames(ws) == "District_Beach,District_Park", districtNames(ws))
  check("the houses are all there too", houseCount(ws) == 3)
  M.Districts.update(); M.Districts.update(true); M.Districts.update()
  check("the problem is reported once, not over and over", Shim.countOutput("The Hill district could not be built") == 1, Shim.countOutput("The Hill district could not be built"))
  check("the sign says the hill is still closed", signState(ws, "Hill") ~= "OPEN - this way!")
  M.Util.part = realPart
  M.Districts.update()
  check("when the problem is gone the hill opens on the next look", districtNames(ws) == "District_Beach,District_Hill,District_Park", districtNames(ws))
  noThreadErrors("districts, builder problem")

  -- H) lamps join the day/night system and leave it again
  db = newDb(); addRow(db, "lamp_a")
  main, ws = start(db, { PretendFollowerCount = 1000 })
  M = mods(main)
  Shim.advance(10)
  local lampTotal, parkLamps, beachLamps, hillLamps = #taggedLamps(), 0, 0, 0
  for _, l in ipairs(taggedLamps()) do
    if l:IsDescendantOf(ws.FollowerCity.Districts.District_Park) then parkLamps = parkLamps + 1 end
    if l:IsDescendantOf(ws.FollowerCity.Districts.District_Beach) then beachLamps = beachLamps + 1 end
    if l:IsDescendantOf(ws.FollowerCity.Districts.District_Hill) then hillLamps = hillLamps + 1 end
  end
  check("the park's 8 lamps, the hill's 6 lamps and the pier lamp are registered", parkLamps == 8 and hillLamps == 6 and beachLamps == 1, parkLamps .. "/" .. hillLamps .. "/" .. beachLamps)
  game:GetService("Lighting").ClockTime = 22
  Shim.advance(10)
  check("at night all of them glow (district lamps too)", allMaterial(taggedLamps(), "Neon"))
  game:GetService("Lighting").ClockTime = 12
  Shim.advance(10)
  local anyNeon = false
  for _, l in ipairs(taggedLamps()) do if l.Material.Name == "Neon" then anyNeon = true end end
  check("by day none of them glows", not anyNeon)
  M.Config.PretendFollowerCount = 0
  M.Districts.update()
  check("the districts closed (no followers left to pretend)", districtNames(ws) == "")
  check("their lamps left the day/night list (nothing leaks)", #taggedLamps() == lampTotal - 15, #taggedLamps() .. " vs " .. (lampTotal - 15))
  noThreadErrors("districts, lamps")
end


local function glows(ws)
  local out = {}
  Shim.walk(ws, function(inst) if inst._class == "Highlight" and inst.Name == "MyHouseGlow" then out[#out + 1] = inst end end)
  return out
end
local function enabledGlows(ws)
  local out = {}
  for _, g in ipairs(glows(ws)) do if g.Enabled then out[#out + 1] = g end end
  return out
end

if should("client") then
  section("20. the player's own screen script: welcome message, glowing house, idle animation")
  local db = newDb()
  local a = addRow(db, "scr_a")
  local b = addRow(db, "scr_b", { roblox = "Roblox", rid = 1 })
  local c = addRow(db, "scr_c")
  local main, ws = start(db)
  local M = mods(main)
  Shim.advance(20)

  -- a player without a house: no glow, no welcome
  local viewer = Shim.addPlayer("viewer"); Shim.spawnCharacter(viewer)
  Shim.advance(2)
  check("a player who is not a follower: the glow exists but is off, no welcome message", #glows(ws) == 1 and #enabledGlows(ws) == 0 and toastFrame(viewer).Visible == false)
  local g0 = glows(ws)[1]
  check("the glow is gold and sits in Workspace", g0.Parent == ws and g0.FillColor == Color3.fromRGB(255, 214, 90) and g0.Adornee == nil)

  -- a follower joins: welcome + glow
  local owner = Shim.addPlayer("roblox", 1); Shim.spawnCharacter(owner)
  Shim.advance(1)
  check("the follower's own screen shows 'Welcome home' with the glow sentence", toastFrame(owner).Visible == true and toastText(owner) == "Welcome home, @scr_b! Your house has a glowing outline.", toastText(owner))
  check("the other player's screen shows nothing", toastFrame(viewer).Visible == false)
  local lit = enabledGlows(ws)
  local houseB = houseByPlot(ws, b.plot_number)
  check("exactly one glow is on: around the follower's house", #lit == 1 and lit[1].Adornee == houseB, #lit)
  check("the glow is on the owner's own screen: the gold outline stays on", lit[1].OutlineColor == Color3.fromRGB(255, 214, 90) and lit[1].OutlineTransparency <= 0.6)
  Shim.advance(6)
  check("the welcome message goes away by itself", toastFrame(owner).Visible == false)

  -- the house is rebuilt (new style): the outline must follow to the new house
  b.house_style = 4
  Shim.advance(70)
  local newB = houseByPlot(ws, b.plot_number)
  lit = enabledGlows(ws)
  check("the house was rebuilt", newB ~= nil and newB ~= houseB)
  check("...and the glow moved to the new house (not left on the old, removed one)", #lit == 1 and lit[1].Adornee == newB, #lit)
  check("no second welcome message for a rebuilt house", toastFrame(owner).Visible == false and #Shim.remotesSentTo(owner, "Toast") == 0)

  -- the admin renames the follower
  b.display_name = "scr_b_new"
  Shim.advance(70)
  check("the follower is renamed: they are welcomed once more with the new name", toastText(owner):find("@scr_b_new", 1, true) ~= nil, toastText(owner))
  Shim.advance(6)

  -- hidden / shown
  b.hidden = true
  Shim.advance(70)
  check("house hidden: the glow switches off", #enabledGlows(ws) == 0)
  b.hidden = false
  Shim.advance(70)
  lit = enabledGlows(ws)
  check("house shown again: the glow comes back on the new house", #lit == 1 and lit[1].Adornee == houseByPlot(ws, b.plot_number), #lit)

  -- plot swap: the glow follows to the new plot
  local pa, pb = a.plot_number, b.plot_number
  a.plot_number, b.plot_number = pb, pa
  Shim.advance(70)
  lit = enabledGlows(ws)
  check("two followers swap plots: the glow is around the owner's house on its new plot", #lit == 1 and lit[1].Adornee == houseByPlot(ws, b.plot_number) and b.plot_number == pa, #lit)
  noThreadErrors("client, glow")

  -- settings: no glow
  local db2 = newDb(); addRow(db2, "scr_q", { roblox = "Roblox", rid = 1 })
  local main2, ws2 = start(db2, { HighlightOwnHouse = false })
  Shim.advance(20)
  local o2 = Shim.addPlayer("roblox", 1); Shim.spawnCharacter(o2)
  Shim.advance(1)
  check("HighlightOwnHouse = false: welcome without the 'glowing outline' sentence and no glow", toastText(o2) == "Welcome home, @scr_q!" and #enabledGlows(ws2) == 0, toastText(o2))
  noThreadErrors("client, no glow")

  -- the screen survives respawning
  local guiBefore = pgui(owner)
  Shim.respawn(owner)
  Shim.advance(2)
  check("respawning keeps the same screen items (ResetOnSpawn is off)", pgui(owner) == guiBefore and #enabledGlows(ws) == 1)
  Shim.click(owner, houseByPlot(ws, b.plot_number), { ignoreDistance = true })
  Shim.advance(1)
  check("...and clicking still works after respawning", cardOf(owner).Visible == true)

  -- leaving and coming back
  Shim.removePlayer(owner)
  local again = Shim.addPlayer("roblox", 1); Shim.spawnCharacter(again)
  Shim.advance(1)
  check("a returning player gets a fresh screen and the welcome again", pgui(again) ~= nil and pgui(again) ~= guiBefore and toastText(again):find("Welcome home", 1, true) ~= nil)
  noThreadErrors("client, respawn and rejoin")
end

if should("idle") then
  section("21. idle animation only for characters near the camera")
  local db = newDb()
  for i = 1, 5 do addRow(db, "idle_" .. i, { roblox = (i == 2) and "Roblox" or nil }) end
  local main, ws = start(db)
  local M = mods(main)
  Shim.advance(30)
  check("5 characters stand in the city", npcCount(ws) == 5, npcCount(ws))
  local viewer = Shim.addPlayer("viewer"); Shim.spawnCharacter(viewer)
  Shim.setCamera(viewer, Vector3.new(0, 500, 0)) -- high above the city
  Shim.advance(2)
  local function playing()
    local n, list = 0, {}
    for _, m in ipairs(ws.FollowerCity.Characters:GetChildren()) do
      for _, t in ipairs(Shim.playingTracks(m)) do n = n + 1; list[#list + 1] = t end
    end
    return n, list
  end
  check("camera far away: nobody animates", playing() == 0, playing())
  local target = npcOf(ws, 3)
  local tp = rootOf(target).Position
  Shim.setCamera(viewer, tp + Vector3.new(0, 10, 30))
  Shim.advance(1.5)
  local n, list = playing()
  check("camera near the characters: the ones close by start the idle animation", n >= 1 and #Shim.playingTracks(target) == 1, n)
  local t = Shim.playingTracks(target)[1]
  check("it is Roblox's idle animation, looping, with idle priority", t.Animation.AnimationId == "rbxassetid://507766388" and t.Looped == true and t.Priority == Enum.AnimationPriority.Idle)
  Shim.setCamera(viewer, Vector3.new(tp.X, 10, tp.Z))
  Shim.advance(1.5)
  n, list = playing()
  local offsets = {}
  local distinct = true
  for _, tr in ipairs(list) do
    local key = string.format("%.3f", tr.TimePosition)
    if offsets[key] then distinct = false end
    offsets[key] = true
  end
  check("characters start at different moments of the animation (they do not move in unison)", n >= 2 and distinct, n)
  -- hysteresis: starts within 160, stops beyond 160*1.15
  local origin = Vector3.new(rootOf(target).Position.X, 10, rootOf(target).Position.Z)
  Shim.setCamera(viewer, origin + Vector3.new(150, 0, 0)); Shim.advance(1.5)
  local at150 = #Shim.playingTracks(target)
  Shim.setCamera(viewer, origin + Vector3.new(175, 0, 0)); Shim.advance(1.5)
  local at175 = #Shim.playingTracks(target)
  Shim.setCamera(viewer, origin + Vector3.new(200, 0, 0)); Shim.advance(1.5)
  local at200 = #Shim.playingTracks(target)
  check("it keeps playing at 175 studs once started and stops at 200 (no flicker at the edge)", at150 == 1 and at175 == 1 and at200 == 0, at150 .. "/" .. at175 .. "/" .. at200)
  Shim.setCamera(viewer, origin + Vector3.new(175, 0, 0)); Shim.advance(1.5)
  check("a character that stood still does not start at 175 (only within 160)", #Shim.playingTracks(target) == 0)
  Shim.setCamera(viewer, origin + Vector3.new(30, 0, 0)); Shim.advance(1.5)
  check("...but starts again when you come back", #Shim.playingTracks(target) == 1)
  -- the character is removed: its track is cleaned up
  local doomed = Shim.allTracks(target)
  local doomedRow = nil
  for _, r in ipairs(db.rows) do if npcOf(ws, r.id) == target then doomedRow = r end end
  table.remove(db.rows, (function() for i, r in ipairs(db.rows) do if r == doomedRow then return i end end end)())
  Shim.advance(70)
  local allDestroyed = #doomed > 0
  for _, tr in ipairs(doomed) do if not rawget(tr, "_s").destroyed then allDestroyed = false end end
  check("a character that is removed loses its animation track too", npcOf(ws, doomedRow.id) == nil and allDestroyed)
  noThreadErrors("idle")

  -- Roblox refuses to load the animation: one warning, nothing crashes, and it recovers
  db = newDb()
  for i = 1, 4 do addRow(db, "fail_" .. i) end
  main, ws = start(db)
  Shim.advance(20)
  Shim.animation.failLoad = "Animation failed to load"
  local v3 = Shim.addPlayer("v3"); Shim.spawnCharacter(v3)
  Shim.setCamera(v3, Vector3.new(0, 10, 0)); Shim.advance(5)
  local warns = Shim.countOutput("idle animation could not be loaded")
  Shim.advance(10)
  check("the animation can not be loaded: a single clear warning, the characters just stand", warns == 1 and Shim.countOutput("idle animation could not be loaded") == 1 and #Shim.errors == 0, warns)
  local n0 = 0
  for _, m in ipairs(ws.FollowerCity.Characters:GetChildren()) do n0 = n0 + #Shim.playingTracks(m) end
  check("...and nobody is stuck half-playing", n0 == 0)
  Shim.animation.failLoad = nil
  Shim.advance(2)
  local n2 = 0
  for _, m in ipairs(ws.FollowerCity.Characters:GetChildren()) do n2 = n2 + #Shim.playingTracks(m) end
  check("when it works again they start moving by themselves", n2 >= 1, n2)

  -- the distance can be changed
  db = newDb()
  for i = 1, 3 do addRow(db, "dist_" .. i) end
  main, ws = start(db, { CharacterAnimationDistance = 50 })
  Shim.advance(20)
  local v2 = Shim.addPlayer("v2"); Shim.spawnCharacter(v2)
  local npc1 = npcOf(ws, 1)
  local p1 = rootOf(npc1).Position
  Shim.setCamera(v2, Vector3.new(p1.X + 80, 10, p1.Z)); Shim.advance(1.5)
  check("CharacterAnimationDistance = 50: a character 80 studs away stands still", #Shim.playingTracks(npc1) == 0)
  Shim.setCamera(v2, Vector3.new(p1.X + 30, 10, p1.Z)); Shim.advance(1.5)
  check("...and one 30 studs away moves", #Shim.playingTracks(npc1) == 1)
  noThreadErrors("idle, distance")
end


----------------------------------------------------------------------
-- Phase 4: day and night, the big board, music, speed tools
----------------------------------------------------------------------
local function lightingAmbient()
  local a = game:GetService("Lighting").Ambient
  return a.R * 255, a.G * 255, a.B * 255
end
local function approx(a, b, eps) return math.abs(a - b) <= (eps or 1e-9) end

if should("daynight") then
  section("23. day and night: the clock, the glow, bad settings")

  -- A) the maths
  local db = newDb(); addRow(db, "dn_1")
  local main, ws = start(db)
  local M = mods(main)
  local DN = M.DN
  check("sunrise: 0 minutes after dawn is 06:00", approx(DN.hourAtMinutes(0, 12, 6), 6))
  check("noon: half of the day length", approx(DN.hourAtMinutes(6, 12, 6), 12))
  check("sunset: the whole day length is 18:00", approx(DN.hourAtMinutes(12, 12, 6), 18))
  check("midnight: half way through the night", approx(DN.hourAtMinutes(15, 12, 6), 0))
  check("one whole cycle later it is sunrise again, and the cycle repeats", approx(DN.hourAtMinutes(18, 12, 6), 6) and approx(DN.hourAtMinutes(18 * 5 + 6, 12, 6), 12))
  local roundTrip, worst = true, 0
  for step = 0, 95 do
    local h = step / 4
    local back = DN.hourAtMinutes(DN.minutesAtHour(h, 7, 3), 7, 3)
    local diff = math.min(math.abs(back - h), 24 - math.abs(back - h))
    if diff > worst then worst = diff end
    if diff > 1e-9 then roundTrip = false end
  end
  check("minutesAtHour and hourAtMinutes undo each other (every quarter hour of the day)", roundTrip, worst)
  local alwaysInside, onlyForward = true, true
  local previous = DN.hourAtMinutes(0, 5, 2)
  for i = 1, 2000 do
    local h = DN.hourAtMinutes(i * 0.0173, 5, 2)
    if h < 0 or h >= 24 then alwaysInside = false end
    local advance = (h - previous) % 24
    if advance <= 0 or advance > 1 then onlyForward = false end
    previous = h
  end
  check("the hour is always from 0 up to (not including) 24", alwaysInside)
  check("the clock only ever moves forward", onlyForward)
  check("the night fades in at dusk and out at dawn", DN.nightness(12) == 0 and DN.nightness(17.5) == 0 and approx(DN.nightness(18.25), 0.5) and DN.nightness(19) == 1
    and DN.nightness(0) == 1 and DN.nightness(4.99) == 1 and approx(DN.nightness(5.75), 0.5) and DN.nightness(6.5) == 0 and DN.nightness(25) == 1 - 0)
  check("the clock text looks like a clock", DN.clockText(14.5) == "14:30" and DN.clockText(0) == "00:00" and DN.clockText(23.999) == "23:59" and DN.clockText(6.25) == "06:15")

  -- B) typos in Config can never break it
  local C = M.Config
  C.DayMinutes = "abc"; C.NightMinutes = -5; C.StartHour = 99; C.DayCycle = nil; C.BrighterNights = nil
  local st = DN.settings()
  check("a word, a negative number and 99 o'clock fall back to safe values", st.dayMinutes == 12 and st.nightMinutes == 1 and st.startHour == 0 and st.cycle == true and st.brighterNights == true,
    st.dayMinutes .. "/" .. st.nightMinutes .. "/" .. st.startHour)
  C.DayMinutes = 1e9; C.NightMinutes = 0 / 0; C.StartHour = -3
  st = DN.settings()
  check("huge numbers are cut down, 'not a number' becomes the default, a negative hour becomes 0", st.dayMinutes == 120 and st.nightMinutes == 6 and st.startHour == 0, st.dayMinutes .. "/" .. st.nightMinutes .. "/" .. st.startHour)
  C.DayMinutes = 12; C.NightMinutes = 6; C.StartHour = 14
  noThreadErrors("daynight, maths")

  -- C) a running cycle: 12 minutes of day, 6 of night, starting just before sunset
  db = newDb(); addRow(db, "dn_2"); addRow(db, "dn_3")
  main, ws = start(db, { DayCycle = true, DayMinutes = 12, NightMinutes = 6, StartHour = 17.9 })
  local L = game:GetService("Lighting")
  check("the game starts at StartHour", approx(L.ClockTime, 17.9, 1e-6), L.ClockTime)
  check("the log says how long a day takes", Shim.hasOutput("one whole day takes 18 real minutes (12 day, 6 night). The game starts at 17:54", "P"))
  Shim.advance(3)
  check("3 seconds later the clock has moved 3 game minutes (1 game hour = 1 real minute during the day)", approx(L.ClockTime, 17.95, 0.01), L.ClockTime)
  check("before sunset the windows are not glowing", not allMaterial(taggedWindows(), "Neon") and #taggedWindows() > 0)
  Shim.advance(10)
  check("after sunset the clock shows night", L.ClockTime > 18 and L.ClockTime < 18.4, L.ClockTime)
  check("...and the windows and lamps light up by themselves", allMaterial(taggedWindows(), "Neon"))
  noThreadErrors("daynight, running")

  -- D) one full day from sunrise: how long are day and night?
  db = newDb(); addRow(db, "dn_4")
  main, ws = start(db, { DayCycle = true, DayMinutes = 2, NightMinutes = 1, StartHour = 6 })
  L = game:GetService("Lighting")
  local daySeconds, samples, last, backwards = 0, 0, L.ClockTime, 0
  local cycleBack = false
  for second = 1, 540 do -- three whole cycles (3 minutes each)
    Shim.advance(1)
    local h = L.ClockTime
    samples = samples + 1
    if h >= 6 and h < 18 then daySeconds = daySeconds + 1 end
    if (h - last) % 24 > 2 then backwards = backwards + 1 end
    if second == 180 and approx(h, 6, 0.1) then cycleBack = true end
    last = h
  end
  check("2 real minutes of day + 1 of night: the day part is 2/3 of the time (360 of 540 seconds)", math.abs(daySeconds - 360) <= 3, daySeconds)
  check("the clock never jumps backwards", backwards == 0, backwards)
  check("after 3 real minutes it is sunrise again", cycleBack)
  noThreadErrors("daynight, full cycles")

  -- E) frozen time
  db = newDb(); addRow(db, "dn_5")
  main, ws = start(db, { DayCycle = false, StartHour = 22 })
  L = game:GetService("Lighting")
  Shim.advance(300)
  check("DayCycle = false: it stays 22:00 forever", approx(L.ClockTime, 22), L.ClockTime)
  check("...and it is night: windows glow", allMaterial(taggedWindows(), "Neon"))
  check("...and the log says so", Shim.hasOutput("the time stays at 22:00", "P"))

  -- F) the soft blue night glow
  local function ambientAt(hour, overrides, preload)
    local d = newDb(); addRow(d, "glow_" .. tostring(hour))
    local o = { DayCycle = false, StartHour = hour }
    for k, v in pairs(overrides or {}) do o[k] = v end
    start(d, o, preload)
    Shim.advance(1)
    return lightingAmbient()
  end
  local r, g, b = ambientAt(12)
  check("daytime: your own Lighting colors stay as they are", approx(r, 70, 1e-6) and approx(g, 70, 1e-6) and approx(b, 70, 1e-6), r .. "," .. g .. "," .. b)
  r, g, b = ambientAt(22)
  check("night: a soft blue glow (never darker than the day)", approx(r, 70, 1e-6) and approx(g, 72, 1e-6) and approx(b, 104, 1e-6), r .. "," .. g .. "," .. b)
  r, g, b = ambientAt(18.25)
  check("dusk: half way between", b > 80 and b < 95 and approx(r, 70, 1e-6), b)
  r, g, b = ambientAt(22, { BrighterNights = false })
  check("BrighterNights = false: nothing is changed", approx(r, 70, 1e-6) and approx(g, 70, 1e-6) and approx(b, 70, 1e-6), r .. "," .. g .. "," .. b)
  r, g, b = ambientAt(22, nil, function() game:GetService("Lighting").Ambient = Color3.fromRGB(140, 140, 140) end)
  check("a place that is already bright keeps its own color at night", approx(r, 140, 1e-6) and approx(g, 140, 1e-6) and approx(b, 140, 1e-6), r .. "," .. g .. "," .. b)
  local d2 = newDb(); addRow(d2, "glow_cycle")
  start(d2, { DayCycle = true, DayMinutes = 12, NightMinutes = 6, StartHour = 12 })
  L = game:GetService("Lighting")
  Shim.advance(6 * 60 + 7.5) -- 18:00 is reached after 6 minutes; 7.5 seconds later it is 18:15 (the evening glow is half on)
  local _, _, evening = lightingAmbient()
  Shim.advance(120) -- night: 6 minutes for 12 hours = 30 seconds per hour, so 120 seconds later it is 22:15
  local _, _, deepNight = lightingAmbient()
  check("while the cycle runs the glow grows with the evening", evening > 70 and deepNight > evening - 1e-9 and approx(deepNight, 104, 1e-6), evening .. " / " .. deepNight)
  noThreadErrors("daynight, glow")
end

if should("board") then
  section("24. the big follower board and the welcome messages")

  -- A) the words (plain functions)
  local db = newDb()
  for i = 1, 3 do addRow(db, "board_" .. i, { roblox = (i == 2) and "Builderman" or nil }) end
  local main, ws = start(db)
  local M = mods(main)
  local B = M.Board
  local ms = M.Districts.getMilestones()
  check("the milestones come from Config, smallest first", #ms == 3 and ms[1].at == 100 and ms[2].at == 500 and ms[3].at == 1000 and ms[1].name == "Beach district" and ms[3].name == "Park district")
  local t, f = B.captionFor(0, ms)
  check("0 followers: the beach is next and the bar is empty", t == "Beach district opens at 100 followers - 100 to go" and f == 0, t)
  t, f = B.captionFor(25, ms)
  check("25 followers: a quarter of the way", t == "Beach district opens at 100 followers - 75 to go" and approx(f, 0.25), t)
  t, f = B.captionFor(99, ms)
  check("99 followers: one to go", t == "Beach district opens at 100 followers - 1 to go" and approx(f, 0.99), t)
  t, f = B.captionFor(100, ms)
  check("100 followers: the Hill is next and the bar starts again", t == "Hill district opens at 500 followers - 400 to go" and f == 0, t)
  t, f = B.captionFor(300, ms)
  check("300 followers: half way to the Hill", t == "Hill district opens at 500 followers - 200 to go" and approx(f, 0.5), t)
  t, f = B.captionFor(750, ms)
  check("750 followers: the thousand separator and the Park", t == "Park district opens at 1,000 followers - 250 to go" and approx(f, 0.5), t)
  t, f = B.captionFor(1000, ms)
  check("1,000 followers: everything is open", t == "Every district is open!" and f == 1, t)
  t, f = B.captionFor(5, { { name = "Beach district", at = 3 }, { name = "Hill district", at = 3 } })
  check("two milestones with the same number do not break it", t == "Every district is open!" and f == 1, t)
  check("nobody new: no message", B.welcomeText({}, 10) == nil)
  check("one new follower", B.welcomeText({ "kai" }, 4) == "Welcome, @kai! The city now has 4 followers.")
  check("two new followers", B.welcomeText({ "kai", "mia" }, 5) == "Welcome, @kai and @mia! The city now has 5 followers.")
  check("three new followers", B.welcomeText({ "a", "b", "c" }, 1234) == "Welcome, @a, @b and @c! The city now has 1,234 followers.")
  check("many new followers: three names and a count", B.welcomeText({ "a", "b", "c", "d", "e" }, 50) == "Welcome, @a, @b, @c and 2 more! The city now has 50 followers.")
  local longNames = {}
  for i = 1, 3 do longNames[i] = string.rep("x", 30) end
  local longText = B.welcomeText(longNames, 1000000)
  check("three very long names: the message still fits the pop-up (100 characters)", #longText <= 100, #longText .. ": " .. longText)
  check("...it names fewer followers and says 'and N more'", longText:find("^Welcome, @x+ and 2 more! The city now has 1,000,000 followers%.$") ~= nil, longText)
  local fiveLong = {}
  for i = 1, 5 do fiveLong[i] = string.rep("y", 30) end
  check("five very long names also fit", #B.welcomeText(fiveLong, 1234567) <= 100, B.welcomeText(fiveLong, 1234567))
  local mid = B.welcomeText({ "kai_builds_stuff", "mia.roblox.fan", "leo_great_01" }, 12345)
  check("normal long-ish names are all named", mid == "Welcome, @kai_builds_stuff, @mia.roblox.fan and @leo_great_01! The city now has 12,345 followers." and #mid <= 100, mid)
  local giant = B.welcomeText({ string.rep("z", 80) }, 7)
  check("a name that is far too long is cut with three dots", giant == "Welcome, @" .. string.rep("z", 27) .. "...! The city now has 7 followers.", giant)
  local lots = {}
  for i = 1, 40 do lots[i] = "n" .. i end
  check("forty new followers at once: three names and the rest counted", B.welcomeText(lots, 88) == "Welcome, @n1, @n2, @n3 and 37 more! The city now has 88 followers.", B.welcomeText(lots, 88))

  -- B) the board itself
  Shim.advance(70)
  local board = ws.FollowerCity:FindFirstChild("FollowerBoard")
  check("the board stands inside the city folder", board ~= nil and board.ClassName == "Model")
  local screen = board and board:FindFirstChild("BoardScreen")
  local function faceOf(name) return screen and screen:FindFirstChild("BoardText" .. name) end
  local front, back = faceOf("Front"), faceOf("Back")
  check("the screen has a face on both sides", front ~= nil and back ~= nil and front.Face == Enum.NormalId.Front and back.Face == Enum.NormalId.Back)
  check("the faces keep glowing at night (no scene lighting) and have a fixed size", front.LightInfluence == 0 and front.SizingMode == Enum.SurfaceGuiSizingMode.FixedSize and front.CanvasSize.X == 520 and front.CanvasSize.Y == 220)
  local function text(face, name) return face:FindFirstChild(name).Text end
  check("title and number: FOLLOWERS and 3", text(front, "Title") == "FOLLOWERS" and text(front, "Number") == "3", text(front, "Number"))
  check("the caption and the bar tell how far the Beach is", text(front, "Caption") == "Beach district opens at 100 followers - 97 to go" and approx(front.BarTrack.BarFill.Size.X.Scale, 0.03, 1e-9), text(front, "Caption"))
  check("the other side says exactly the same", text(back, "Number") == "3" and text(back, "Caption") == text(front, "Caption") and text(back, "Title") == "FOLLOWERS")
  local look = screen.CFrame.LookVector
  check("the front looks toward the spawn point (+Z), the back toward the welcome sign", look.Z > 0.99 and math.abs(look.X) < 1e-6)
  local middle = screen.Position
  check("the board hangs above the middle of the town square, high enough not to hide the welcome sign", near(middle.X, 0, 1e-6) and near(middle.Z, 0, 1e-6) and middle.Y - screen.Size.Y / 2 >= 12, middle.Y)
  local solid, unanchored, bigPart = 0, 0, 0
  Shim.walk(board, function(p)
    if p:IsA("BasePart") then
      if p.CanCollide then solid = solid + 1 end
      if not p.Anchored then unanchored = unanchored + 1 end
      bigPart = bigPart + 1
    end
  end)
  check("a light board: " .. bigPart .. " parts, all anchored, and only the posts and feet are solid", bigPart <= 14 and unanchored == 0 and solid == 4, bigPart .. "/" .. unanchored .. "/" .. solid)
  check("all pieces appear together when streaming (Atomic)", board.ModelStreamingMode == Enum.ModelStreamingMode.Atomic)

  -- it must not overlap anything else in the town square
  local function box(p)
    local hx, hy, hz = p.Size.X / 2, p.Size.Y / 2, p.Size.Z / 2
    if math.abs(p.CFrame.LookVector.X) > 0.5 then hx, hz = hz, hx end -- turned a quarter
    return { p.Position.X - hx, p.Position.X + hx, p.Position.Y - hy, p.Position.Y + hy, p.Position.Z - hz, p.Position.Z + hz }
  end
  local function overlap(a, c)
    local e = 0.02
    return a[1] < c[2] - e and c[1] < a[2] - e and a[3] < c[4] - e and c[3] < a[4] - e and a[5] < c[6] - e and c[5] < a[6] - e
  end
  local others = {}
  Shim.walk(ws.FollowerCity.TownSquare, function(p) if p:IsA("BasePart") then others[#others + 1] = p end end)
  local sign = ws.FollowerCity:FindFirstChild("Signpost", true) or ws.FollowerCity:FindFirstChild("DistrictSignpost", true)
  if sign then Shim.walk(sign, function(p) if p:IsA("BasePart") then others[#others + 1] = p end end) end
  local clashes = 0
  Shim.walk(board, function(p)
    if p:IsA("BasePart") then
      for _, o in ipairs(others) do
        if overlap(box(p), box(o)) then clashes = clashes + 1 end
      end
    end
  end)
  check("the board does not overlap the welcome sign, the signpost, the spawn pad or the paving (" .. #others .. " pieces checked)", clashes == 0, clashes)
  local roadClash = 0
  Shim.walk(board, function(p)
    if p:IsA("BasePart") and p.Position.Y - p.Size.Y / 2 < 0.39 then roadClash = roadClash + 1 end
  end)
  check("nothing of the board is below the paving", roadClash == 0, roadClash)

  -- C) it follows the follower count
  local viewer = Shim.addPlayer("viewer"); Shim.spawnCharacter(viewer)
  local other = Shim.addPlayer("other"); Shim.spawnCharacter(other)
  local function welcomes(pl)
    local list = {}
    for _, tt in ipairs(Shim.remotesSentTo(pl, "Toast")) do
      if string.find(tt.args[1], "Welcome,", 1, true) == 1 then list[#list + 1] = tt.args[1] end
    end
    return list
  end
  check("no welcome message for the followers who were already there when the game started", #welcomes(viewer) == 0 and #welcomes(other) == 0)
  local fresh = addRow(db, "board_4")
  Shim.advance(70)
  check("a new follower: the number counts up to 4", text(front, "Number") == "4" and text(back, "Number") == "4", text(front, "Number"))
  check("...and the bar moves", text(front, "Caption") == "Beach district opens at 100 followers - 96 to go" and approx(front.BarTrack.BarFill.Size.X.Scale, 0.04, 1e-9))
  check("every player sees one welcome message", #welcomes(viewer) == 1 and #welcomes(other) == 1 and welcomes(viewer)[1] == "Welcome, @board_4! The city now has 4 followers.", welcomes(viewer)[1])
  addRow(db, "board_5"); addRow(db, "board_6")
  Shim.advance(70)
  check("two arrive together: one message with both names", #welcomes(viewer) == 2 and welcomes(viewer)[2] == "Welcome, @board_5 and @board_6! The city now has 6 followers.", welcomes(viewer)[2])
  check("the number now says 6", text(front, "Number") == "6")
  fresh.house_style = 5
  Shim.advance(70)
  check("a changed house style rebuilds the house but does not welcome the follower again", #welcomes(viewer) == 2, #welcomes(viewer))
  fresh.hidden = true
  Shim.advance(70)
  check("hiding a follower: the number goes down at once and nobody is welcomed", text(front, "Number") == "5" and #welcomes(viewer) == 2, text(front, "Number"))
  fresh.hidden = false
  Shim.advance(70)
  check("showing the follower again: back to 6, and still no second welcome", text(front, "Number") == "6" and #welcomes(viewer) == 2)
  local all = {}
  for _, tt in ipairs(Shim.remotesSentTo(viewer, "Toast")) do all[#all + 1] = tt.args[1] end
  check("no Roblox name in any message (a follower had the Roblox name Builderman)", not string.find(string.lower(table.concat(all, " ")), "builderman", 1, true))
  for i = 1, 70 do addRow(db, "wave_" .. i) end
  Shim.advance(120)
  check("a big wave of followers (70): the board shows the new total", text(front, "Number") == "76" and text(back, "Number") == "76", text(front, "Number"))
  check("...with a single message, not seventy", #welcomes(viewer) == 3 and string.find(welcomes(viewer)[3], "and 67 more", 1, true) ~= nil, welcomes(viewer)[3])
  noThreadErrors("board, following")

  -- D) settings
  db = newDb(); addRow(db, "set_1")
  main, ws = start(db, { PretendFollowerCount = 750, BoardTitle = "citizens" })
  Shim.advance(60)
  local sc = ws.FollowerCity.FollowerBoard.BoardScreen
  check("Pretend count 750: the board uses the same number as the districts", sc.BoardTextFront.Number.Text == "750" and sc.BoardTextFront.Caption.Text == "Park district opens at 1,000 followers - 250 to go")
  check("BoardTitle is shown in capitals", sc.BoardTextFront.Title.Text == "CITIZENS")
  db = newDb(); addRow(db, "set_2")
  main, ws = start(db, { PretendFollowerCount = 12345 })
  Shim.advance(60)
  sc = ws.FollowerCity.FollowerBoard.BoardScreen
  check("12,345 followers: thousand separator, everything open, full bar", sc.BoardTextFront.Number.Text == "12,345" and sc.BoardTextFront.Caption.Text == "Every district is open!" and sc.BoardTextFront.BarTrack.BarFill.Size.X.Scale == 1)
  db = newDb(); addRow(db, "set_3")
  main, ws = start(db, { ShowBoard = false })
  local viewer2 = Shim.addPlayer("viewer2"); Shim.spawnCharacter(viewer2)
  Shim.advance(60)
  addRow(db, "set_4")
  Shim.advance(70)
  check("ShowBoard = false: no board", ws.FollowerCity:FindFirstChild("FollowerBoard") == nil)
  check("...but the welcome message still works", #welcomes(viewer2) == 1 and welcomes(viewer2)[1] == "Welcome, @set_4! The city now has 2 followers.", welcomes(viewer2)[1])
  db = newDb(); addRow(db, "set_5")
  main, ws = start(db, { WelcomeMessages = false })
  local viewer3 = Shim.addPlayer("viewer3"); Shim.spawnCharacter(viewer3)
  Shim.advance(60)
  addRow(db, "set_6")
  Shim.advance(70)
  check("WelcomeMessages = false: the board still counts, nobody gets a message", #welcomes(viewer3) == 0 and ws.FollowerCity.FollowerBoard.BoardScreen.BoardTextFront.Number.Text == "2")
  db = newDb()
  main, ws = start(db, nil, nil, true) -- no Supabase values at all
  Shim.advance(5)
  check("with no Supabase values the empty city still has its board (0 followers)", ws.FollowerCity.FollowerBoard.BoardScreen.BoardTextFront.Number.Text == "0")
  noThreadErrors("board, settings")
end

if should("music") then
  section("25. music: sound numbers, settings for the screens, fading, the MUSIC button")
  local function SS() return game:GetService("SoundService") end
  local function tracks()
    local list = {}
    for _, s in ipairs(SS():GetChildren()) do
      if s.Name:sub(1, 10) == "CityMusic_" then list[#list + 1] = s end
    end
    return list
  end

  -- A) understanding what you typed
  local db = newDb(); addRow(db, "mu_1")
  local main, ws = start(db)
  local M = mods(main)
  local P = M.CS.parseSoundId
  check("a plain number in quotes", P("1234567890") == "1234567890")
  check("a number", P(1234567890) == "1234567890")
  check("rbxassetid:// in front", P("rbxassetid://1234567890") == "1234567890")
  check("a Creator Store link", P("https://create.roblox.com/store/asset/1837879082/Calm-Piano") == "1837879082")
  check("spaces around it", P("  1234567890  ") == "1234567890")
  local a1, a2 = P("")
  local b1, b2 = P(nil)
  local c1, c2 = P("   ")
  check("empty or nothing: no music and no complaint", a1 == nil and a2 == nil and b1 == nil and b2 == nil and c1 == nil and c2 == nil)
  local v, why = P("hello")
  check("a word: refused, and the reason shows what was typed", v == nil and type(why) == "string" and why:find("hello", 1, true) ~= nil, why)
  v, why = P("42")
  check("a number too short to be a sound: refused", v == nil and why ~= nil)
  v, why = P(string.rep("9", 25))
  check("a number far too long: refused", v == nil and why ~= nil)
  v, why = P(-5)
  check("a negative number: refused", v == nil and why ~= nil)
  v, why = P({})
  check("a table: refused", v == nil and why ~= nil)
  v, why = P(true)
  check("true: refused", v == nil and why ~= nil)
  v, why = P(0 / 0)
  check("'not a number': refused", v == nil and why ~= nil)
  noThreadErrors("music, parsing")

  -- B) what the server hands to the players' screens
  db = newDb(); addRow(db, "mu_2")
  main, ws = start(db, { MusicId = "rbxassetid://1111111111", NightMusicId = 2222222222, MusicVolume = 5 })
  M = mods(main)
  Shim.advance(60)
  local folder = game:GetService("ReplicatedStorage"):FindFirstChild("FollowerCitySettings")
  check("the settings are in one folder in ReplicatedStorage", folder ~= nil)
  check("the numbers are cleaned up and the volume is cut to 1", folder:GetAttribute("MusicDay") == "1111111111" and folder:GetAttribute("MusicNight") == "2222222222" and folder:GetAttribute("MusicVolume") == 1)
  check("Ready is set, and the house count is kept up to date", folder:GetAttribute("Ready") == true and folder:GetAttribute("Houses") == 1)
  addRow(db, "mu_2b"); addRow(db, "mu_2c")
  Shim.advance(70)
  check("...it follows the followers (3 houses now)", folder:GetAttribute("Houses") == 3)
  local keys = {}
  for k in pairs(folder:GetAttributes()) do keys[#keys + 1] = k end
  table.sort(keys)
  check("only music, stats flags and counts are in there", table.concat(keys, ",") == "FakeHouses,Houses,MusicDay,MusicNight,MusicVolume,Ready,ShowStats", table.concat(keys, ","))
  local secretLeak = false
  for k, val in pairs(folder:GetAttributes()) do
    if tostring(val):find(db.key, 1, true) or tostring(val):find("supabase", 1, true) then secretLeak = true end
  end
  check("no key and no web address in it", not secretLeak)
  check("the log says what was set", Shim.hasOutput("Music: day 1111111111, night 2222222222, volume 1.", "P"))

  db = newDb(); addRow(db, "mu_3")
  main, ws = start(db, { MusicId = "nonsense", NightMusicId = {}, MusicVolume = "loud" })
  Shim.advance(5)
  folder = game:GetService("ReplicatedStorage").FollowerCitySettings
  check("nonsense: one clear warning each, and no music", Shim.countOutput("Config.MusicId is ignored") == 1 and Shim.countOutput("Config.NightMusicId is ignored") == 1
    and folder:GetAttribute("MusicDay") == "" and folder:GetAttribute("MusicNight") == "")
  check("a volume that is not a number becomes 0.3", folder:GetAttribute("MusicVolume") == 0.3)
  check("no music: no 'Music:' log line", not Shim.hasOutput("Music: day", "P"))
  db = newDb(); addRow(db, "mu_3b")
  main, ws = start(db, { MusicId = "1234567", MusicVolume = -2 })
  Shim.advance(5)
  check("a negative volume becomes 0 (silent)", game:GetService("ReplicatedStorage").FollowerCitySettings:GetAttribute("MusicVolume") == 0)
  noThreadErrors("music, settings")

  -- C) one track, the MUSIC button
  db = newDb(); addRow(db, "mu_4")
  main, ws = start(db, { MusicId = "5550001", StartHour = 12, MusicVolume = 0.4 })
  Shim.advance(5)
  local p1 = Shim.addPlayer("music_a"); Shim.spawnCharacter(p1)
  Shim.advance(1.2)
  local list = tracks()
  local s = SS():FindFirstChild("CityMusic_always")
  check("one track, made from the number: looping, in SoundService (so not 3D)", #list == 1 and s ~= nil and s.SoundId == "rbxassetid://5550001" and s.Looped == true and s.Parent == SS())
  check("it fades in softly (it is not at full volume yet)", s.Volume > 0 and s.Volume < 0.4 and s.Playing == true, s.Volume)
  Shim.advance(5)
  check("...and reaches the volume from Config", near(s.Volume, 0.4, 1e-9) and s.Playing == true, s.Volume)
  local button = pgui(p1):FindFirstChild("MusicButton")
  check("there is a MUSIC button, switched on", button ~= nil and button.Text == "MUSIC: ON" and button.Visible)
  Shim.fireSignal(button, "Activated")
  Shim.advance(0.6)
  check("pressed: silent and paused at once", button.Text == "MUSIC: OFF" and s.Volume == 0 and s.Playing == false, s.Volume)
  Shim.advance(10)
  check("...and it stays off", s.Volume == 0 and s.Playing == false)
  Shim.fireSignal(button, "Activated")
  Shim.advance(1.2)
  check("pressed again: it fades back in", button.Text == "MUSIC: ON" and s.Volume > 0 and s.Volume < 0.4 and s.Playing == true, s.Volume)
  Shim.advance(5)
  check("...to the full volume", near(s.Volume, 0.4, 1e-9))
  noThreadErrors("music, one track")

  -- D) day and night tracks cross-fade
  db = newDb(); addRow(db, "mu_5")
  main, ws = start(db, { MusicId = "1000001", NightMusicId = "2000002", StartHour = 17.9, DayCycle = true, DayMinutes = 12, NightMinutes = 6, MusicVolume = 0.3 })
  local p2 = Shim.addPlayer("music_b"); Shim.spawnCharacter(p2)
  Shim.advance(4.5)
  local d, n = SS():FindFirstChild("CityMusic_day"), SS():FindFirstChild("CityMusic_night")
  check("two tracks: before sunset only the day music is heard", d ~= nil and n ~= nil and #tracks() == 2 and d.Volume > 0 and n.Volume == 0 and d.Playing and not n.Playing, (d and d.Volume or "-") .. "/" .. (n and n.Volume or "-"))
  local step = 0.3 * 0.5 / 4
  local maxSum, bigJumps, prevD, prevN = 0, 0, d.Volume, n.Volume
  for i = 1, 30 do
    Shim.advance(0.5)
    local sum = d.Volume + n.Volume
    if sum > maxSum then maxSum = sum end
    if math.abs(d.Volume - prevD) > step + 1e-9 or math.abs(n.Volume - prevN) > step + 1e-9 then bigJumps = bigJumps + 1 end
    prevD, prevN = d.Volume, n.Volume
  end
  check("across the sunset the volume changes in small steps (no jumps)", bigJumps == 0, bigJumps)
  check("...and the two tracks never get louder together than one track (no double volume)", maxSum <= 0.3 + 1e-9, maxSum)
  check("after sunset: night music at full volume, day music paused and silent", near(n.Volume, 0.3, 1e-9) and n.Playing and d.Volume == 0 and not d.Playing, d.Volume .. "/" .. n.Volume)
  noThreadErrors("music, cross-fade")

  -- E) only a night track / the same track for both / no music
  db = newDb(); addRow(db, "mu_6")
  main, ws = start(db, { MusicId = "", NightMusicId = "3000003", StartHour = 12, DayCycle = false })
  local p3 = Shim.addPlayer("music_c"); Shim.spawnCharacter(p3)
  Shim.advance(8)
  n = SS():FindFirstChild("CityMusic_night")
  check("only a night track: a quiet day", #tracks() == 1 and n ~= nil and n.Volume == 0 and not n.Playing)
  game:GetService("Lighting").ClockTime = 22
  Shim.advance(6)
  check("...and it plays when it gets dark", near(n.Volume, 0.3, 1e-9) and n.Playing)
  db = newDb(); addRow(db, "mu_7")
  main, ws = start(db, { MusicId = "4000004", NightMusicId = "4000004", StartHour = 22, DayCycle = false })
  local p4 = Shim.addPlayer("music_d"); Shim.spawnCharacter(p4)
  Shim.advance(8)
  check("the same number for day and night: one track that just keeps playing", #tracks() == 1 and tracks()[1].Name == "CityMusic_always" and tracks()[1].Playing)
  db = newDb(); addRow(db, "mu_8")
  main, ws = start(db)
  local p5 = Shim.addPlayer("music_e"); Shim.spawnCharacter(p5)
  Shim.advance(8)
  check("no music numbers: no sound and no button", #tracks() == 0 and pgui(p5):FindFirstChild("MusicButton") == nil)
  noThreadErrors("music, other setups")

  -- F) a sound that Roblox refuses to load
  Shim.assetStatus["rbxassetid://6000006"] = Enum.AssetFetchStatus.Failure
  db = newDb(); addRow(db, "mu_9")
  main, ws = start(db, { MusicId = "6000006", StartHour = 12 })
  local p6 = Shim.addPlayer("music_f"); Shim.spawnCharacter(p6)
  Shim.advance(10)
  check("a sound that cannot be loaded: one clear warning with its number", Shim.countOutput("The music 6000006 could not be loaded") == 1)
  check("...it stays silent and the button disappears (nothing left to switch off)", tracks()[1].Volume == 0 and not tracks()[1].Playing and pgui(p6):FindFirstChild("MusicButton").Visible == false)
  Shim.advance(30)
  check("...and the warning is not repeated", Shim.countOutput("could not be loaded") >= 1 and Shim.countOutput("The music 6000006 could not be loaded") == 1)
  Shim.assetStatus["rbxassetid://7000007"] = Enum.AssetFetchStatus.Failure
  db = newDb(); addRow(db, "mu_10")
  main, ws = start(db, { MusicId = "6100006", NightMusicId = "7000007", StartHour = 12, DayCycle = false })
  local p7 = Shim.addPlayer("music_g"); Shim.spawnCharacter(p7)
  Shim.advance(10)
  d, n = SS():FindFirstChild("CityMusic_day"), SS():FindFirstChild("CityMusic_night")
  check("one of two sounds fails: only that one is reported, the other keeps playing, the button stays", Shim.countOutput("The music 7000007 could not be loaded") == 1 and Shim.countOutput("The music 6100006") == 0
    and d.Playing and near(d.Volume, 0.3, 1e-9) and pgui(p7):FindFirstChild("MusicButton").Visible == true)
  Shim.assetStatus["rbxassetid://7000007"] = nil
  Shim.assetStatus["rbxassetid://6000006"] = nil
  noThreadErrors("music, failing sounds")

  -- F2) a good sound that is a little slow to say "loaded" must not be given up on
  Shim.soundLag["rbxassetid://9000009"] = 3
  db = newDb(); addRow(db, "mu_12")
  main, ws = start(db, { MusicId = "9000009", StartHour = 12, DayCycle = false })
  local p9 = Shim.addPlayer("music_slow"); Shim.spawnCharacter(p9)
  Shim.advance(14)
  s = SS():FindFirstChild("CityMusic_always")
  check("a slow but good sound (loaded 3 seconds late): no warning, it plays at full volume", Shim.countOutput("could not be loaded") == 0
    and s.IsLoaded == true and s.Playing == true and near(s.Volume, 0.3, 1e-9), s.Volume)
  check("...and the MUSIC button stays", pgui(p9):FindFirstChild("MusicButton").Visible == true)
  Shim.soundLag["rbxassetid://9000009"] = nil

  -- F3) a sound that times out: it gets about ten seconds, then one clear warning
  Shim.assetStatus["rbxassetid://9100009"] = Enum.AssetFetchStatus.TimedOut
  db = newDb(); addRow(db, "mu_13")
  main, ws = start(db, { MusicId = "9100009", StartHour = 12, DayCycle = false })
  local p10 = Shim.addPlayer("music_timeout"); Shim.spawnCharacter(p10)
  Shim.advance(6)
  check("a sound that timed out: still given a chance after 6 seconds (no warning yet)", Shim.countOutput("The music 9100009 could not be loaded") == 0)
  Shim.advance(8)
  check("...and after about ten seconds one warning, no music, no button", Shim.countOutput("The music 9100009 could not be loaded") == 1
    and pgui(p10):FindFirstChild("MusicButton").Visible == false and SS():FindFirstChild("CityMusic_always").Volume == 0)
  Shim.assetStatus["rbxassetid://9100009"] = nil

  -- F4) a refused sound (Failure) is reported straight away, not after the waiting time
  Shim.assetStatus["rbxassetid://9200009"] = Enum.AssetFetchStatus.Failure
  db = newDb(); addRow(db, "mu_14")
  main, ws = start(db, { MusicId = "9200009", StartHour = 12, DayCycle = false })
  local p11 = Shim.addPlayer("music_refused"); Shim.spawnCharacter(p11)
  Shim.advance(3)
  check("a refused sound is reported within a few seconds", Shim.countOutput("The music 9200009 could not be loaded") == 1)
  Shim.assetStatus["rbxassetid://9200009"] = nil
  noThreadErrors("music, slow, timed-out and refused sounds")

  -- G) the settings never arrive
  db = newDb(); addRow(db, "mu_11")
  main, ws = start(db, { MusicId = "8000008" })
  game:GetService("ReplicatedStorage").FollowerCitySettings:Destroy()
  local p8 = Shim.addPlayer("music_h"); Shim.spawnCharacter(p8)
  Shim.advance(40)
  check("no settings from the server: one warning, no music, no crash", Shim.countOutput("The settings from the server did not arrive") == 1 and #tracks() == 0)
  noThreadErrors("music, missing settings")
end

if should("perf") then
  section("26. speed: shadows, characters, phones, the stats box and the stress test")

  -- A) houses are light
  local db = demoDb(12)
  local main, ws = start(db, { ShowCharacters = false })
  Shim.advance(60)
  local partsTotal, unanchored, noShadow, smallWithShadow, bigNoShadow, houseN = 0, 0, 0, 0, 0, 0
  for _, h in ipairs(ws.FollowerCity.Houses:GetChildren()) do
    houseN = houseN + 1
    Shim.walk(h, function(p)
      if p:IsA("BasePart") then
        partsTotal = partsTotal + 1
        if not p.Anchored then unanchored = unanchored + 1 end
        local biggest = math.max(p.Size.X, p.Size.Y, p.Size.Z)
        if p.CastShadow == false then noShadow = noShadow + 1 end
        if biggest <= 2.5 and p.CastShadow ~= false then smallWithShadow = smallWithShadow + 1 end
      end
    end)
  end
  local avg = partsTotal / houseN
  io.write(string.format("   (%d houses: %.1f parts each on average, %.0f%% of the parts have no shadow)\n", houseN, avg, 100 * noShadow / partsTotal))
  check("12 houses, every part anchored", houseN == 12 and unanchored == 0, unanchored)
  check("a house is light: 70 parts or fewer on average", avg <= 70, avg)
  check("every tiny part (2.5 studs or less) skips its shadow", smallWithShadow == 0, smallWithShadow)
  check("a good share of the parts save the shadow work (at least 25%)", noShadow / partsTotal >= 0.25, noShadow / partsTotal)
  local firstHouse = ws.FollowerCity.Houses:GetChildren()[1]
  local bigShadow = false
  Shim.walk(firstHouse, function(p) if p:IsA("BasePart") and p.Name:find("Wall") and p.CastShadow then bigShadow = true end end)
  check("walls and roofs still cast shadows", bigShadow)
  noThreadErrors("perf, houses")

  -- B) characters: no state machine, smaller animation circle on phones
  db = demoDb(5)
  main, ws = start(db)
  Shim.advance(40)
  local allOff = true
  for _, m in ipairs(ws.FollowerCity.Characters:GetChildren()) do
    if m:FindFirstChildOfClass("Humanoid").EvaluateStateMachine ~= false then allOff = false end
  end
  check("every follower character has its Humanoid state machine switched off", npcCount(ws) == 5 and allOff, npcCount(ws))
  local cf = ws.FollowerCity.Characters
  check("default circle: 160 studs on a computer, 96 on a phone", cf:GetAttribute("AnimationDistance") == 160 and near(cf:GetAttribute("MobileAnimationDistance"), 96, 1e-9), cf:GetAttribute("MobileAnimationDistance"))
  local function phoneDistance(overrides)
    local d = newDb(); addRow(d, "pd")
    local o = { CharacterAnimationDistance = 100 }
    for k, val in pairs(overrides) do o[k] = val end
    local _, w = start(d, o)
    Shim.advance(10)
    return w.FollowerCity.Characters:GetAttribute("MobileAnimationDistance")
  end
  check("factor 0.5 of 100 = 50", near(phoneDistance({ MobileAnimationFactor = 0.5 }), 50, 1e-9))
  check("a factor above 1 is cut to 1 (never more than on a computer)", near(phoneDistance({ MobileAnimationFactor = 5 }), 100, 1e-9))
  check("a silly factor falls back to 0.6", near(phoneDistance({ MobileAnimationFactor = "x" }), 60, 1e-9))
  check("a tiny factor is cut to 0.2 (20 studs at least)", near(phoneDistance({ MobileAnimationFactor = 0.01, CharacterAnimationDistance = 40 }), 20, 1e-9) or near(phoneDistance({ MobileAnimationFactor = 0.01, CharacterAnimationDistance = 40 }), 20, 1e-9))

  -- C) the idle animation on a phone, a computer and a touch laptop
  local function animatesAt(distance, touch, keyboard)
    local d = newDb()
    for i = 1, 3 do addRow(d, "ph_" .. i) end
    local _, w = start(d)
    Shim.advance(30)
    local uis = game:GetService("UserInputService")
    uis.TouchEnabled = touch
    uis.KeyboardEnabled = keyboard
    local pl = Shim.addPlayer("device"); Shim.spawnCharacter(pl)
    local npc = npcOf(w, 1)
    local rp = rootOf(npc).Position
    Shim.setCamera(pl, Vector3.new(rp.X + distance, 10, rp.Z))
    Shim.advance(2)
    return #Shim.playingTracks(npc) == 1
  end
  check("a computer: a character 120 studs away moves", animatesAt(120, false, true))
  check("a touch laptop (it has a keyboard) counts as a computer", animatesAt(120, true, true))
  check("a phone: a character 120 studs away stands still (the circle is 96)", not animatesAt(120, true, false))
  check("a phone: a character 70 studs away moves", animatesAt(70, true, false))
  noThreadErrors("perf, phones")

  -- D) the stats box
  db = demoDb(6)
  main, ws = start(db, { ShowStats = true, ShowCharacters = false })
  Shim.advance(40)
  local sp = Shim.addPlayer("stats"); Shim.spawnCharacter(sp)
  Shim.advance(3)
  local box = pgui(sp):FindFirstChild("StatsBox")
  check("ShowStats = true: a small box appears", box ~= nil)
  check("it shows the frame rate", box.Fps.Text:match("^FPS %d+") ~= nil, box.Fps.Text)
  check("...in green when it is smooth", box.Fps.TextColor3 == Color3.fromRGB(46, 204, 150))
  check("it shows how many of the houses are loaded on this screen", box.Houses.Text == "Houses loaded: 6 of 6", box.Houses.Text)
  check("it says streaming is on", box.Streaming.Text:find("ON", 1, true) ~= nil, box.Streaming.Text)
  game:GetService("Workspace").StreamingEnabled = false
  Shim.advance(2)
  check("...and warns loudly when it is off", box.Streaming.Text:find("OFF", 1, true) ~= nil and box.Streaming.Text:find("turn it on", 1, true) ~= nil, box.Streaming.Text)
  check("no TEST MODE line without the stress test", box:FindFirstChild("TestMode") == nil)
  db = demoDb(3)
  main, ws = start(db, { ShowCharacters = false })
  local sp2 = Shim.addPlayer("nostats"); Shim.spawnCharacter(sp2)
  Shim.advance(5)
  check("by default there is no stats box", pgui(sp2):FindFirstChild("StatsBox") == nil)
  noThreadErrors("perf, stats box")

  -- E) the stress test
  local MS = mods(main)
  local function countFor(value)
    MS.Config.FakeFollowers = value
    return MS.ST.count()
  end
  check("FakeFollowers: 0, nothing, a word and a negative number all mean 'off'", countFor(0) == 0 and countFor(nil) == 0 and countFor("abc") == 0 and countFor(-5) == 0 and countFor(0 / 0) == 0)
  check("a number in quotes works, decimals are cut off", countFor("600") == 600 and countFor(12.7) == 12)
  check("more than 3000 is cut to 3000, with one warning", countFor(5000) == 3000 and countFor(99999) == 3000 and Shim.countOutput("the most the test allows is 3000") == 1)
  MS.Config.FakeFollowers = 0
  check("switched off: the list is returned untouched", (function() local rows = { { id = 1 } }; return MS.ST.addRows(rows) == rows end)())
  MS.Config.FakeFollowers = 3000
  local many = MS.ST.addRows({})
  local idsUnique, plotsUnique, seenId, seenPlot = true, true, {}, {}
  for _, r in ipairs(many) do
    if seenId[r.id] then idsUnique = false end
    if seenPlot[r.plot_number] then plotsUnique = false end
    seenId[r.id], seenPlot[r.plot_number] = true, true
  end
  check("3000 pretend followers: unique ids and plots 1 to 3000, all marked as pretend", #many == 3000 and idsUnique and plotsUnique and many[3000].plot_number == 3000 and MS.ST.isFake(many[1].id) and not MS.ST.isFake(5))
  MS.Config.FakeFollowers = 0

  db = newDb()
  for i = 1, 3 do addRow(db, "real_" .. i) end
  local before = #Shim.httpLog
  main, ws = start(db, { FakeFollowers = 40 })
  MS = mods(main)
  local sp3 = Shim.addPlayer("tester"); Shim.spawnCharacter(sp3)
  Shim.advance(80)
  check("40 pretend houses stand behind the 3 real ones", houseCount(ws) == 43 and MS.FS.getCount() == 43, houseCount(ws))
  check("plots 1-3 are real followers, 4 to 43 are the pretend ones", signText(houseByPlot(ws, 1)) == "@real_1" and signText(houseByPlot(ws, 4)) == "@testhouse_1" and signText(houseByPlot(ws, 43)) == "@testhouse_40")
  check("every pretend house has a character too", npcCount(ws) == 43, npcCount(ws))
  local onlyReads = true
  for i = 1, #Shim.httpLog do if Shim.httpLog[i].Method ~= "GET" then onlyReads = false end end
  check("nothing is ever written to Supabase (only reading requests)", onlyReads and #Shim.httpLog > 0)
  check("the loud reminder is printed as a warning", Shim.hasOutput("TEST MODE: Config.FakeFollowers is 40, so 40 pretend houses", "W"))
  check("a summary line tells how big the city is", Shim.hasOutput("Stress test: 43 houses (", "P") and Shim.hasOutput("studs.", "P") and not Shim.hasOutput("0 characters", "P"))
  check("...and the characters report themselves once they all stand in the city", Shim.hasOutput("Characters ready: 0 with a real Roblox avatar, 43 plain", "P"))
  check("...and how to check the frame rate (once)", Shim.countOutput("Stress test: now check the frame rate") == 1)
  check("the board and the districts count the pretend houses", ws.FollowerCity.FollowerBoard.BoardScreen.BoardTextFront.Number.Text == "43")
  local stats = pgui(sp3):FindFirstChild("StatsBox")
  check("the stats box appears by itself, with an orange TEST MODE line", stats ~= nil and stats:FindFirstChild("TestMode") ~= nil and stats.TestMode.Text == "TEST MODE: 40 pretend houses", stats and stats:FindFirstChild("TestMode") and stats.TestMode.Text)
  local fiveBefore = houseByPlot(ws, 5)
  addRow(db, "real_4")
  Shim.advance(70)
  check("a real follower arrives: the pretend house on that plot makes room", houseCount(ws) == 43 and signText(houseByPlot(ws, 4)) == "@real_4", houseCount(ws))
  check("...and no false skipped-row warning is printed", not Shim.hasOutput("rows skipped because they looked wrong"))
  check("...and the other pretend houses are not touched (same houses, no rebuild)", houseByPlot(ws, 5) == fiveBefore and signText(houseByPlot(ws, 43)) == "@testhouse_40")
  -- Supabase suddenly says "nobody": real houses must not vanish after a single odd answer
  local saved = db.rows
  db.rows = {}
  Shim.advance(60)
  check("one empty answer from Supabase changes nothing, even with the test on", houseCount(ws) == 43, houseCount(ws))
  Shim.advance(120)
  check("when 'nobody' is said again the real houses go, the pretend ones stay", houseCount(ws) == 40, houseCount(ws))
  db.rows = saved
  Shim.advance(120)
  check("the real followers come back by themselves", houseCount(ws) == 43, houseCount(ws))

  -- FakeFollowers > 0 with 0 real followers and no version view must not falsely trigger empty-city safety net
  local emptyDb = newDb(); emptyDb.hasVersionView = false
  start(emptyDb, { FakeFollowers = 20, ShowCharacters = false })
  Shim.advance(180)
  check("FakeFollowers with 0 real rows and no version view triggers no false empty-city warning", not Shim.hasOutput("Checking again before removing", "W"))
  noThreadErrors("perf, stress test")

  db = demoDb(3)
  main, ws = start(db)
  Shim.advance(60)
  check("FakeFollowers = 0: no reminder, no summary, no stats box", not Shim.hasOutput("TEST MODE", "W") and not Shim.hasOutput("Stress test", "P"))

  -- F) 700 pretend followers: the city stays correct and complete
  db = newDb()
  for i = 1, 5 do addRow(db, "scale_" .. i) end
  main, ws = start(db, { FakeFollowers = 700, ShowCharacters = false })
  MS = mods(main)
  Shim.advance(400)
  check("705 houses stand in the city", houseCount(ws) == 705 and MS.FS.getCount() == 705, houseCount(ws))
  local plots, dup, unanch, partsAll, outside = {}, 0, 0, 0, 0
  local half = MS.CL.getHalfSize()
  for _, h in ipairs(ws.FollowerCity.Houses:GetChildren()) do
    local pn = h:GetAttribute("PlotNumber")
    if plots[pn] then dup = dup + 1 end
    plots[pn] = true
    Shim.walk(h, function(p)
      if p:IsA("BasePart") then
        partsAll = partsAll + 1
        if not p.Anchored then unanch = unanch + 1 end
        if math.abs(p.Position.X) > half or math.abs(p.Position.Z) > half then outside = outside + 1 end
      end
    end)
  end
  check("no two houses share a plot, every part is anchored, every house is inside the city", dup == 0 and unanch == 0 and outside == 0, dup .. "/" .. unanch .. "/" .. outside)
  io.write(string.format("   (705 houses = %d parts, %.1f per house; the city is %d x %d studs, %d plots)\n", partsAll, partsAll / 705, half * 2, half * 2, MS.CL.capacity()))
  check("a house costs about 50 parts, so 705 houses are about 35,000 parts (a phone with streaming only loads the ones near it)", partsAll / 705 < 70, partsAll / 705)
  check("the beach and the hill are open (705 followers), the park is not", districtNames(ws) == "District_Beach,District_Hill", districtNames(ws))
  check("the board says 705 and the park needs 295 more", ws.FollowerCity.FollowerBoard.BoardScreen.BoardTextFront.Number.Text == "705" and ws.FollowerCity.FollowerBoard.BoardScreen.BoardTextFront.Caption.Text == "Park district opens at 1,000 followers - 295 to go")
  check("the summary line shows 705 houses", Shim.hasOutput("Stress test: 705 houses (", "P"))
  local lampCount, windowCount = #taggedLamps(), #taggedWindows()
  game:GetService("Lighting").ClockTime = 22
  local t0 = os.clock()
  Shim.advance(10)
  check("night falls on all " .. windowCount .. " windows and " .. lampCount .. " lamps within a few seconds", allMaterial(taggedWindows(), "Neon") and allMaterial(taggedLamps(), "Neon"))
  noThreadErrors("perf, 700 houses")
end

if should("privacy") then
  section("22. privacy sweep: no Roblox names or ids anywhere the other players (or the page) can see")
  local SECRETS = { "zz_robloxonly_q", "987654", "another_secret_name", "424242" }
  local db = newDb()
  local f1 = addRow(db, "priv_a", { roblox = "Zz_RobloxOnly_Q", rid = 987654, style = 7 })
  local f2 = addRow(db, "priv_b", { roblox = "Another_Secret_Name", rid = 424242, style = 8 })
  local f3 = addRow(db, "priv_c", { style = 9 })
  local f4 = addRow(db, "teja_priyan_007", { roblox = "Zz_RobloxOnly_Q", rid = 987654, style = 9 })
  local main, ws = start(db, { PretendFollowerCount = 100 }, userSetup({ zz_robloxonly_q = 987654, another_secret_name = 424242 }))
  local M = mods(main)
  Shim.advance(40)
  local me = Shim.addPlayer("Zz_RobloxOnly_Q", 987654); Shim.spawnCharacter(me)
  local by = Shim.addPlayer("Bystander", 31337); Shim.spawnCharacter(by)
  Shim.advance(3)
  Shim.click(me, houseByPlot(ws, f1.plot_number), { ignoreDistance = true })
  Shim.advance(0.5)
  Shim.click(by, npcOf(ws, f2.id):FindFirstChild("Head"), { ignoreDistance = true })
  Shim.advance(0.5)
  Shim.click(by, houseByPlot(ws, f1.plot_number), { ignoreDistance = true })
  Shim.advance(0.5)
  Shim.click(by, houseByPlot(ws, f4.plot_number), { ignoreDistance = true })
  M.HI.toastAll("hello everyone")
  Shim.advance(2)
  check("the follower with a real avatar has a real character, the other one too", npcCount(ws) == 4 and Shim.avatarOf(npcOf(ws, f1.id)) == 987654 and Shim.avatarOf(npcOf(ws, f2.id)) == 424242 and Shim.avatarOf(npcOf(ws, f4.id)) == 987654)
  local byCards = Shim.remotesSentTo(by, "ShowHouse")
  local sigCard = shown(byCards[#byCards]) or {}
  check("signature palace click card uses identical 5-field format with zero extra metadata",
    keyCount(sigCard) == 5 and sigCard.name == "@teja_priyan_007" and sigCard.plot == f4.plot_number and sigCard.style == "Royal palace" and sigCard.mine == false,
    tostring(sigCard.name) .. "/" .. tostring(sigCard.style))

  local function leaksIn(text)
    local lower = tostring(text):lower()
    for _, secret in ipairs(SECRETS) do
      if lower:find(secret, 1, true) then return secret end
    end
    return nil
  end
  local problems = {}
  local ownCharacters = {} -- Roblox itself names a player's character after the player; that is not ours to hide
  for _, pl in ipairs(game:GetService("Players"):GetChildren()) do
    if pl.Character then ownCharacters[pl.Character] = true end
  end
  local function inspect(inst, where)
    if inst._class == "Player" then
      -- a Player object is Roblox's own: its name and id are public Roblox data. Only what WE put on it counts.
      for k, v in pairs(inst._attrs) do problems[#problems + 1] = where .. "/Player attribute " .. k .. " = " .. tostring(v) end
      return
    end
    local hit = (not ownCharacters[inst]) and leaksIn(inst._props.Name)
    if hit then problems[#problems + 1] = where .. "/" .. tostring(inst._props.Name) .. " (name)" end
    for k, v in pairs(inst._attrs) do
      local h = leaksIn(k) or leaksIn(v)
      if h then problems[#problems + 1] = where .. "/" .. tostring(inst._props.Name) .. " attribute " .. k end
    end
    for k, v in pairs(inst._props) do
      if type(v) == "string" or type(v) == "number" then
        if k ~= "UserId" and not (k == "Name" and ownCharacters[inst]) and leaksIn(v) then problems[#problems + 1] = where .. "/" .. tostring(inst._props.Name) .. "." .. k end
      end
    end
  end
  local function sweep(root, where)
    inspect(root, where)
    Shim.walk(root, function(i) inspect(i, where) end)
  end
  for _, svc in ipairs({ "Workspace", "ReplicatedStorage", "Lighting", "StarterGui", "StarterPlayer", "ReplicatedFirst" }) do
    local ok, service = pcall(function() return game:GetService(svc) end)
    if ok and service then sweep(service, svc) end
  end
  for _, pl in ipairs(game:GetService("Players"):GetChildren()) do
    inspect(pl, "Players")
    for _, child in ipairs(pl:GetChildren()) do
      if child._class ~= "PlayerGui" then sweep(child, "Players/" .. pl.Name) end
    end
  end
  check("nothing in the Workspace, ReplicatedStorage, Lighting, Starter* or on the Player objects carries a Roblox name or id", #problems == 0, problems[1])

  -- the player's own screen: only that player's own Instagram name and plot (their house)
  local ownProblems = {}
  for _, pl in ipairs({ me, by }) do
    sweep(pgui(pl), "PlayerGui/" .. pl.Name)
  end
  check("not even the players' own screens carry a Roblox name or id", #problems == 0, problems[1])
  check("the follower's own screen knows their Instagram name and plot (and that is all)", pgui(me):GetAttribute("HomeName") == "@priv_a" and pgui(me):GetAttribute("HomePlot") == f1.plot_number
    and keyCount(pgui(me):GetAttributes()) == 3, keyCount(pgui(me):GetAttributes()))
  check("the bystander's screen knows nothing about anybody's house", keyCount(pgui(by):GetAttributes()) == 0)

  -- everything that was ever sent through the two channels
  local sentProblems = {}
  local function flatten(v, out)
    if type(v) == "table" then for k, x in pairs(v) do flatten(k, out); flatten(x, out) end else out[#out + 1] = tostring(v) end
  end
  local sentCount = 0
  for _, entry in ipairs(Shim.remoteLog) do
    sentCount = sentCount + 1
    local texts = {}
    for i = 1, entry.args.n do flatten(entry.args[i], texts) end
    for _, t in ipairs(texts) do if leaksIn(t) then sentProblems[#sentProblems + 1] = entry.event .. ": " .. t end end
  end
  check("everything sent to the players (" .. sentCount .. " messages) is free of Roblox names and ids", sentCount >= 4 and #sentProblems == 0, sentProblems[1])
  check("the server never asks the players' computers for anything", (function()
    local folder = game:GetService("ReplicatedStorage").FollowerCityRemotes
    for _, r in ipairs(folder:GetChildren()) do
      if #Shim.signalOf(r, "OnServerEvent")._conns > 0 then return false end
    end
    return true end)())
  noThreadErrors("privacy")
end

io.write(string.format("\n%d checks passed, %d failed\n", passed, failed))
os.exit(failed == 0 and 0 or 1)
