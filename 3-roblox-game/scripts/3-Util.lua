--[[
FOLLOWER CITY  -  Util
TYPE: ModuleScript      NAME: Util      PARENT: Main (the Script inside ServerScriptService)

Small helpers that the other scripts share. You never need to edit this one.
]]

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Util = {}

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local SMALL_PART = 2.5 -- parts no bigger than this (in studs, in every direction) do not cast a shadow

function Util.log(...)
	print("[Follower City]", ...)
end

function Util.warn(...)
	warn("[Follower City]", ...)
end

-- Seconds on the real clock (with fractions). Used for "not more than once per second" rules.
function Util.now()
	local ok, seconds = pcall(function()
		return Workspace:GetServerTimeNow()
	end)
	if ok and type(seconds) == "number" then
		return seconds
	end
	return os.time()
end

-- Looks up a material by name; uses the fallback if this Studio version does not have it.
function Util.material(name, fallbackName)
	local ok, item = pcall(function()
		return Enum.Material[name]
	end)
	if ok and item then
		return item
	end
	return Enum.Material[fallbackName]
end

-- The same follower always gets the same "random" choices (colors, tree spots),
-- on every server. Plain whole-number math keeps the answer identical everywhere.
function Util.rand(seed, salt, count)
	local x = ((math.floor(seed) % 2147483647) * 48271 + salt * 69621 + 12345) % 2147483647 -- every product stays below 2^53, so the result is exact
	x = (x * 48271) % 2147483647
	x = (x * 48271) % 2147483647
	return (x % count) + 1
end

function Util.pick(list, seed, salt)
	return list[Util.rand(seed, salt, #list)]
end

-- "2026-11-22T10:15:30.123+00:00"  ->  "Nov 22, 2026"
function Util.formatDate(iso)
	if type(iso) ~= "string" then
		return ""
	end
	local y, m, d = string.match(iso, "^(%d%d%d%d)%-(%d%d)%-(%d%d)")
	if not y then
		return ""
	end
	local month = MONTHS[tonumber(m)]
	local day = tonumber(d)
	if not month or not day or day < 1 or day > 31 then
		return ""
	end
	return string.format("%s %d, %s", month, day, y)
end

function Util.tag(instance, tagName)
	CollectionService:AddTag(instance, tagName)
end

-- 1234567 -> "1,234,567"
function Util.formatNumber(value)
	local text = tostring(math.floor(Util.number(value, 0, -1e15, 1e15)))
	while true do
		local replaced
		text, replaced = string.gsub(text, "^(-?%d+)(%d%d%d)", "%1,%2")
		if replaced == 0 then
			return text
		end
	end
end

-- Reads a setting from Config and keeps it inside a sensible range. A wrong value (a word, an empty
-- space, a huge number) falls back to the default, so a typo in Config can never break the game.
function Util.number(value, default, minimum, maximum)
	local number = tonumber(value)
	if number == nil or number ~= number or number == math.huge or number == -math.huge then
		number = default
	end
	return math.clamp(number, minimum, maximum)
end

-- The few settings that the players' own screens need (music, the stats box, how many houses there are).
-- They live in one folder in ReplicatedStorage. Nothing private is ever put there.
local settingsFolder = nil
function Util.publicSettings()
	if settingsFolder and settingsFolder.Parent then
		return settingsFolder
	end
	local storage = game:GetService("ReplicatedStorage")
	settingsFolder = storage:FindFirstChild("FollowerCitySettings")
	if not settingsFolder then
		settingsFolder = Instance.new("Folder")
		settingsFolder.Name = "FollowerCitySettings"
		settingsFolder.Parent = storage
	end
	return settingsFolder
end

-- Makes one anchored Part. spec fields:
--   name, size, cframe, color, material, shape, transparency,
--   collide (true = solid, default false), shadow (false = no shadow), query (false = ignore raycasts)
function Util.part(parent, spec)
	local p = Instance.new("Part")
	p.Name = spec.name or "Part"
	p.Anchored = true
	if spec.shape then
		p.Shape = spec.shape -- set the shape first, then the size
	end
	p.Size = spec.size
	p.CFrame = spec.cframe
	p.Color = spec.color or Color3.fromRGB(200, 200, 200)
	p.Material = spec.material or Enum.Material.SmoothPlastic
	p.Transparency = spec.transparency or 0
	p.CanCollide = (spec.collide == true)
	p.CanTouch = false
	if spec.query == false then
		p.CanQuery = false
	end
	-- Very small parts (flowers, knobs, window bars) do not need a shadow. Leaving it out saves work, especially on phones.
	local size = spec.size
	if spec.shadow == false or (spec.shadow == nil and math.max(size.X, size.Y, size.Z) <= SMALL_PART) then
		p.CastShadow = false
	end
	p.Parent = parent
	return p
end

-- Puts text on one face of a part (a sign). lines is a list like
--   { { text = "@kai", height = 0.6 }, { text = "small print", height = 0.25 } }
-- height = share of the sign's height (all heights together should stay under 0.85).
function Util.signText(part, lines, face, canvasWidth, canvasHeight)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignText"
	gui.Face = face or Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(canvasWidth or 800, canvasHeight or 260)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	pcall(function()
		gui.MaxDistance = 140 -- far-away signs are not drawn (this property is newer, so it is wrapped in pcall)
	end)

	local frame = Instance.new("Frame")
	frame.Name = "Border"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(0.97, 0.9)
	frame.Position = UDim2.fromScale(0.015, 0.05)
	frame.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Thickness = 8
	stroke.Parent = frame

	local total = 0.04 * (#lines - 1)
	for _, line in ipairs(lines) do
		total = total + line.height
	end
	local top = (1 - total) / 2 -- centers the text block on the sign
	for index, line in ipairs(lines) do
		local label = Instance.new("TextLabel")
		label.Name = "Line" .. tostring(index)
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(0.88, line.height)
		label.Position = UDim2.fromScale(0.06, top)
		label.Text = tostring(line.text or "")
		label.TextScaled = true
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = line.color or Color3.fromRGB(255, 255, 255)
		label.Parent = gui
		top = top + line.height + 0.04
	end

	gui.Parent = part
	return gui
end

return Util
