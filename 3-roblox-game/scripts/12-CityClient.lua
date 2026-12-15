--[[
FOLLOWER CITY  -  CityClient
TYPE: LocalScript      NAME: CityClient      PARENT: FollowerCityGui (the ScreenGui inside Main)

This one runs on each player's OWN screen. It handles:
  - the info card that opens when you click or tap a house or a character
  - short messages at the top of the screen ("New district unlocked", "Welcome home")
  - the glowing outline around your own house (if you are a follower)
  - the idle animation of the characters near you (far-away characters just stand still)
  - the music (if you gave it a sound number in Config) with a MUSIC button to switch it off
  - a small stats box (frame rate, houses loaded) while you are testing speed

You never need to edit this one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local UserInputService = game:GetService("UserInputService")

local gui = script.Parent -- the ScreenGui this script sits in (the server gave each player their own copy)

local IDLE_ANIMATION = "rbxassetid://507766388" -- Roblox's own standing-around animation for R15 characters
local CARD_SECONDS = 15 -- the card closes by itself after this long
local TOAST_SECONDS = 5

local WHITE = Color3.fromRGB(255, 255, 255)
local GREEN = Color3.fromRGB(46, 204, 150)
local GOLD = Color3.fromRGB(255, 214, 90)
local GRAY = Color3.fromRGB(160, 174, 186)
local PANEL = Color3.fromRGB(17, 28, 38)

local function say(text)
	warn("[Follower City] " .. text)
end

-- Runs one part of this script on its own, so a problem in one part cannot stop the others.
local function runPart(label, fn)
	task.spawn(function()
		local ok, err = pcall(fn)
		if not ok then
			say(label .. " stopped working: " .. tostring(err))
		end
	end)
end

local function round(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

local function label(parent, name, text, size, font, color, position, boxSize, alignment)
	local item = Instance.new("TextLabel")
	item.Name = name
	item.BackgroundTransparency = 1
	item.Text = text
	item.TextSize = size
	item.Font = font
	item.TextColor3 = color
	item.TextXAlignment = alignment or Enum.TextXAlignment.Left
	item.TextYAlignment = Enum.TextYAlignment.Center
	item.Position = position
	item.Size = boxSize
	item.Parent = parent
	return item
end

----------------------------------------------------------------------
-- short messages at the top of the screen
----------------------------------------------------------------------
local toastQueue = {}
local toastRunning = false
local toastFrame, toastText

local function buildToast()
	toastFrame = Instance.new("Frame")
	toastFrame.Name = "Toast"
	toastFrame.AnchorPoint = Vector2.new(0.5, 0)
	toastFrame.Position = UDim2.new(0.5, 0, 0, -90)
	toastFrame.Size = UDim2.new(0.9, 0, 0, 52)
	toastFrame.BackgroundColor3 = PANEL
	toastFrame.BackgroundTransparency = 0.08
	toastFrame.BorderSizePixel = 0
	toastFrame.Visible = false
	toastFrame.Parent = gui
	round(toastFrame, 12)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(480, 64)
	limit.Parent = toastFrame
	local stroke = Instance.new("UIStroke")
	stroke.Color = GOLD
	stroke.Thickness = 2
	stroke.Parent = toastFrame
	toastText = label(toastFrame, "Text", "", 17, Enum.Font.GothamMedium, WHITE, UDim2.new(0, 14, 0, 0), UDim2.new(1, -28, 1, 0), Enum.TextXAlignment.Center)
	toastText.TextWrapped = true
end

local function runToasts()
	if toastRunning then
		return
	end
	toastRunning = true
	task.spawn(function()
		while #toastQueue > 0 do
			toastText.Text = table.remove(toastQueue, 1)
			toastFrame.Position = UDim2.new(0.5, 0, 0, -90)
			toastFrame.Visible = true
			TweenService:Create(toastFrame, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0, 12) }):Play()
			task.wait(TOAST_SECONDS)
			TweenService:Create(toastFrame, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(0.5, 0, 0, -90) }):Play()
			task.wait(0.35)
			toastFrame.Visible = false
		end
		toastRunning = false
	end)
end

local function showToast(text)
	if type(text) ~= "string" or text == "" then
		return
	end
	if #toastQueue >= 4 then
		table.remove(toastQueue, 1) -- never let old messages pile up
	end
	table.insert(toastQueue, string.sub(text, 1, 140))
	runToasts()
end

local welcomedFor = nil

-- Which house is mine? The server writes it onto this ScreenGui (which only this player's computer receives).
local welcomeWaiting = false

local function checkWelcome()
	if welcomeWaiting then
		return
	end
	welcomeWaiting = true
	task.delay(0.1, function() -- a moment later, so that all the details have arrived before we read them
		welcomeWaiting = false
		local name = gui:GetAttribute("HomeName")
		if type(name) == "string" and name ~= "" and name ~= welcomedFor then
			welcomedFor = name
			local text = "Welcome home, " .. name .. "!"
			if gui:GetAttribute("HomeHighlight") ~= false then
				text = text .. " Your house has a glowing outline."
			end
			showToast(text)
		end
	end)
end

local function setupMessages()
	buildToast()
	gui:GetAttributeChangedSignal("HomeName"):Connect(checkWelcome)
	checkWelcome()
	local remotes = ReplicatedStorage:WaitForChild("FollowerCityRemotes", 30)
	local toastEvent = remotes and remotes:WaitForChild("Toast", 10)
	if not toastEvent then
		say("The message channel was not found, so no pop-up messages will show.")
		return
	end
	toastEvent.OnClientEvent:Connect(showToast)
end

----------------------------------------------------------------------
-- the info card
----------------------------------------------------------------------
local CARD_SHOWN = UDim2.new(0.5, 0, 1, -24)
local CARD_HIDDEN = UDim2.new(0.5, 0, 1, 200)
local card, cardName, cardMine, cardJoined, cardPlot, cardStyle
local cardToken = 0

local function hideCard()
	cardToken = cardToken + 1
	local mine = cardToken
	TweenService:Create(card, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = CARD_HIDDEN }):Play()
	task.delay(0.25, function()
		if cardToken == mine then
			card.Visible = false
		end
	end)
end

local function showCard(payload)
	if type(payload) ~= "table" then
		return
	end
	cardToken = cardToken + 1
	local mine = cardToken
	cardName.Text = string.sub(tostring(payload.name or ""), 1, 40)
	cardMine.Visible = (payload.mine == true)
	cardJoined.Text = (type(payload.joined) == "string" and payload.joined ~= "") and payload.joined or "unknown"
	cardPlot.Text = "#" .. tostring(payload.plot or "?")
	cardStyle.Text = (type(payload.style) == "string" and payload.style ~= "") and payload.style or "-"
	card.Visible = true
	TweenService:Create(card, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = CARD_SHOWN }):Play()
	task.delay(CARD_SECONDS, function()
		if cardToken == mine then
			hideCard()
		end
	end)
end

local function buildCard()
	card = Instance.new("Frame")
	card.Name = "InfoCard"
	card.AnchorPoint = Vector2.new(0.5, 1)
	card.Position = CARD_HIDDEN
	card.Size = UDim2.fromOffset(320, 150)
	card.BackgroundColor3 = PANEL
	card.BackgroundTransparency = 0.05
	card.BorderSizePixel = 0
	card.Visible = false
	card.Parent = gui
	round(card, 14)
	local stroke = Instance.new("UIStroke")
	stroke.Color = GREEN
	stroke.Thickness = 2
	stroke.Parent = card
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(240, 130)
	limit.MaxSize = Vector2.new(360, 170)
	limit.Parent = card

	cardName = label(card, "Name", "", 26, Enum.Font.GothamBold, WHITE, UDim2.new(0, 16, 0, 10), UDim2.new(1, -66, 0, 34))
	cardName.TextTruncate = Enum.TextTruncate.AtEnd
	cardMine = label(card, "Mine", "YOUR HOUSE", 13, Enum.Font.GothamBold, GOLD, UDim2.new(0, 16, 0, 44), UDim2.new(1, -32, 0, 18))
	cardMine.Visible = false

	label(card, "JoinedCaption", "Joined", 16, Enum.Font.GothamMedium, GRAY, UDim2.new(0, 16, 0, 66), UDim2.new(0, 70, 0, 24))
	cardJoined = label(card, "Joined", "", 18, Enum.Font.GothamBold, WHITE, UDim2.new(0, 92, 0, 66), UDim2.new(1, -108, 0, 24))
	label(card, "PlotCaption", "Plot", 16, Enum.Font.GothamMedium, GRAY, UDim2.new(0, 16, 0, 90), UDim2.new(0, 70, 0, 24))
	cardPlot = label(card, "Plot", "", 18, Enum.Font.GothamBold, WHITE, UDim2.new(0, 92, 0, 90), UDim2.new(1, -108, 0, 24))
	label(card, "StyleCaption", "House", 16, Enum.Font.GothamMedium, GRAY, UDim2.new(0, 16, 0, 114), UDim2.new(0, 70, 0, 24))
	cardStyle = label(card, "Style", "", 18, Enum.Font.GothamBold, WHITE, UDim2.new(0, 92, 0, 114), UDim2.new(1, -108, 0, 24))

	local close = Instance.new("TextButton")
	close.Name = "Close"
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -10, 0, 10)
	close.Size = UDim2.fromOffset(30, 30)
	close.BackgroundColor3 = Color3.fromRGB(40, 56, 70)
	close.BorderSizePixel = 0
	close.Text = "X"
	close.TextColor3 = WHITE
	close.TextSize = 16
	close.Font = Enum.Font.GothamBold
	close.AutoButtonColor = true
	close.Parent = card
	round(close, 8)
	close.Activated:Connect(hideCard)
end

local function setupCard()
	buildCard()
	local remotes = ReplicatedStorage:WaitForChild("FollowerCityRemotes", 30)
	local showEvent = remotes and remotes:WaitForChild("ShowHouse", 10)
	if not showEvent then
		say("The info-card channel was not found, so clicking houses will not show a card.")
		return
	end
	showEvent.OnClientEvent:Connect(showCard)
end

----------------------------------------------------------------------
-- the glowing outline around your own house
----------------------------------------------------------------------
local function setupHighlight()
	local glow = Instance.new("Highlight")
	glow.Name = "MyHouseGlow"
	glow.FillColor = GOLD
	glow.FillTransparency = 0.85
	glow.OutlineColor = GOLD
	glow.OutlineTransparency = 0
	glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	glow.Enabled = false
	glow.Parent = Workspace
	TweenService:Create(glow, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { OutlineTransparency = 0.55 }):Play()

	local function findHome()
		local plot = gui:GetAttribute("HomePlot")
		if type(plot) ~= "number" then
			return nil
		end
		for _, house in ipairs(CollectionService:GetTagged("FollowerHouse")) do
			if house:GetAttribute("PlotNumber") == plot and house:IsDescendantOf(Workspace) then
				return house
			end
		end
		return nil
	end

	local function refresh()
		local house = nil
		if gui:GetAttribute("HomeHighlight") ~= false then
			house = findHome()
		end
		glow.Adornee = house
		glow.Enabled = (house ~= nil)
	end

	gui:GetAttributeChangedSignal("HomePlot"):Connect(refresh)
	gui:GetAttributeChangedSignal("HomeHighlight"):Connect(refresh)
	-- Houses can appear later (the city loads in pieces, or a house is rebuilt), so look again when they do.
	local function later()
		task.delay(0.1, refresh)
	end
	CollectionService:GetInstanceAddedSignal("FollowerHouse"):Connect(later)
	CollectionService:GetInstanceRemovedSignal("FollowerHouse"):Connect(later)
	refresh()
end

----------------------------------------------------------------------
-- idle animation of the characters near you
----------------------------------------------------------------------
local function setupCharacters()
	local idle = Instance.new("Animation")
	idle.Name = "Idle"
	idle.AnimationId = IDLE_ANIMATION
	local npcs = {} -- [model] = { animator, track, playing }
	local complained = false
	-- A phone or tablet = a touch screen without a keyboard. It animates fewer characters, to stay smooth.
	local okPhone, phoneAnswer = pcall(function()
		return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	end)
	local onPhone = okPhone and phoneAnswer == true

	local function stop(info)
		if info.track and info.playing then
			pcall(function()
				info.track:Stop(0.2)
			end)
		end
		info.playing = false
	end

	local function start(model, info)
		if not info.animator then
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if not humanoid then
				return
			end
			info.animator = humanoid:FindFirstChildOfClass("Animator")
			if not info.animator then
				info.animator = Instance.new("Animator")
				info.animator.Parent = humanoid
			end
		end
		if not info.track then
			local ok, track = pcall(function()
				return info.animator:LoadAnimation(idle)
			end)
			if not ok or not track then
				if not complained then
					complained = true
					say("A character's idle animation could not be loaded (" .. tostring(track) .. "). The characters will just stand still.")
				end
				return
			end
			track.Looped = true
			track.Priority = Enum.AnimationPriority.Idle
			info.track = track
		end
		local okPlay = pcall(function()
			info.track:Play(0.3)
			-- every character starts at a different moment, so they do not move in sync
			local followerId = tonumber(model:GetAttribute("FollowerId")) or 0
			info.track.TimePosition = (followerId * 0.37) % math.max(info.track.Length, 1)
		end)
		if okPlay then
			info.playing = true
		end
	end

	local function add(model)
		if model:IsA("Model") and not npcs[model] then
			npcs[model] = {}
		end
	end

	local function remove(model)
		local info = npcs[model]
		if info then
			stop(info)
			pcall(function()
				if info.track then
					info.track:Destroy()
				end
			end)
			npcs[model] = nil
		end
	end

	for _, model in ipairs(CollectionService:GetTagged("FollowerCharacter")) do
		add(model)
	end
	CollectionService:GetInstanceAddedSignal("FollowerCharacter"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("FollowerCharacter"):Connect(remove)

	while true do
		local camera = Workspace.CurrentCamera
		if camera then
			local here = camera.CFrame.Position
			local folder = Workspace:FindFirstChild("FollowerCity")
			folder = folder and folder:FindFirstChild("Characters")
			local limit = tonumber(folder and folder:GetAttribute("AnimationDistance")) or 160
			if onPhone then
				limit = tonumber(folder and folder:GetAttribute("MobileAnimationDistance")) or limit * 0.6
			end
			for model, info in pairs(npcs) do
				local root = model:FindFirstChild("HumanoidRootPart")
				if not root or not model:IsDescendantOf(Workspace) then
					stop(info)
				else
					local reach = info.playing and limit * 1.15 or limit -- a little slack so they do not flicker at the edge
					local near = (root.Position - here).Magnitude <= reach
					if near and not info.playing then
						start(model, info)
					elseif not near and info.playing then
						stop(info)
					end
				end
			end
		end
		task.wait(0.5)
	end
end

----------------------------------------------------------------------
-- settings from the server (music, stats box)
----------------------------------------------------------------------
local function waitForSettings()
	local folder = ReplicatedStorage:WaitForChild("FollowerCitySettings", 30)
	if not folder then
		return nil
	end
	local waited = 0
	while folder:GetAttribute("Ready") ~= true and waited < 30 do
		task.wait(0.25)
		waited = waited + 0.25
	end
	if folder:GetAttribute("Ready") ~= true then
		return nil
	end
	return folder
end

----------------------------------------------------------------------
-- music (only when Config.MusicId or Config.NightMusicId is filled in)
----------------------------------------------------------------------
local MUSIC_TICK = 0.5 -- seconds between two volume steps
local MUSIC_FADE = 4 -- seconds a track needs to fade in or out
local MUSIC_LOAD_WAIT = 10 -- seconds a sound may take to load before we say it cannot be loaded

local function setupMusic(settings)
	local dayId = tostring(settings:GetAttribute("MusicDay") or "")
	local nightId = tostring(settings:GetAttribute("MusicNight") or "")
	if dayId == "" and nightId == "" then
		return -- no music: no sound and no button
	end
	local volume = math.clamp(tonumber(settings:GetAttribute("MusicVolume")) or 0.3, 0, 1)

	-- when does each track play?  "always" = day and night, "day" or "night" = only then
	local tracks = {}
	local function addTrack(id, when)
		local sound = Instance.new("Sound")
		sound.Name = "CityMusic_" .. when
		sound.SoundId = "rbxassetid://" .. id
		sound.Looped = true
		sound.Volume = 0
		sound.Parent = SoundService
		tracks[#tracks + 1] = { sound = sound, id = id, when = when, level = 0, started = false, broken = false }
	end
	if dayId ~= "" and (nightId == "" or nightId == dayId) then
		addTrack(dayId, "always")
	else
		if dayId ~= "" then
			addTrack(dayId, "day")
		end
		if nightId ~= "" then
			addTrack(nightId, "night")
		end
	end

	-- the MUSIC button (top right, under the Roblox menu buttons)
	local muted = false
	local button = Instance.new("TextButton")
	button.Name = "MusicButton"
	button.AnchorPoint = Vector2.new(1, 0)
	button.Position = UDim2.new(1, -12, 0, 76)
	button.Size = UDim2.fromOffset(116, 34)
	button.BackgroundColor3 = PANEL
	button.BackgroundTransparency = 0.15
	button.BorderSizePixel = 0
	button.Text = "MUSIC: ON"
	button.TextColor3 = WHITE
	button.TextSize = 15
	button.Font = Enum.Font.GothamBold
	button.AutoButtonColor = true
	button.Parent = gui
	round(button, 10)
	local outline = Instance.new("UIStroke")
	outline.Color = GREEN
	outline.Thickness = 2
	outline.Parent = button
	button.Activated:Connect(function()
		muted = not muted
		button.Text = muted and "MUSIC: OFF" or "MUSIC: ON"
		outline.Color = muted and GRAY or GREEN
	end)

	-- Check that each sound really loads. A sound that Roblox refuses (wrong number, or a sound your game may not use)
	-- is reported once, in words you can act on. A good sound can need a moment after PreloadAsync before it says
	-- "IsLoaded", so it gets a few seconds before we give up on it.
	for _, track in ipairs(tracks) do
		task.spawn(function()
			local refused = false
			pcall(function()
				ContentProvider:PreloadAsync({ track.sound }, function(_, status)
					local ok, failed = pcall(function()
						return status == Enum.AssetFetchStatus.Failure
					end)
					if ok and failed then
						refused = true
					end
				end)
			end)
			local waited = 0
			while not track.sound.IsLoaded and not refused and waited < MUSIC_LOAD_WAIT do
				task.wait(0.25)
				waited = waited + 0.25
			end
			if not track.sound.IsLoaded then
				track.broken = true
				track.sound.Volume = 0
				pcall(function()
					track.sound:Pause()
				end)
				say(string.format("The music %s could not be loaded. Check that the number is right and that the sound is allowed in your game (see the guide, section about music).", track.id))
				local anyLeft = false
				for _, other in ipairs(tracks) do
					if not other.broken then
						anyLeft = true
					end
				end
				if not anyLeft then
					button.Visible = false
				end
			end
		end)
	end

	while true do
		local hour = Lighting.ClockTime % 24
		local night = (hour < 6 or hour >= 18)
		local step = volume * (MUSIC_TICK / MUSIC_FADE)
		for _, track in ipairs(tracks) do
			if not track.broken then
				local wanted = 0
				if not muted and (track.when == "always" or (track.when == "night") == night) then
					wanted = volume
				end
				if muted then
					track.level = 0 -- switching it off is immediate; fades are only for day and night
				elseif track.level < wanted then
					track.level = math.min(wanted, track.level + step)
				elseif track.level > wanted then
					track.level = math.max(wanted, track.level - step)
				end
				track.sound.Volume = track.level
				if track.level > 0 and not track.sound.Playing then
					if track.started then
						track.sound:Resume()
					else
						track.started = true
						track.sound:Play()
					end
				elseif track.level == 0 and track.sound.Playing then
					track.sound:Pause()
				end
			end
		end
		task.wait(MUSIC_TICK)
	end
end

----------------------------------------------------------------------
-- the small stats box (only while Config.ShowStats or Config.FakeFollowers is on)
----------------------------------------------------------------------
local function setupStats(settings)
	if settings:GetAttribute("ShowStats") ~= true then
		return
	end
	local fakeHouses = tonumber(settings:GetAttribute("FakeHouses")) or 0

	local box = Instance.new("Frame")
	box.Name = "StatsBox"
	box.AnchorPoint = Vector2.new(0, 1)
	box.Position = UDim2.new(0, 8, 1, -8)
	box.Size = UDim2.fromOffset(250, fakeHouses > 0 and 96 or 76)
	box.BackgroundColor3 = PANEL
	box.BackgroundTransparency = 0.25
	box.BorderSizePixel = 0
	box.Parent = gui
	round(box, 8)

	local y = 6
	if fakeHouses > 0 then
		label(box, "TestMode", "TEST MODE: " .. tostring(fakeHouses) .. " pretend houses", 14, Enum.Font.GothamBold, Color3.fromRGB(255, 150, 70), UDim2.new(0, 10, 0, y), UDim2.new(1, -20, 0, 18))
		y = y + 20
	end
	local fpsLabel = label(box, "Fps", "FPS ...", 17, Enum.Font.GothamBold, WHITE, UDim2.new(0, 10, 0, y), UDim2.new(1, -20, 0, 22))
	local housesLabel = label(box, "Houses", "Houses loaded ...", 14, Enum.Font.GothamMedium, GRAY, UDim2.new(0, 10, 0, y + 22), UDim2.new(1, -20, 0, 18))
	local streamLabel = label(box, "Streaming", "Streaming ...", 14, Enum.Font.GothamMedium, GRAY, UDim2.new(0, 10, 0, y + 40), UDim2.new(1, -20, 0, 18))

	local frames, elapsed = 0, 0
	local recent = {} -- the last ten one-second frame rates
	while true do
		local dt = task.wait()
		frames = frames + 1
		elapsed = elapsed + dt
		if elapsed >= 1 then
			local fps = frames / elapsed
			frames, elapsed = 0, 0
			table.insert(recent, fps)
			if #recent > 10 then
				table.remove(recent, 1)
			end
			local lowest = fps
			for _, value in ipairs(recent) do
				lowest = math.min(lowest, value)
			end
			fpsLabel.Text = string.format("FPS %d   (lowest %d)", math.floor(fps + 0.5), math.floor(lowest + 0.5))
			fpsLabel.TextColor3 = (fps >= 45 and GREEN) or (fps >= 30 and GOLD) or Color3.fromRGB(255, 110, 110)

			local loaded = #CollectionService:GetTagged("FollowerHouse")
			local total = tonumber(settings:GetAttribute("Houses")) or 0
			housesLabel.Text = string.format("Houses loaded: %d of %d", loaded, total)

			local okStream, streaming = pcall(function()
				return Workspace.StreamingEnabled
			end)
			if okStream then
				streamLabel.Text = streaming and "Streaming: ON (good)" or "Streaming: OFF (turn it on!)"
				streamLabel.TextColor3 = streaming and GREEN or Color3.fromRGB(255, 110, 110)
			else
				streamLabel.Text = "Streaming: unknown"
			end
		end
	end
end

runPart("The pop-up messages", setupMessages)
runPart("The info card", setupCard)
runPart("The house highlight", setupHighlight)
runPart("The characters' idle animation", setupCharacters)
runPart("The settings from the server", function()
	local settings = waitForSettings()
	if not settings then
		say("The settings from the server did not arrive, so there will be no music or stats box.")
		return
	end
	runPart("The music", function()
		setupMusic(settings)
	end)
	runPart("The stats box", function()
		setupStats(settings)
	end)
end)
