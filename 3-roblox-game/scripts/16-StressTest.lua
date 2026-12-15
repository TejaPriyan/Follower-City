--[[
FOLLOWER CITY  -  StressTest
TYPE: ModuleScript      NAME: StressTest      PARENT: Main (the Script inside ServerScriptService)

TESTING ONLY. Set  Config.FakeFollowers = 600  and the game adds 600 pretend followers
(houses called testhouse_1, testhouse_2 ...) behind your real ones, so you can see how the
city runs when it is big, for example on your phone.
  - Nothing is written to Supabase. The pretend houses exist only inside the running game.
  - A real follower who arrives later simply takes the place of one pretend house.
  - Set Config.FakeFollowers back to 0 before real players visit!

You never need to edit this one.
]]

local Workspace = game:GetService("Workspace")

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)
local CityLayout = require(script.Parent.CityLayout)

local StressTest = {}

local MAX_FAKE = 3000 -- more than this is not needed (and would make the city huge)
local FAKE_ID_BASE = 900000000 -- the pretend followers get ids above this number
local basePlot = nil -- the pretend houses start after the highest real plot (decided once)
local reported = false
local clampWarned = false

-- How many pretend followers are wanted (0 = the test is off).
function StressTest.count()
	local wanted = math.floor(Util.number(Config.FakeFollowers, 0, 0, 1000000))
	if wanted > MAX_FAKE then
		if not clampWarned then
			clampWarned = true
			Util.warn(string.format("Config.FakeFollowers is %d, but the most the test allows is %d. Using %d.", wanted, MAX_FAKE, MAX_FAKE))
		end
		return MAX_FAKE
	end
	return wanted
end

function StressTest.isFake(followerId)
	return type(followerId) == "number" and followerId > FAKE_ID_BASE
end

-- Adds the pretend followers behind the real ones. Returns a new list (the real list is not changed).
-- The real ones come first, so when a real follower and a pretend one want the same plot, the real one wins.
function StressTest.addRows(rows)
	local count = StressTest.count()
	if count == 0 then
		return rows
	end
	if basePlot == nil then
		basePlot = 0
		for _, row in ipairs(rows) do
			local plot = type(row) == "table" and tonumber(row.plot_number) or 0
			if plot == plot and plot < 1e9 and plot > basePlot then
				basePlot = math.floor(plot)
			end
		end
	end
	local combined = {}
	local taken = {}
	for i, row in ipairs(rows) do
		combined[i] = row
		if type(row) == "table" and type(row.plot_number) == "number" then
			taken[math.floor(row.plot_number)] = true
		end
	end
	for i = 1, count do
		local plot = basePlot + i
		if not taken[plot] then
			combined[#combined + 1] = {
				id = FAKE_ID_BASE + i,
				display_name = "testhouse_" .. i,
				roblox_username = nil,
				roblox_user_id = nil,
				house_style = (i - 1) % 6 + 1,
				plot_number = plot,
				created_at = "2026-01-01T00:00:00+00:00",
			}
		end
	end
	return combined
end

-- A loud reminder when the test is on (it prints every time the game starts).
function StressTest.init()
	local count = StressTest.count()
	if count == 0 then
		return
	end
	Util.warn(string.format(
		"TEST MODE: Config.FakeFollowers is %d, so %d pretend houses are added to your city. Set it back to 0 before real players visit!",
		count, count
	))
end

-- One summary line about how big the city is. FollowerSync calls it after each check while the test is on.
function StressTest.report(houseCount)
	if StressTest.count() == 0 then
		return
	end
	local root = CityLayout.getRoot()
	local houses = CityLayout.getHousesFolder()
	if not root or not houses then
		return
	end
	local parts = 0
	for _, item in ipairs(houses:GetDescendants()) do
		if item:IsA("BasePart") then
			parts = parts + 1
		end
	end
	-- (The characters are made a little later, a few at a time. The "Characters ready" line says when they all stand in the city.)
	local perHouse = houseCount > 0 and math.floor(parts / houseCount + 0.5) or 0
	local size = math.floor(CityLayout.getHalfSize() * 2)
	Util.log(string.format(
		"Stress test: %s houses (%s parts, about %d per house), city about %s x %s studs.",
		Util.formatNumber(houseCount), Util.formatNumber(parts), perHouse, Util.formatNumber(size), Util.formatNumber(size)
	))
	if not reported then
		reported = true
		Util.log("Stress test: now check the frame rate. In Studio use View > Stats, or set Config.ShowStats = true. Then try the same on your phone.")
		local streaming = true -- (if Roblox ever refuses to tell us, we say nothing)
		pcall(function()
			streaming = Workspace.StreamingEnabled
		end)
		if not streaming then
			Util.warn("StreamingEnabled is OFF in Workspace. Switch it on (see the guide), otherwise every player loads the whole city and phones will struggle.")
		end
	end
end

return StressTest
