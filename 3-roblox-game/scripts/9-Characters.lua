--[[
FOLLOWER CITY  -  Characters
TYPE: ModuleScript      NAME: Characters      PARENT: Main (the Script inside ServerScriptService)

Puts a character next to every house.
  - If the follower typed a Roblox username, the character wears that person's real avatar.
  - If there is no username, or it is wrong, or Roblox does not answer, a plain default character
    stands there instead. The game tries again later by itself and swaps in the real avatar as
    soon as it works.
Avatars are remembered (cached), at most two are loaded at the same time, and the houses closest
to a player are done first, so Roblox is never flooded with requests.
Every call to Roblox is wrapped in pcall, so a failure can never break the city.

You never need to edit this one.
]]

local Players = game:GetService("Players")

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)
local CityLayout = require(script.Parent.CityLayout)
local FollowerSync = require(script.Parent.FollowerSync)
local HouseInteraction = require(script.Parent.HouseInteraction)

local Characters = {}

local CHARACTER_TAG = "FollowerCharacter"
local RETRY_SECONDS = { 60, 300, 1800, 7200 } -- how long to wait before trying a failed avatar again
local RATE_LIMIT_PAUSE = 60 -- seconds of rest for every worker when Roblox says "too many requests"

-- Looks for the plain default characters: { skin, shirt, pants } (numbers point into the lists below).
local SKIN = {
	Color3.fromRGB(255, 219, 186), Color3.fromRGB(234, 184, 146), Color3.fromRGB(205, 142, 98),
	Color3.fromRGB(160, 104, 68), Color3.fromRGB(110, 72, 50),
}
local SHIRTS = {
	Color3.fromRGB(88, 140, 230), Color3.fromRGB(232, 98, 98), Color3.fromRGB(96, 190, 120),
	Color3.fromRGB(242, 190, 70), Color3.fromRGB(170, 120, 220), Color3.fromRGB(238, 238, 238),
}
local PANTS = {
	Color3.fromRGB(50, 60, 90), Color3.fromRGB(60, 60, 64), Color3.fromRGB(90, 70, 56), Color3.fromRGB(40, 90, 100),
}
local LOOKS = {
	{ 1, 1, 1 }, { 2, 2, 2 }, { 3, 3, 3 }, { 4, 4, 4 }, { 5, 5, 1 }, { 1, 6, 2 }, { 2, 3, 1 }, { 3, 2, 4 },
}

local folder = nil -- Workspace.FollowerCity.Characters
local npcs = {} -- [followerId] = { model, identity, real, userId }
local pending = {} -- [followerId] = earliest time (os.time) this follower may be worked on
local inflight = {} -- [followerId] = true while a worker is busy with it
local failures = {} -- [followerId] = { identity = who we tried, count = how many times in a row loading failed }
local userIdCache = {} -- [lowercase roblox name] = userId
local descriptionCache = {} -- [userId] = HumanoidDescription
local templates = {} -- [look number] = default character, used as a copy machine
local templateBusy = {} -- [look number] = true while it is being made
local templateProblem = nil
local pausedUntil = 0
local busyWorkers = 0
local reportDue = false
local REPORT_GAP = 20 -- seconds: the "Characters ready" line is never printed more often than this
local lastReport = -1000000

----------------------------------------------------------------------
-- who is this follower on Roblox?
----------------------------------------------------------------------
-- A short text that changes when the Roblox name or id changes. nil = no Roblox name given.
local function identityOf(data)
	if data.roblox_user_id then
		return "id:" .. tostring(data.roblox_user_id)
	end
	if data.roblox_username then
		return "name:" .. string.lower(data.roblox_username)
	end
	return nil
end

local function looksLikeRateLimit(message)
	local text = string.lower(tostring(message))
	return string.find(text, "429", 1, true) ~= nil
		or string.find(text, "too many", 1, true) ~= nil
		or string.find(text, "throttl", 1, true) ~= nil
end

----------------------------------------------------------------------
-- making character models (every call to Roblox is wrapped in pcall)
----------------------------------------------------------------------
local function makeModel(description)
	local ok, result = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	end)
	if ok and typeof(result) == "Instance" and result:IsA("Model") then
		-- a real character always has a Humanoid and a HumanoidRootPart; anything else is useless to us
		if result:FindFirstChildOfClass("Humanoid") and result:FindFirstChild("HumanoidRootPart") then
			return result
		end
		result:Destroy()
		return nil, "Roblox sent back something that is not a character"
	end
	if ok then
		return nil, "Roblox sent back something that is not a character"
	end
	return nil, tostring(result)
end

-- Returns a model with the real avatar, or nil plus the userId (if known) and a reason.
local function buildReal(data)
	local userId = data.roblox_user_id
	if not userId then
		local key = string.lower(data.roblox_username)
		userId = userIdCache[key]
		if not userId then
			local ok, result = pcall(function()
				return Players:GetUserIdFromNameAsync(data.roblox_username)
			end)
			if not ok or type(result) ~= "number" or result < 1 then
				return nil, nil, "Roblox did not find a user called " .. data.roblox_username .. ": " .. tostring(result)
			end
			userId = result
			userIdCache[key] = userId
		end
	end

	local description = descriptionCache[userId]
	if not description then
		local ok, result = pcall(function()
			return Players:GetHumanoidDescriptionFromUserIdAsync(userId)
		end)
		if not ok or typeof(result) ~= "Instance" or not result:IsA("HumanoidDescription") then
			return nil, userId, "Roblox did not give the avatar of user " .. tostring(userId) .. ": " .. tostring(result)
		end
		description = result
		descriptionCache[userId] = description
	end

	local model, problem = makeModel(description)
	if not model then
		return nil, userId, problem
	end
	return model, userId
end

-- Makes sure the default head has a face.
local function ensureFace(model)
	local head = model:FindFirstChild("Head")
	if head and not head:FindFirstChild("face") then
		local decal = Instance.new("Decal")
		decal.Name = "face"
		decal.Face = Enum.NormalId.Front
		pcall(function()
			decal.Texture = "rbxasset://textures/face.png"
		end)
		decal.Parent = head
	end
end

-- The default character: skin, shirt and pants colors only. The first one of each look is made by Roblox,
-- every later one is a quick copy.
local function makeDefault(followerId)
	local look = Util.rand(followerId, 11, #LOOKS)
	while templateBusy[look] do
		task.wait(0.1) -- another worker is making this look right now
	end
	local template = templates[look]
	if not template then
		templateBusy[look] = true
		local spec = LOOKS[look]
		local description = Instance.new("HumanoidDescription")
		description.HeadColor = SKIN[spec[1]]
		description.LeftArmColor = SKIN[spec[1]]
		description.RightArmColor = SKIN[spec[1]]
		description.TorsoColor = SHIRTS[spec[2]]
		description.LeftLegColor = PANTS[spec[3]]
		description.RightLegColor = PANTS[spec[3]]
		local model, problem = makeModel(description)
		description:Destroy()
		templateBusy[look] = nil
		if not model then
			if templateProblem ~= problem then
				templateProblem = problem
				Util.warn("Could not make the plain default character: " .. tostring(problem))
			end
			return nil, problem
		end
		ensureFace(model)
		templates[look] = model
		template = model
	end
	return template:Clone()
end

----------------------------------------------------------------------
-- placing a character next to its house
----------------------------------------------------------------------
-- Distance from the middle of the body (HumanoidRootPart) down to the soles of the feet.
local function standHeight(model, root)
	local lowest = nil
	for _, name in ipairs({ "LeftFoot", "RightFoot" }) do
		local foot = model:FindFirstChild(name)
		if foot and foot:IsA("BasePart") then
			local sole = foot.Position.Y - foot.Size.Y / 2
			if not lowest or sole < lowest then
				lowest = sole
			end
		end
	end
	local height = lowest and (root.Position.Y - lowest) or nil
	if not height or height < 1 or height > 10 then
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		height = (humanoid and humanoid.HipHeight or 2) + root.Size.Y / 2
	end
	return height
end

local function prepare(model, followerId, real)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root then
		return nil
	end
	model.Name = "Follower_" .. tostring(followerId)
	if not model.PrimaryPart then
		model.PrimaryPart = root
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	if not humanoid:FindFirstChildOfClass("Animator") then
		local animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	root.Anchored = true -- stands still: nobody can push it around (the idle animation is played on each player's screen)
	-- Nobody steers these characters, so the Humanoid does not need to check the floor or its state all the time.
	-- (In a pcall: if a Studio version does not know this property, nothing breaks.)
	pcall(function()
		humanoid.EvaluateStateMachine = false
	end)
	model:SetAttribute("IsFollowerCharacter", true)
	model:SetAttribute("FollowerId", followerId)
	model:SetAttribute("RealAvatar", real)
	Util.tag(model, CHARACTER_TAG)
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end)
	return root
end

-- Returns true when the character now stands next to the house.
local function place(followerId, model, entry, real, userId, identity)
	local spot = entry.model:FindFirstChild("NpcSpot")
	local root = spot and prepare(model, followerId, real)
	if not root then
		model:Destroy()
		return false
	end
	local ground = spot.CFrame * CFrame.new(0, -spot.Size.Y / 2, 0) -- the lawn surface, turned like the house (facing the street)
	model:PivotTo(ground * CFrame.new(0, standHeight(model, root) + 0.03, 0))
	model.Parent = folder
	HouseInteraction.attach(model, followerId)

	local old = npcs[followerId]
	npcs[followerId] = { model = model, identity = identity, real = real, userId = userId }
	if old and old.model then
		old.model:Destroy()
	end
	return true
end

local function drop(followerId)
	pending[followerId] = nil
	failures[followerId] = nil
	local npc = npcs[followerId]
	if npc then
		npcs[followerId] = nil
		if npc.model then
			npc.model:Destroy()
		end
	end
end

----------------------------------------------------------------------
-- the work queue
----------------------------------------------------------------------
local function request(followerId)
	if pending[followerId] == nil or pending[followerId] > os.time() then
		pending[followerId] = os.time()
	end
	reportDue = true
end

local function playerPositions()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			list[#list + 1] = root.Position
		end
	end
	return list
end

-- The follower to work on next: the house closest to a player (or the lowest plot when nobody is in the game).
local function takeNext()
	local now = os.time()
	if now < pausedUntil then
		return nil
	end
	local houses = FollowerSync.getHouses()
	local positions = playerPositions()
	local bestId, bestScore = nil, nil
	for id, notBefore in pairs(pending) do
		local entry = houses[id]
		if not entry then
			pending[id] = nil
		elseif notBefore <= now and not inflight[id] then
			local score = entry.data.plot_number
			local anchor = entry.model.PrimaryPart
			if #positions > 0 and anchor then
				local here = anchor.Position
				local nearest = math.huge
				for _, position in ipairs(positions) do
					local distance = (position - here).Magnitude
					if distance < nearest then
						nearest = distance
					end
				end
				score = nearest + entry.data.plot_number * 0.001
			end
			if not bestScore or score < bestScore then
				bestId, bestScore = id, score
			end
		end
	end
	if bestId then
		pending[bestId] = nil
	end
	return bestId
end

local function retryLater(followerId, identity, data, problem)
	local info = failures[followerId]
	if not info or info.identity ~= identity then
		info = { identity = identity, count = 0 } -- a new Roblox name starts again with short waits
		failures[followerId] = info
	end
	info.count = info.count + 1
	local seconds = RETRY_SECONDS[math.min(info.count, #RETRY_SECONDS)]
	if problem and looksLikeRateLimit(problem) then
		pausedUntil = os.time() + RATE_LIMIT_PAUSE
	end
	pending[followerId] = os.time() + seconds
	if info.count <= 2 or Config.Debug then
		Util.warn(string.format(
			"Could not load the Roblox avatar of @%s (%s). A plain character stands there for now; trying again in about %d minute(s).",
			data.display_name, tostring(problem), math.max(1, math.floor(seconds / 60))
		))
	end
end

-- Does all the work for one follower. Returns "real" when Roblox was asked, otherwise "instant".
local function process(followerId)
	local entry = FollowerSync.getHouses()[followerId]
	if not entry then
		return "instant"
	end
	local identity = identityOf(entry.data)
	local model, userId, problem = nil, nil, nil
	local real = false
	if identity then
		model, userId, problem = buildReal(entry.data)
		real = (model ~= nil)
	end
	local keepStanding = false
	if not model then
		local existing = npcs[followerId]
		if existing and existing.identity == identity and existing.model and existing.model.Parent then
			keepStanding = true -- the plain character that is already there stays (no flicker on every retry)
		else
			local defaultProblem
			model, defaultProblem = makeDefault(followerId)
			problem = problem or defaultProblem
		end
	end

	-- Roblox may have taken a moment: is this follower still here, with the same Roblox name?
	local current = FollowerSync.getHouses()[followerId]
	if not current or identityOf(current.data) ~= identity then
		if model then
			model:Destroy()
		end
		if current then
			request(followerId)
		end
		return identity and "real" or "instant"
	end

	if model then
		if not place(followerId, model, current, real, userId, identity) then
			if not npcs[followerId] then
				pending[followerId] = os.time() + 300 -- this house has no spot for a character (should not happen): try again later
			end
			return identity and "real" or "instant"
		end
		pending[followerId] = nil
	end
	if identity and real then
		failures[followerId] = nil
	elseif identity then
		retryLater(followerId, identity, current.data, problem)
	elseif not model and not keepStanding then
		pending[followerId] = os.time() + 60 -- not even a default character could be made: try again in a minute
	end
	return identity and "real" or "instant"
end

local function report()
	local real, plain = 0, 0
	for _, npc in pairs(npcs) do
		if npc.real then
			real = real + 1
		else
			plain = plain + 1
		end
	end
	local later = 0
	for _ in pairs(pending) do
		later = later + 1
	end
	local extra = (later > 0) and string.format(" %d will be tried again later.", later) or ""
	Util.log(string.format("Characters ready: %d with a real Roblox avatar, %d plain.%s", real, plain, extra))
end

local function workerLoop()
	local quick = 0
	while true do
		local id = takeNext()
		if not id then
			quick = 0
			if reportDue and busyWorkers == 0 and Util.now() - lastReport >= REPORT_GAP then
				reportDue = false
				lastReport = Util.now()
				report()
			end
			task.wait(0.5)
		else
			busyWorkers = busyWorkers + 1
			inflight[id] = true
			local ok, kind = pcall(process, id)
			inflight[id] = nil
			busyWorkers = busyWorkers - 1
			if not ok then
				Util.warn("A character could not be made: " .. tostring(kind))
				pending[id] = os.time() + 300
				kind = "real"
			end
			if kind == "real" then
				task.wait(0.3) -- a breather after talking to Roblox
			else
				quick = quick + 1
				if quick % 8 == 0 then
					task.wait()
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- public
----------------------------------------------------------------------
function Characters.getNpc(followerId)
	local npc = npcs[followerId]
	return npc and npc.model or nil
end

function Characters.getStats()
	local real, plain, waiting = 0, 0, 0
	for _, npc in pairs(npcs) do
		if npc.real then
			real = real + 1
		else
			plain = plain + 1
		end
	end
	for _ in pairs(pending) do
		waiting = waiting + 1
	end
	return { real = real, plain = plain, waiting = waiting }
end

function Characters.init()
	if not Config.ShowCharacters then
		Util.log("Characters are turned off in Config (ShowCharacters = false).")
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "Characters"
	local animationDistance = Util.number(Config.CharacterAnimationDistance, 160, 20, 2000)
	folder:SetAttribute("AnimationDistance", animationDistance)
	-- phones and tablets get a smaller circle, so a big city stays smooth on them
	folder:SetAttribute("MobileAnimationDistance", math.max(20, animationDistance * Util.number(Config.MobileAnimationFactor, 0.6, 0.2, 1)))
	folder.Parent = CityLayout.getRoot()

	FollowerSync.onHouseAdded(function(id)
		request(id)
	end)
	FollowerSync.onHouseUpdated(function(id, entry)
		local npc = npcs[id]
		if not npc or npc.identity ~= identityOf(entry.data) then
			request(id)
		end
	end)
	FollowerSync.onHouseRemoved(function(id)
		drop(id)
	end)

	local workers = math.floor(Util.number(Config.AvatarLoadsAtOnce, 2, 1, 4))
	for _ = 1, workers do
		task.spawn(workerLoop)
	end
end

return Characters
