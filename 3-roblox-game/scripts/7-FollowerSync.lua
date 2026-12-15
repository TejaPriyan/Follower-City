--[[
FOLLOWER CITY  -  FollowerSync
TYPE: ModuleScript      NAME: FollowerSync      PARENT: Main (the Script inside ServerScriptService)

Every 30-60 seconds it asks Supabase who should have a house, then:
  - builds a house for every new follower, on their plot
  - rebuilds a house if you changed its style
  - changes the sign if you edited the name
  - removes the house of anyone you deleted or hid
The server never has to restart. If Supabase is slow or says "too many requests",
the game waits longer and tries again by itself.

You never need to edit this one.
]]

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)
local Client = require(script.Parent.SupabaseClient)
local CityLayout = require(script.Parent.CityLayout)
local HouseBuilder = require(script.Parent.HouseBuilder)
local StressTest = require(script.Parent.StressTest)

local FollowerSync = {}

local houses = {} -- [followerId] = { data = cleanRow, model = Model }
local plotOwner = {} -- [plotNumber] = followerId
local houseCount = 0
local listeners = { added = {}, updated = {}, removed = {}, synced = {} }
local lastVersion = nil
local useVersionCheck = true
local syncedOnce = false
local emptyAnswers = 0
local started = false
local lastProblem = nil
local lastProblemTime = 0

----------------------------------------------------------------------
-- other scripts (characters, click panel, player homes, districts) listen for changes:
--   FollowerSync.onHouseAdded(function(followerId, entry) ... end)
--   entry.model is the house, entry.data holds the follower's details
-- A listener must never wait (no task.wait inside it); it should start its own task.spawn for slow work.
----------------------------------------------------------------------
function FollowerSync.onHouseAdded(callback)
	table.insert(listeners.added, callback)
end

function FollowerSync.onHouseUpdated(callback)
	table.insert(listeners.updated, callback)
end

function FollowerSync.onHouseRemoved(callback)
	table.insert(listeners.removed, callback)
end

-- Called after every check that changed something (and after the very first one): callback(houseCount)
function FollowerSync.onSynced(callback)
	table.insert(listeners.synced, callback)
end

function FollowerSync.getCount()
	return houseCount
end

function FollowerSync.getHouses()
	return houses
end

function FollowerSync.getHouseByPlot(plotNumber)
	local id = plotOwner[plotNumber]
	return id and houses[id] or nil
end

local function fire(kind, id, entry)
	for _, callback in ipairs(listeners[kind]) do
		local ok, err = pcall(callback, id, entry)
		if not ok then
			Util.warn("A listener failed: " .. tostring(err))
		end
	end
end

local function fireSynced()
	for _, callback in ipairs(listeners.synced) do
		local ok, err = pcall(callback, houseCount)
		if not ok then
			Util.warn("A listener failed: " .. tostring(err))
		end
	end
end

----------------------------------------------------------------------
-- checking what Supabase sent (never trust anything that comes from the internet)
----------------------------------------------------------------------
local function wholeNumber(value, minimum)
	return type(value) == "number" and value == math.floor(value) and value >= minimum
end

local function cleanRow(raw)
	if type(raw) ~= "table" then
		return nil
	end
	if not wholeNumber(raw.id, 1) or not wholeNumber(raw.plot_number, 1) then
		return nil
	end
	local name = raw.display_name
	if type(name) ~= "string" or #name < 1 or #name > 30 or not string.match(name, "^[a-z0-9%._]+$") then
		return nil
	end
	local robloxName = raw.roblox_username
	if type(robloxName) ~= "string" or #robloxName < 3 or #robloxName > 20 or not string.match(robloxName, "^[A-Za-z0-9_]+$") then
		robloxName = nil
	end
	local robloxId = raw.roblox_user_id
	if not wholeNumber(robloxId, 1) then
		robloxId = nil
	end
	return {
		id = raw.id,
		plot_number = raw.plot_number,
		display_name = name,
		house_style = math.floor(math.clamp(tonumber(raw.house_style) or 1, 1, HouseBuilder.STYLE_COUNT)),
		roblox_username = robloxName,
		roblox_user_id = robloxId,
		created_at = (type(raw.created_at) == "string") and raw.created_at or "",
	}
end

----------------------------------------------------------------------
-- adding and removing houses
----------------------------------------------------------------------
local function removeHouse(id)
	local entry = houses[id]
	if not entry then
		return
	end
	houses[id] = nil
	houseCount = houseCount - 1
	if plotOwner[entry.data.plot_number] == id then
		plotOwner[entry.data.plot_number] = nil
	end
	fire("removed", id, entry)
	entry.model:Destroy()
end

local function addHouse(row)
	if plotOwner[row.plot_number] then
		Util.warn(string.format("Plot %d is already taken, so @%s was skipped.", row.plot_number, row.display_name))
		return false
	end
	local plot = CityLayout.plotInfo(row.plot_number)
	local ok, result = pcall(HouseBuilder.build, row, plot)
	if not ok then
		Util.warn(string.format("Could not build the house for @%s: %s", row.display_name, tostring(result)))
		return false
	end
	result.Parent = CityLayout.getHousesFolder()
	local entry = { data = row, model = result }
	houses[row.id] = entry
	houseCount = houseCount + 1
	plotOwner[row.plot_number] = row.id
	fire("added", row.id, entry)
	return true
end

-- Checks every row; returns the good ones sorted by plot, a lookup by id, and how many were skipped.
local function cleanList(rows)
	local wanted = {}
	local list = {}
	local claimed = {}
	local skipped = 0
	for _, raw in ipairs(rows) do
		local row = cleanRow(raw)
		if not row or wanted[row.id] or claimed[row.plot_number] then
			skipped = skipped + 1
		else
			wanted[row.id] = row
			claimed[row.plot_number] = true
			list[#list + 1] = row
		end
	end
	table.sort(list, function(a, b)
		return a.plot_number < b.plot_number
	end)
	return list, wanted, skipped
end

-- Makes the city match the (checked) list from Supabase. Returns counts for the log.
local function applyRows(list, wanted, skipped)
	local stats = { added = 0, updated = 0, removed = 0, failed = 0, skipped = skipped }

	-- 1) take away houses that are gone, hidden, or need a different look
	local rebuilding = {}
	for id, entry in pairs(houses) do
		local row = wanted[id]
		if not row then
			removeHouse(id)
			stats.removed = stats.removed + 1
		elseif row.plot_number ~= entry.data.plot_number
			or row.house_style ~= entry.data.house_style
			or HouseBuilder.isSignatureName(row.display_name) ~= HouseBuilder.isSignatureName(entry.data.display_name)
		then
			rebuilding[id] = true
			removeHouse(id)
		end
	end

	-- 2) make sure there are enough plots (a new ring is added when the city fills up)
	local highest = 0
	for _, row in ipairs(list) do
		if row.plot_number > highest then
			highest = row.plot_number
		end
	end
	local plotsAhead = math.floor(Util.number(Config.PlotsAhead, 20, 0, 500))
	if CityLayout.ensureCapacity(highest + plotsAhead) then
		Util.log(string.format("The city grew: it now has %d plots.", CityLayout.capacity()))
	end

	-- 3) build new houses, update changed names
	local built = 0
	local buildsPerStep = math.floor(Util.number(Config.BuildsPerStep, 4, 1, 100))
	for _, row in ipairs(list) do
		local entry = houses[row.id]
		if not entry then
			if addHouse(row) then
				if rebuilding[row.id] then
					stats.updated = stats.updated + 1
				else
					stats.added = stats.added + 1
				end
				built = built + 1
				if built % buildsPerStep == 0 then
					task.wait() -- a short breather so the server stays smooth
				end
			else
				stats.failed = stats.failed + 1
			end
		elseif entry.data.display_name ~= row.display_name
			or entry.data.roblox_username ~= row.roblox_username
			or entry.data.roblox_user_id ~= row.roblox_user_id
			or entry.data.created_at ~= row.created_at
		then
			entry.data = row
			HouseBuilder.updateDetails(entry.model, row)
			stats.updated = stats.updated + 1
			fire("updated", row.id, entry)
		end
	end
	return stats
end

----------------------------------------------------------------------
-- one check, and the loop that repeats it
----------------------------------------------------------------------
local function hasRealHouses()
	for id in pairs(houses) do
		if not StressTest.isFake(id) then
			return true
		end
	end
	return false
end

-- Returns true, or false plus a message (and maybe a number of seconds Supabase asked us to wait).
local function pollOnce()
	local version = nil
	if useVersionCheck then
		local info, problem = Client.fetchVersion()
		if info then
			version = info.version
			if version == lastVersion then
				if Config.Debug then
					Util.log("Checked Supabase: nothing changed.")
				end
				return true
			end
		elseif problem.kind == "missing" then
			useVersionCheck = false
			Util.log("Tip: run 1-database/04-city-version.sql in Supabase to use much less data. Downloading the whole list each time until then.")
		else
			return false, problem.message, problem.retryAfter
		end
	end

	local rows, problem = Client.fetchFollowers()
	if not rows then
		return false, problem.message, problem.retryAfter
	end

	local list, wanted, skipped = cleanList(rows)

	-- Safety net: one empty answer must never wipe the whole city (for example if a rule
	-- in Supabase was changed by mistake). Only believe "nobody" when it is said twice in a row.
	if #list == 0 and hasRealHouses() then
		emptyAnswers = emptyAnswers + 1
		if emptyAnswers < 2 then
			return false, "Supabase sent no usable followers, but the city has houses. Checking again before removing them."
		end
	end
	emptyAnswers = 0

	-- TESTING ONLY (Config.FakeFollowers): pretend followers are added behind the real ones.
	if StressTest.count() > 0 then
		list, wanted, skipped = cleanList(StressTest.addRows(rows))
	end

	local stats = applyRows(list, wanted, skipped)
	if stats.failed == 0 then
		lastVersion = version
	else
		lastVersion = nil -- try the failed houses again next time
	end

	local changed = stats.added + stats.updated + stats.removed + stats.failed
	if changed > 0 or not syncedOnce or Config.Debug then
		local count = 0
		for _ in pairs(houses) do
			count = count + 1
		end
		local extra = ""
		if stats.failed > 0 then
			extra = extra .. string.format(", %d could not be built", stats.failed)
		end
		if stats.skipped > 0 then
			extra = extra .. string.format(", %d rows skipped because they looked wrong", stats.skipped)
		end
		Util.log(string.format("Synced with Supabase: %d houses (added %d, updated %d, removed %d%s).", count, stats.added, stats.updated, stats.removed, extra))
		StressTest.report(count) -- prints nothing unless Config.FakeFollowers is on
	end
	syncedOnce = true
	fireSynced()
	return true
end

local function reportProblem(message)
	local now = os.time()
	if message ~= lastProblem or now - lastProblemTime > 120 then
		Util.warn(message)
		lastProblem = message
		lastProblemTime = now
	end
end

function FollowerSync.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local failures = 0
		while true do
			local ok, success, message, retryAfter = pcall(pollOnce)
			local interval = Util.number(Config.SyncIntervalSeconds, 45, 30, 60)
			local pause = interval
			if ok and success then
				failures = 0
				if lastProblem then
					lastProblem = nil
					Util.log("Supabase is answering again.")
				end
			else
				failures = failures + 1
				local text = message
				if not ok then
					text = "Unexpected error while syncing: " .. tostring(success)
				end
				reportProblem(text or "Unknown problem while syncing.")
				pause = math.min(interval * (2 ^ math.min(failures, 3)), 300) -- wait longer each time it fails
				if retryAfter and retryAfter > pause then
					pause = math.min(retryAfter, 600)
				end
			end
			task.wait(pause * (0.85 + math.random() * 0.3)) -- a little randomness so servers do not all ask at once
		end
	end)
end

return FollowerSync
