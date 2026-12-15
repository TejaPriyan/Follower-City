--[[
FOLLOWER CITY  -  FollowerBoard
TYPE: ModuleScript      NAME: FollowerBoard      PARENT: Main (the Script inside ServerScriptService)

The big board high above the town square.
  - It shows how many followers have a house, and how far away the next district is.
  - It changes by itself whenever the number of followers changes (the number counts up).
  - When a new follower gets a house, everybody sees a short "Welcome, @name!" message.
Only Instagram names and numbers are ever shown. Nothing else.
Switch the board off with Config.ShowBoard = false, the messages with Config.WelcomeMessages = false.

You never need to edit this one.
]]

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)
local CityLayout = require(script.Parent.CityLayout)
local FollowerSync = require(script.Parent.FollowerSync)
local HouseInteraction = require(script.Parent.HouseInteraction)
local Districts = require(script.Parent.Districts)

local FollowerBoard = {}

-- size and place of the board (the town square is 44 x 44 studs, its middle is at 0, 0)
local WIDTH = 26
local HEIGHT = 11
local BOTTOM = 13 -- how high above the ground the lowest edge is (so it never blocks the welcome sign)
local POST_X = 11
local CANVAS_W = 520
local CANVAS_H = 220

local PANEL = Color3.fromRGB(14, 26, 36)
local FRAME = Color3.fromRGB(38, 50, 62)
local METAL = Color3.fromRGB(60, 66, 74)
local GOLD = Color3.fromRGB(255, 214, 90)
local GREEN = Color3.fromRGB(46, 204, 150)
local TRACK = Color3.fromRGB(42, 58, 72)
local SOFT = Color3.fromRGB(190, 205, 215)

local faces = {} -- one entry per side of the board: { number = TextLabel, caption = TextLabel, fill = Frame }
local shown = nil -- the number that is on the board right now
local animation = 0 -- grows every time a new count-up starts, so an old count-up knows to stop
local seen = {} -- [followerId] = true: followers the board has already heard about
local newcomers = {} -- names of followers who arrived since the last check
local firstSyncDone = false

----------------------------------------------------------------------
-- what the board says (plain functions, so they are easy to test)
----------------------------------------------------------------------
-- Returns the small text under the number, and how full the progress bar is (0 to 1).
function FollowerBoard.captionFor(count, milestones)
	local previous = 0
	for _, milestone in ipairs(milestones) do
		if count < milestone.at then
			local fraction = (count - previous) / math.max(1, milestone.at - previous)
			local text = string.format(
				"%s opens at %s followers - %s to go",
				milestone.name, Util.formatNumber(milestone.at), Util.formatNumber(milestone.at - count)
			)
			return text, math.clamp(fraction, 0, 1)
		end
		previous = milestone.at
	end
	return "Every district is open!", 1
end

-- The welcome message for the followers who arrived since the last check, or nil when there are none.
-- It names up to three followers. When the names are so long that the message would not fit in the pop-up box
-- (two lines), it names fewer followers and says "and N more" instead.
local MAX_MESSAGE = 100 -- characters
local MAX_NAME = 30 -- an Instagram name is never longer than this

function FollowerBoard.welcomeText(names, count)
	local total = #names
	if total == 0 then
		return nil
	end
	local prefix = tostring(Config.SignPrefix or "")
	local countText = Util.formatNumber(count)
	for named = math.min(total, 3), 1, -1 do
		local shownNames = {}
		for i = 1, named do
			local name = tostring(names[i])
			if #name > MAX_NAME then
				name = string.sub(name, 1, MAX_NAME - 3) .. "..."
			end
			shownNames[i] = prefix .. name
		end
		local who = table.concat(shownNames, ", ")
		if total > named then
			who = who .. string.format(" and %d more", total - named)
		elseif named > 1 then
			who = string.gsub(who, ", ([^,]*)$", " and %1")
		end
		local text = string.format("Welcome, %s! The city now has %s followers.", who, countText)
		if #text <= MAX_MESSAGE then
			return text
		end
	end
	return string.format("Welcome, %d new followers! The city now has %s followers.", total, countText)
end

----------------------------------------------------------------------
-- building the board
----------------------------------------------------------------------
local function label(parent, name, position, size, font, color)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Position = position
	l.Size = size
	l.Font = font
	l.TextColor3 = color
	l.TextScaled = true
	l.Text = ""
	l.Parent = parent
	return l
end

local function buildFace(panel, face)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "BoardText" .. face.Name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(CANVAS_W, CANVAS_H)
	gui.LightInfluence = 0 -- the board keeps glowing at night
	gui.AlwaysOnTop = false
	pcall(function()
		gui.MaxDistance = 900 -- readable from far away
	end)

	label(gui, "Title", UDim2.fromScale(0.06, 0.06), UDim2.fromScale(0.88, 0.15), Enum.Font.GothamBold, GREEN).Text =
		string.upper(tostring(Config.BoardTitle or "FOLLOWERS"))
	local number = label(gui, "Number", UDim2.fromScale(0.06, 0.22), UDim2.fromScale(0.88, 0.46), Enum.Font.GothamBlack, GOLD)
	local caption = label(gui, "Caption", UDim2.fromScale(0.04, 0.83), UDim2.fromScale(0.92, 0.11), Enum.Font.GothamMedium, SOFT)

	local track = Instance.new("Frame")
	track.Name = "BarTrack"
	track.BackgroundColor3 = TRACK
	track.BorderSizePixel = 0
	track.Position = UDim2.fromScale(0.1, 0.72)
	track.Size = UDim2.fromScale(0.8, 0.06)
	track.Parent = gui
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0.5, 0)
	trackCorner.Parent = track

	local fill = Instance.new("Frame")
	fill.Name = "BarFill"
	fill.BackgroundColor3 = GREEN
	fill.BorderSizePixel = 0
	fill.Size = UDim2.fromScale(0, 1)
	fill.Parent = track
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = fill

	gui.Parent = panel
	faces[#faces + 1] = { number = number, caption = caption, fill = fill }
end

local function buildBoard()
	local root = CityLayout.getRoot()
	if not root then
		Util.warn("The big board could not be built because the city is not ready.")
		return
	end
	local model = Instance.new("Model")
	model.Name = "FollowerBoard"
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- all pieces appear together
	end)

	local top = BOTTOM + HEIGHT
	local floor = CityLayout.SidewalkTop
	for _, x in ipairs({ -POST_X, POST_X }) do
		Util.part(model, {
			name = "BoardPost",
			size = Vector3.new(1.4, top - floor, 1.4),
			cframe = CFrame.new(x, floor + (top - floor) / 2, 0),
			color = METAL,
			material = Enum.Material.Metal,
			collide = true,
		})
		Util.part(model, {
			name = "BoardFoot",
			size = Vector3.new(3.4, 0.6, 3.4),
			cframe = CFrame.new(x, floor + 0.3, 0),
			color = METAL,
			material = Enum.Material.Metal,
			collide = true,
			shadow = false,
		})
	end

	local middle = BOTTOM + HEIGHT / 2
	Util.part(model, {
		name = "BoardFrame",
		size = Vector3.new(WIDTH + 1.6, HEIGHT + 1.6, 1),
		cframe = CFrame.new(0, middle, 0),
		color = FRAME,
		material = Enum.Material.Metal,
	})
	for _, y in ipairs({ BOTTOM - 1.1, top + 1.1 }) do
		Util.part(model, {
			name = "BoardGlow",
			size = Vector3.new(WIDTH + 1.6, 0.4, 1.5),
			cframe = CFrame.new(0, y, 0),
			color = GREEN,
			material = Enum.Material.Neon,
			shadow = false,
			query = false,
		})
	end

	-- The screen itself is a thin slab in front of the frame; it shows the same on both sides.
	local panel = Util.part(model, {
		name = "BoardScreen",
		size = Vector3.new(WIDTH, HEIGHT, 1.4),
		cframe = CFrame.lookAt(Vector3.new(0, middle, 0), Vector3.new(0, middle, 1)),
		color = PANEL,
		material = Enum.Material.SmoothPlastic,
	})
	buildFace(panel, Enum.NormalId.Front)
	buildFace(panel, Enum.NormalId.Back)

	model.Parent = root
end

----------------------------------------------------------------------
-- keeping the numbers up to date
----------------------------------------------------------------------
local function showNumber(count)
	shown = count
	local text = Util.formatNumber(count)
	for _, face in ipairs(faces) do
		face.number.Text = text
	end
end

local function showProgress(count)
	local text, fraction = FollowerBoard.captionFor(count, Districts.getMilestones())
	for _, face in ipairs(faces) do
		face.caption.Text = text
		face.fill.Size = UDim2.fromScale(fraction, 1)
	end
end

-- The number counts up when a few followers arrive (a big jump simply appears at once).
local function animateTo(count)
	animation = animation + 1
	local mine = animation
	local from = shown
	if from == nil or count <= from or count - from > 60 then
		showNumber(count)
		return
	end
	task.spawn(function()
		local steps = math.min(count - from, 12)
		for i = 1, steps do
			if mine ~= animation then
				return
			end
			showNumber(from + math.ceil((count - from) * i / steps))
			if i < steps then
				task.wait(0.12)
			end
		end
	end)
end

local function refresh()
	local count = Districts.getCount()
	if #faces > 0 then
		showProgress(count)
		animateTo(count)
	end
	return count
end

function FollowerBoard.init()
	if Config.ShowBoard ~= false then
		buildBoard()
		refresh()
	end

	-- Who is new? (A house that is only rebuilt because its style changed is not new.)
	FollowerSync.onHouseAdded(function(id, entry)
		if seen[id] then
			return
		end
		seen[id] = true
		if firstSyncDone then
			newcomers[#newcomers + 1] = entry.data.display_name
		end
	end)

	FollowerSync.onSynced(function()
		local count = refresh()
		local names = newcomers
		newcomers = {}
		if firstSyncDone and Config.WelcomeMessages ~= false then
			local text = FollowerBoard.welcomeText(names, count)
			if text then
				HouseInteraction.toastAll(text)
			end
		end
		firstSyncDone = true
	end)
end

return FollowerBoard
