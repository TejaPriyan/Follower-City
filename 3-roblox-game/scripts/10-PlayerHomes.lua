--[[
FOLLOWER CITY  -  PlayerHomes
TYPE: ModuleScript      NAME: PlayerHomes      PARENT: Main (the Script inside ServerScriptService)

When a player joins whose Roblox username matches the Roblox username of a follower, this script:
  - puts them on the sidewalk in front of their own house (also every time they respawn),
  - tells their own screen (and nobody else's) which house is theirs, so it gets a glowing outline
    and a welcome message.
Players who are not followers simply start in the town square.

You never need to edit this one.
]]

local Players = game:GetService("Players")

local Config = require(script.Parent.Config)
local CityLayout = require(script.Parent.CityLayout)
local FollowerSync = require(script.Parent.FollowerSync)
local HouseInteraction = require(script.Parent.HouseInteraction)

local PlayerHomes = {}

local NEAR_SPAWN = 70 -- studs: a player this close to the town-square spawn is still moved home when their house shows up late

local states = {} -- [player] = { homeId = followerId, teleported = the character that was already moved }
local byName = {} -- [lowercase roblox username] = followerId
local byUserId = {} -- [roblox user id] = followerId
local refreshQueued = false

----------------------------------------------------------------------
-- which house belongs to which player?
----------------------------------------------------------------------
local function rebuildIndex()
	byName, byUserId = {}, {}
	local houses = FollowerSync.getHouses()
	local function offer(index, key, id)
		local current = index[key]
		if not current or houses[id].data.plot_number < houses[current].data.plot_number then
			index[key] = id -- if two followers share a Roblox name, the lower plot number wins
		end
	end
	for id, entry in pairs(houses) do
		local data = entry.data
		if data.roblox_username then
			offer(byName, string.lower(data.roblox_username), id)
		end
		if data.roblox_user_id then
			offer(byUserId, data.roblox_user_id, id)
		end
	end
end

local function findHome(player)
	return byUserId[player.UserId] or byName[string.lower(player.Name)]
end

----------------------------------------------------------------------
-- moving a player to their house
----------------------------------------------------------------------
local function nearSpawn(character)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then
		return false
	end
	local offset = root.Position - CityLayout.SpawnPosition
	return Vector3.new(offset.X, 0, offset.Z).Magnitude < NEAR_SPAWN
end

-- Waits (a moment) for the area to be loaded on the player's screen, then moves the character. Run it with task.spawn.
local function teleportHome(player, character)
	local state = states[player]
	if not state then
		return
	end
	state.teleported = character
	task.wait() -- let Roblox finish placing the newly spawned character before we move them
	if player.Parent == nil or player.Character ~= character then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 10)
	if not root then
		return
	end
	local entry = state.homeId and FollowerSync.getHouses()[state.homeId]
	if not entry then
		return
	end
	local stand = CityLayout.homeStand(entry.data.plot_number)
	-- If the player's device is still loading that part of the city (StreamingEnabled), ask for it first.
	pcall(function()
		player:RequestStreamAroundAsync(stand.Position, 4)
	end)
	if player.Parent == nil or player.Character ~= character or root.Parent == nil then
		return -- they left or respawned while we waited
	end
	entry = state.homeId and FollowerSync.getHouses()[state.homeId]
	if not entry then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local lift = math.max(3, (humanoid and humanoid.HipHeight or 2) + root.Size.Y / 2) + 0.5
	local target = CityLayout.homeStand(entry.data.plot_number) * CFrame.new(0, lift, 0)
	character:PivotTo(target)
end

-- Tells the player (and only that player's own screen) which house is theirs.
local function setHome(player, id)
	local state = states[player]
	if not state then
		return
	end
	local entry = id and FollowerSync.getHouses()[id] or nil
	if not entry then
		if state.homeId then
			state.homeId = nil
			HouseInteraction.setHome(player, nil)
		end
		return
	end
	HouseInteraction.setHome(player, {
		id = id,
		plot = entry.data.plot_number,
		name = tostring(Config.SignPrefix or "") .. entry.data.display_name,
		highlight = Config.HighlightOwnHouse ~= false,
	})
	if state.homeId == id then
		return
	end
	state.homeId = id

	-- The house showed up after the player had already spawned in the town square: take them home,
	-- but only if they have not walked away yet.
	if Config.SpawnAtOwnHouse then
		local character = player.Character
		if character and state.teleported ~= character and nearSpawn(character) then
			task.spawn(teleportHome, player, character)
		end
	end
end

----------------------------------------------------------------------
-- reacting to players and houses
----------------------------------------------------------------------
local function refreshAll()
	rebuildIndex()
	for _, player in ipairs(Players:GetPlayers()) do
		if states[player] then
			setHome(player, findHome(player))
		end
	end
end

-- Many houses can change in one check, so collect the changes and look at the players once.
local function scheduleRefresh()
	if refreshQueued then
		return
	end
	refreshQueued = true
	task.delay(0.2, function()
		refreshQueued = false
		refreshAll()
	end)
end

local function addPlayer(player)
	states[player] = {}
	player.CharacterAdded:Connect(function(character)
		local state = states[player]
		if state and state.homeId and Config.SpawnAtOwnHouse then
			task.spawn(teleportHome, player, character)
		end
	end)
	rebuildIndex()
	setHome(player, findHome(player))
end

function PlayerHomes.init()
	FollowerSync.onHouseAdded(scheduleRefresh)
	FollowerSync.onHouseUpdated(scheduleRefresh)
	FollowerSync.onHouseRemoved(scheduleRefresh)
	Players.PlayerAdded:Connect(addPlayer)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		addPlayer(player)
	end
end

return PlayerHomes
