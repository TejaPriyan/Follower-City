--[[
FOLLOWER CITY  -  HouseBuilder
TYPE: ModuleScript      NAME: HouseBuilder      PARENT: Main (the Script inside ServerScriptService)

Builds one house, out of plain Parts, for one follower:
  9 styles, a door, windows that glow at night, a garden, a path, a street lamp and a name sign.
Every house also gets an invisible spot called "NpcSpot" where the follower's
character stands (the Characters script puts it there).

You never need to edit this one.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)

local HouseBuilder = {}

HouseBuilder.STYLE_COUNT = 9
HouseBuilder.STYLE_NAMES = { "Cozy cottage", "Modern box", "Townhouse", "Farmhouse", "Tall tower", "Seaside villa", "Luxury villa", "Glass penthouse", "Royal palace" }

local SIGNATURE_NAME = "teja_priyan_007"

function HouseBuilder.isSignatureName(name)
	return string.lower(tostring(name or "")) == SIGNATURE_NAME
end

local V3 = Vector3.new
local CF = CFrame.new
local rgb = Color3.fromRGB
local M = Enum.Material

local WINDOW_TAG = "CityWindow"
local LAMP_TAG = "CityLamp"
local HOUSE_TAG = "FollowerHouse"

local GLASS_DAY = rgb(150, 190, 215)
local GLASS_NIGHT = rgb(255, 214, 120)
local LAMP_DAY = rgb(226, 226, 212)
local LAMP_NIGHT = rgb(255, 226, 150)
local STONE = rgb(170, 168, 160)
local WOOD = rgb(110, 78, 52)
local TRUNK = rgb(112, 80, 56)
local TRIM = rgb(244, 240, 230)
local DARK = rgb(44, 46, 52)
local CARBON = rgb(24, 26, 32)
local GOLD = rgb(220, 180, 60)
local BRIGHT_GOLD = rgb(238, 192, 54)
local MARBLE = rgb(248, 246, 240)
local WARM_MARBLE = rgb(234, 226, 210)
local CHROME = rgb(222, 228, 236)
local CYAN_NEON = rgb(72, 232, 255)
local POOL_WATER = rgb(42, 210, 228)
local TAIL_RED = rgb(255, 38, 52)
local BRICK = rgb(150, 80, 70)
local SIGN_GREEN = rgb(13, 92, 69)
local SOIL = rgb(88, 62, 44)
local PATH_STONE = rgb(190, 186, 176)
local GREENS = { rgb(70, 130, 70), rgb(86, 150, 76), rgb(58, 116, 84) }
local FLOWERS = { rgb(235, 90, 110), rgb(255, 200, 60), rgb(250, 250, 250), rgb(170, 110, 220), rgb(255, 150, 60) }

local isNight = false
local nightToken = 0

----------------------------------------------------------------------
-- day / night look of windows and lamps
----------------------------------------------------------------------
local function styleWindow(part, night)
	if night then
		part.Material = M.Neon
		part.Color = GLASS_NIGHT
	else
		part.Material = M.Glass
		part.Color = GLASS_DAY
	end
end

local function styleLamp(part, night)
	if night then
		part.Material = M.Neon
		part.Color = LAMP_NIGHT
	else
		part.Material = M.SmoothPlastic
		part.Color = LAMP_DAY
	end
end

-- Switches every window and lamp in the city. Called by the clock watcher below.
function HouseBuilder.setNight(night)
	isNight = night
	nightToken = nightToken + 1
	local mine = nightToken
	local count = 0
	for _, part in ipairs(CollectionService:GetTagged(WINDOW_TAG)) do
		if mine ~= nightToken then
			return
		end
		if part.Parent then
			styleWindow(part, isNight)
		end
		count = count + 1
		if count % 300 == 0 then
			task.wait()
		end
	end
	for _, part in ipairs(CollectionService:GetTagged(LAMP_TAG)) do
		if mine ~= nightToken then
			return
		end
		if part.Parent then
			styleLamp(part, isNight)
		end
		count = count + 1
		if count % 300 == 0 then
			task.wait()
		end
	end
end

-- For the districts: makes any part a street-lamp bulb that glows at night like all the others.
function HouseBuilder.registerLamp(bulb)
	Util.tag(bulb, LAMP_TAG)
	styleLamp(bulb, isNight)
end

-- Looks at Lighting.ClockTime every 2 seconds: night is from 18:00 to 06:00.
function HouseBuilder.watchClock()
	task.spawn(function()
		while true do
			local hour = Lighting.ClockTime
			local night = (hour < 6) or (hour >= 18)
			if night ~= isNight then
				HouseBuilder.setNight(night)
			end
			task.wait(2)
		end
	end)
end

----------------------------------------------------------------------
-- building blocks. Everything is placed in the house's own coordinates:
--   x = to the right, y = up, z = toward the BACK of the plot (the street is at -z).
--   The lawn is 40 x 40, so x and z run from -20 to 20.
----------------------------------------------------------------------
local function box(c, name, sx, sy, sz, x, y, z, color, material, collide)
	return Util.part(c.model, {
		name = name,
		size = V3(sx, sy, sz),
		cframe = c.root * CF(x, y, z),
		color = color,
		material = material,
		collide = collide,
	})
end

-- A cylinder standing upright (Roblox cylinders lie on their side, so we turn them).
local function cylinder(c, name, diameter, height, x, y, z, color, material, collide)
	return Util.part(c.model, {
		name = name,
		shape = Enum.PartType.Cylinder,
		size = V3(height, diameter, diameter),
		cframe = c.root * CF(x, y, z) * CFrame.Angles(0, 0, math.rad(90)),
		color = color,
		material = material,
		collide = collide,
	})
end

local function ball(c, name, diameter, x, y, z, color, material)
	return Util.part(c.model, {
		name = name,
		shape = Enum.PartType.Ball,
		size = V3(diameter, diameter, diameter),
		cframe = c.root * CF(x, y, z),
		color = color,
		material = material,
	})
end

-- A flat board that runs from point p0 to point p1 (used for roofs and palm leaves).
local function slab(c, name, p0, p1, width, thickness, color, material, collide)
	local a = c.root * p0
	local b = c.root * p1
	return Util.part(c.model, {
		name = name,
		size = V3(width, thickness, (b - a).Magnitude),
		cframe = CFrame.lookAt((a + b) / 2, b),
		color = color,
		material = material,
		collide = collide,
	})
end

local function boxOpt(c, name, sx, sy, sz, x, y, z, color, material, collide, opts)
	opts = opts or {}
	local p = Util.part(c.model, {
		name = name,
		size = V3(sx, sy, sz),
		cframe = c.root * CF(x, y, z),
		color = color,
		material = material,
		collide = collide,
		shadow = opts.shadow,
		transparency = opts.transparency,
		shape = opts.shape,
	})
	if opts.reflectance then
		p.Reflectance = opts.reflectance
	end
	return p
end

local function angledBox(c, name, sx, sy, sz, x, y, z, rx, ry, rz, color, material, collide, opts)
	opts = opts or {}
	local p = Util.part(c.model, {
		name = name,
		size = V3(sx, sy, sz),
		cframe = c.root * CF(x, y, z) * CFrame.Angles(math.rad(rx), math.rad(ry), math.rad(rz)),
		color = color,
		material = material,
		collide = collide,
		shadow = opts.shadow,
		transparency = opts.transparency,
		shape = opts.shape,
	})
	if opts.reflectance then
		p.Reflectance = opts.reflectance
	end
	return p
end

local function cylOpt(c, name, diameter, height, x, y, z, color, material, collide, opts)
	opts = opts or {}
	local p = Util.part(c.model, {
		name = name,
		shape = Enum.PartType.Cylinder,
		size = V3(height, diameter, diameter),
		cframe = c.root * CF(x, y, z) * CFrame.Angles(0, 0, math.rad(90)),
		color = color,
		material = material,
		collide = collide,
		shadow = opts.shadow,
		transparency = opts.transparency,
	})
	if opts.reflectance then
		p.Reflectance = opts.reflectance
	end
	return p
end

local function glowWindow(c, sx, sy, sz, x, y, z)
	local glass = boxOpt(c, "Window", sx, sy, sz, x, y, z, GLASS_DAY, M.Glass, false, { shadow = false, reflectance = 0.2 })
	Util.tag(glass, WINDOW_TAG)
	styleWindow(glass, isNight)
	return glass
end

local function framedWindowFront(c, x, y, w, h, wallZ, frameColor, frameMat, frameRef)
	boxOpt(c, "WindowFrame", w + 0.7, h + 0.7, 0.28, x, y, wallZ - 0.14, frameColor, frameMat or M.SmoothPlastic, false, { shadow = false, reflectance = frameRef })
	return glowWindow(c, w, h, 0.34, x, y, wallZ - 0.17)
end

local function framedWindowBack(c, x, y, w, h, wallZ, frameColor, frameMat, frameRef)
	if frameColor then
		boxOpt(c, "WindowFrame", w + 0.7, h + 0.7, 0.28, x, y, wallZ + 0.14, frameColor, frameMat or M.SmoothPlastic, false, { shadow = false, reflectance = frameRef })
	end
	return glowWindow(c, w, h, 0.34, x, y, wallZ + 0.17)
end

local function lampOrb(c, name, diameter, x, y, z)
	local bulb = boxOpt(c, name, diameter, diameter, diameter, x, y, z, LAMP_DAY, M.SmoothPlastic, false, { shape = Enum.PartType.Ball, shadow = false })
	Util.tag(bulb, LAMP_TAG)
	styleLamp(bulb, isNight)
	return bulb
end

local function lampStrip(c, name, sx, sy, sz, x, y, z)
	local bulb = boxOpt(c, name, sx, sy, sz, x, y, z, LAMP_DAY, M.SmoothPlastic, false, { shadow = false })
	Util.tag(bulb, LAMP_TAG)
	styleLamp(bulb, isNight)
	return bulb
end

local function windowFront(c, x, y, w, h, wallZ, frameColor)
	box(c, "WindowFrame", w + 0.9, h + 0.9, 0.3, x, y, wallZ - 0.15, frameColor, M.SmoothPlastic, false)
	local glass = box(c, "Window", w, h, 0.34, x, y, wallZ - 0.16, GLASS_DAY, M.Glass, false)
	Util.tag(glass, WINDOW_TAG)
	styleWindow(glass, isNight)
end

-- side = 1 for the wall on the right (+x), -1 for the wall on the left. wallX is how far that wall is from the middle.
local function windowSide(c, side, wallX, y, z, w, h)
	local glass = box(c, "Window", 0.34, h, w, side * (wallX + 0.16), y, z, GLASS_DAY, M.Glass, false)
	Util.tag(glass, WINDOW_TAG)
	styleWindow(glass, isNight)
end

-- y0 = height of the floor the door stands on.
local function door(c, x, y0, wallZ, color, trim)
	box(c, "DoorFrame", 4.0, 6.0, 0.3, x, y0 + 3.0, wallZ - 0.15, trim or TRIM, M.SmoothPlastic, false)
	box(c, "Door", 3.2, 5.6, 0.36, x, y0 + 2.8, wallZ - 0.18, color, M.Wood, false)
	ball(c, "DoorKnob", 0.45, x + 1.1, y0 + 2.7, wallZ - 0.5, GOLD, M.Metal)
end

-- A roof with two slopes (ridge runs left-right). The two triangle ends are filled with steps.
local function gableRoof(c, W, D, zc, wallTop, pitchDeg, overhang, color, material, wallColor, wallMaterial)
	local theta = math.rad(pitchDeg)
	local half = D / 2
	local rise = half * math.tan(theta)
	local thick = 0.6
	local lift = (thick / 2) / math.cos(theta)
	local drop = overhang * math.tan(theta)
	local width = W + overhang * 2
	local ridge = V3(0, wallTop + rise + lift, zc)
	local eaveFront = V3(0, wallTop - drop + lift, zc - half - overhang)
	local eaveBack = V3(0, wallTop - drop + lift, zc + half + overhang)
	slab(c, "RoofFront", eaveFront, ridge + (ridge - eaveFront).Unit * 0.35, width, thick, color, material, false)
	slab(c, "RoofBack", eaveBack, ridge + (ridge - eaveBack).Unit * 0.35, width, thick, color, material, false)

	local steps = 4
	local stepHeight = rise / steps
	for i = 1, steps do
		local span = D * (1 - (i - 0.5) / steps)
		for _, side in ipairs({ 1, -1 }) do
			box(c, "GableEnd", 0.6, stepHeight + 0.02, span, side * (W / 2 - 0.3), wallTop + stepHeight * (i - 0.5), zc, wallColor, wallMaterial, false)
		end
	end
end

----------------------------------------------------------------------
-- garden and street furniture
----------------------------------------------------------------------
local function path(c, x, startZ, width)
	local length = (startZ - 0.3) + 20
	box(c, "Path", width, 0.12, length, x, 0.06, (startZ - 0.3 - 20) / 2, PATH_STONE, M.Concrete, false)
end

local function flowerBed(c, x, z, width, salt)
	box(c, "FlowerBed", width, 0.5, 1.5, x, 0.25, z, SOIL, M.SmoothPlastic, false)
	local count = math.max(2, math.floor(width / 1.1))
	for i = 1, count do
		local fx = x - width / 2 + (i - 0.5) * (width / count)
		local fz = z + ((i % 2 == 0) and 0.25 or -0.25)
		ball(c, "Flower", 0.8, fx, 0.85, fz, Util.pick(FLOWERS, c.seed, salt + i), M.SmoothPlastic)
	end
end

local function bush(c, x, z, diameter, salt)
	ball(c, "Bush", diameter, x, diameter * 0.45, z, Util.pick(GREENS, c.seed, salt), M.Grass)
end

local function tree(c, x, z, scale, salt)
	cylinder(c, "TreeTrunk", 1.1 * scale, 4.2 * scale, x, 2.1 * scale, z, TRUNK, M.Wood, true)
	ball(c, "TreeLeaves", 6 * scale, x, 6.4 * scale, z, Util.pick(GREENS, c.seed, salt), M.Grass)
end

local function lamp(c, x, z)
	cylinder(c, "LampPost", 0.5, 6, x, 3, z, DARK, M.Metal, false)
	local bulb = ball(c, "LampLight", 1.5, x, 6.4, z, LAMP_DAY, M.SmoothPlastic)
	Util.tag(bulb, LAMP_TAG)
	styleLamp(bulb, isNight)
end

local function nameSign(c, text)
	for _, x in ipairs({ 5.5, 11.5 }) do
		box(c, "SignPost", 0.5, 4.4, 0.5, x, 2.2, -17.3, WOOD, M.Wood, false)
	end
	local board = box(c, "NameSign", 9, 2.6, 0.4, 8.5, 4.7, -17.5, SIGN_GREEN, M.SmoothPlastic, false)
	Util.signText(board, { { text = text, height = 0.6 } }, Enum.NormalId.Front, 800, 260)
end

-- Where the follower's character will stand: on the lawn beside the path, looking at the street.
local function npcSpot(c)
	local spot = Util.part(c.model, {
		name = "NpcSpot",
		size = V3(2, 0.2, 2),
		cframe = c.root * CF(-7.5, 0.1, -12.5),
		color = rgb(255, 255, 255),
		transparency = 1,
		collide = false,
		query = false,
		shadow = false,
	})
	spot:SetAttribute("Purpose", "Where this follower's character stands")
end

----------------------------------------------------------------------
-- luxury vehicles, driveways, pools and landscaping
----------------------------------------------------------------------
local function luxuryPath(c, x, startZ, width, color, material)
	local endZ = -19.75
	local length = startZ - endZ
	if length < 0.2 then
		return
	end
	boxOpt(c, "Path", width, 0.12, length, x, 0.06, (startZ + endZ) / 2, color or PATH_STONE, material or M.Concrete, false, { shadow = false })
end

local function driveway(c, x, startZ, width, color, material, trimColor)
	local endZ = -19.75
	local length = startZ - endZ
	local zc = (startZ + endZ) / 2
	boxOpt(c, "Driveway", width, 0.12, length, x, 0.06, zc, color, material, false, { shadow = false, reflectance = 0.08 })
	if trimColor then
		for _, side in ipairs({ -1, 1 }) do
			boxOpt(c, "DrivewayTrim", 0.2, 0.15, length, x + side * (width / 2 - 0.1), 0.075, zc, trimColor, M.Metal, false, { shadow = false, reflectance = 0.35 })
		end
	end
end

-- Sculpted metallic sports car / convertible / supercar parked facing the street (-z).
local function luxuryCar(c, cx, cz, kind, paintColor, trimColor, caliperColor)
	local y0 = 0.12
	local rimColor = (kind == "lamborghini" or kind == "supercar") and rgb(46, 50, 58) or CHROME
	local hubColor = caliperColor or BRIGHT_GOLD

	-- 4 wide alloy wheels (Roblox cylinders already align along local X = left-right axle)
	for _, sx in ipairs({ -2.08, 2.08 }) do
		for _, sz in ipairs({ -2.85, 2.85 }) do
			boxOpt(c, "CarTire", 0.74, 1.54, 1.54, cx + sx, y0 + 0.77, cz + sz, CARBON, M.SmoothPlastic, false, { shape = Enum.PartType.Cylinder, shadow = false })
			boxOpt(c, "CarRim", 0.80, 1.02, 1.02, cx + sx, y0 + 0.77, cz + sz, rimColor, M.Metal, false, { shape = Enum.PartType.Cylinder, shadow = false, reflectance = 0.5 })
			boxOpt(c, "CarCaliper", 0.84, 0.42, 0.42, cx + sx, y0 + 0.77, cz + sz, hubColor, M.SmoothPlastic, false, { shadow = false })
		end
	end

	-- Aerodynamic underbody, front carbon splitter and rear diffuser
	boxOpt(c, "CarChassis", 4.3, 0.32, 8.6, cx, y0 + 0.44, cz, CARBON, M.SmoothPlastic, true, { shadow = false })
	boxOpt(c, "CarSplitter", 4.5, 0.16, 1.2, cx, y0 + 0.30, cz - 4.2, CARBON, M.SmoothPlastic, false, { shadow = false })
	boxOpt(c, "CarDiffuser", 4.4, 0.34, 0.9, cx, y0 + 0.42, cz + 4.2, CARBON, M.SmoothPlastic, false, { shadow = false })

	-- Metallic sculpted body, wedge hood and side air intakes
	boxOpt(c, "CarBody", 4.46, 0.90, 7.8, cx, y0 + 1.04, cz + 0.15, paintColor, M.Metal, true, { reflectance = 0.46 })
	angledBox(c, "CarHood", 4.1, 0.44, 3.0, cx, y0 + 1.42, cz - 2.65, -10, 0, 0, paintColor, M.Metal, false, { shadow = false, reflectance = 0.48 })
	for _, side in ipairs({ -1, 1 }) do
		boxOpt(c, "CarIntake", 0.22, 0.54, 2.2, cx + side * 2.22, y0 + 1.06, cz + 0.65, CARBON, M.Metal, false, { shadow = false, reflectance = 0.2 })
	end

	if kind == "convertible" then
		angledBox(c, "CarWindshield", 3.6, 0.16, 1.75, cx, y0 + 1.90, cz - 1.05, -30, 0, 0, rgb(32, 48, 66), M.Glass, false, { shadow = false, reflectance = 0.5 })
		boxOpt(c, "CarWindshieldTrim", 3.66, 0.12, 0.14, cx, y0 + 2.34, cz - 0.30, CHROME, M.Metal, false, { shadow = false, reflectance = 0.6 })
		boxOpt(c, "CarCockpit", 3.3, 0.22, 2.7, cx, y0 + 1.44, cz + 0.60, CARBON, M.SmoothPlastic, false, { shadow = false })
		for _, sx in ipairs({ -0.85, 0.85 }) do
			boxOpt(c, "CarSeat", 1.15, 0.90, 0.72, cx + sx, y0 + 1.82, cz + 1.05, rgb(206, 156, 108), M.SmoothPlastic, false, { shadow = false })
			boxOpt(c, "CarRollHoop", 0.76, 0.46, 0.16, cx + sx, y0 + 2.24, cz + 1.72, CHROME, M.Metal, false, { shadow = false, reflectance = 0.6 })
		end
		boxOpt(c, "CarRearDeck", 3.9, 0.32, 2.2, cx, y0 + 1.56, cz + 2.95, paintColor, M.Metal, false, { shadow = false, reflectance = 0.45 })
	elseif kind == "coupe" then
		angledBox(c, "CarWindshield", 3.45, 0.18, 2.0, cx, y0 + 1.96, cz - 0.85, -28, 0, 0, rgb(24, 34, 48), M.Glass, false, { shadow = false, reflectance = 0.5 })
		boxOpt(c, "CarCabinGlass", 3.32, 0.70, 2.55, cx, y0 + 1.96, cz + 0.85, rgb(24, 34, 48), M.Glass, false, { shadow = false, reflectance = 0.45 })
		boxOpt(c, "CarRoof", 3.38, 0.22, 2.45, cx, y0 + 2.40, cz + 0.82, paintColor, M.Metal, false, { shadow = false, reflectance = 0.46 })
		boxOpt(c, "CarRearDeck", 3.9, 0.32, 2.2, cx, y0 + 1.60, cz + 2.85, paintColor, M.Metal, false, { shadow = false, reflectance = 0.45 })
		boxOpt(c, "CarLipSpoiler", 4.15, 0.16, 0.52, cx, y0 + 1.86, cz + 4.05, trimColor or CARBON, M.Metal, false, { shadow = false, reflectance = 0.35 })
	else
		-- Wedge supercar / Lamborghini profile with raked glass canopy, engine louvers and GT rear wing
		angledBox(c, "CarWindshield", 3.5, 0.18, 2.2, cx, y0 + 1.90, cz - 0.95, -24, 0, 0, rgb(20, 26, 36), M.Glass, false, { shadow = false, reflectance = 0.55 })
		boxOpt(c, "CarCabinGlass", 3.22, 0.64, 2.55, cx, y0 + 1.90, cz + 0.90, rgb(20, 26, 36), M.Glass, false, { shadow = false, reflectance = 0.5 })
		boxOpt(c, "CarRoof", 3.26, 0.24, 2.30, cx, y0 + 2.32, cz + 0.85, trimColor or CARBON, M.Metal, false, { shadow = false, reflectance = 0.42 })
		angledBox(c, "CarEngineDeck", 3.35, 0.18, 2.2, cx, y0 + 1.96, cz + 2.80, 16, 0, 0, trimColor or CARBON, M.Metal, false, { shadow = false, reflectance = 0.35 })
		for _, sx in ipairs({ -1.35, 1.35 }) do
			boxOpt(c, "CarWingPylon", 0.16, 0.72, 0.46, cx + sx, y0 + 2.02, cz + 3.95, CARBON, M.Metal, false, { shadow = false })
		end
		boxOpt(c, "CarRearWing", 4.55, 0.14, 0.82, cx, y0 + 2.42, cz + 4.12, trimColor or CARBON, M.Metal, false, { shadow = false, reflectance = 0.45 })
		for _, sx in ipairs({ -2.26, 2.26 }) do
			boxOpt(c, "CarWingEnd", 0.10, 0.42, 0.86, cx + sx, y0 + 2.42, cz + 4.12, paintColor, M.Metal, false, { shadow = false, reflectance = 0.45 })
		end
		if kind == "lamborghini" then
			boxOpt(c, "CarCrest", 0.36, 0.10, 0.54, cx, y0 + 1.48, cz - 3.65, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.6 })
		end
	end

	-- LED headlights (tagged LAMP_TAG so they glow bright at night), crimson taillight bar and chrome exhausts
	for _, sx in ipairs({ -1.48, 1.48 }) do
		lampStrip(c, "CarHeadlight", 0.86, 0.22, 0.24, cx + sx, y0 + 1.06, cz - 4.12)
	end
	boxOpt(c, "CarTailBar", 3.96, 0.20, 0.18, cx, y0 + 1.22, cz + 4.26, TAIL_RED, M.Neon, false, { shadow = false })
	for _, sx in ipairs({ -0.95, 0.95 }) do
		boxOpt(c, "CarExhaust", 0.56, 0.24, 0.26, cx + sx, y0 + 0.50, cz + 4.55, CHROME, M.Metal, false, { shadow = false, reflectance = 0.6 })
	end
end

local function cypressTree(c, x, z, height, salt)
	local leaf = Util.pick(GREENS, c.seed, salt)
	cylOpt(c, "TreeTrunk", 0.85, 2.6, x, 1.3, z, TRUNK, M.Wood, true)
	cylOpt(c, "TreeLeaves", 3.6, height * 0.45, x, 2.6 + height * 0.22, z, leaf, M.Grass, false, { shadow = false })
	cylOpt(c, "TreeLeaves", 2.5, height * 0.35, x, 2.6 + height * 0.56, z, leaf, M.Grass, false, { shadow = false })
	boxOpt(c, "TreeLeaves", 1.7, 1.7, 1.7, x, 2.6 + height * 0.80, z, leaf, M.Grass, false, { shape = Enum.PartType.Ball, shadow = false })
end

local function lounger(c, x, z, frameColor, frameMat)
	boxOpt(c, "LoungerFrame", 2.0, 0.34, 4.2, x, 0.42, z, frameColor, frameMat, false, { shadow = false })
	boxOpt(c, "LoungerCushion", 1.76, 0.22, 3.9, x, 0.66, z, rgb(250, 250, 248), M.Fabric, false, { shadow = false })
	angledBox(c, "LoungerBack", 1.76, 0.22, 1.35, x, 1.02, z + 1.55, 28, 0, 0, rgb(250, 250, 248), M.Fabric, false, { shadow = false })
end

local function doubleDoor(c, x, y0, wallZ, doorColor, trimColor, trimMat)
	boxOpt(c, "DoorFrame", 5.2, 6.4, 0.34, x, y0 + 3.2, wallZ - 0.16, trimColor, trimMat or M.Metal, false, { shadow = false, reflectance = 0.35 })
	boxOpt(c, "Door", 4.4, 6.0, 0.38, x, y0 + 3.0, wallZ - 0.19, doorColor, M.Wood, false, { shadow = false })
	boxOpt(c, "DoorSeam", 0.16, 6.0, 0.42, x, y0 + 3.0, wallZ - 0.21, trimColor, M.Metal, false, { shadow = false, reflectance = 0.4 })
	for _, dx in ipairs({ -0.55, 0.55 }) do
		boxOpt(c, "DoorHandle", 0.18, 1.3, 0.24, x + dx, y0 + 2.9, wallZ - 0.44, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.5 })
	end
end

----------------------------------------------------------------------
-- the 9 house styles
----------------------------------------------------------------------
local function cottage(c)
	local W, D, H, zc = 14, 12, 7, 2
	local front = zc - D / 2
	local wall = Util.pick({ rgb(247, 236, 212), rgb(238, 214, 190), rgb(214, 230, 214), rgb(224, 222, 238) }, c.seed, 1)
	local roof = Util.pick({ rgb(165, 72, 58), rgb(92, 108, 132), rgb(122, 86, 66) }, c.seed, 2)
	local doorColor = Util.pick({ rgb(120, 70, 50), rgb(52, 108, 94), rgb(170, 60, 60) }, c.seed, 3)

	box(c, "Foundation", W + 0.7, 0.9, D + 0.7, 0, 0.45, zc, STONE, M.Concrete, true)
	box(c, "Walls", W, H, D, 0, H / 2, zc, wall, M.SmoothPlastic, true)
	gableRoof(c, W, D, zc, H, 34, 1.2, roof, M.Slate, wall, M.SmoothPlastic)
	box(c, "Chimney", 2, 5.2, 2, 4.2, 9.6, zc + 2.2, BRICK, M.Brick, true)
	box(c, "ChimneyCap", 2.6, 0.4, 2.6, 4.2, 12.4, zc + 2.2, STONE, M.Concrete, false)

	door(c, 0, 0, front, doorColor)
	box(c, "DoorStep", 4.6, 0.4, 2.0, 0, 0.2, front - 1.2, STONE, M.Concrete, true)
	windowFront(c, -4.3, 4, 2.6, 2.6, front, TRIM)
	windowFront(c, 4.3, 4, 2.6, 2.6, front, TRIM)
	windowSide(c, 1, W / 2, 4, zc, 2.4, 2.4)
	windowSide(c, -1, W / 2, 4, zc, 2.4, 2.4)

	path(c, 0, front, 2.6)
	flowerBed(c, -4.6, front - 1.3, 3.6, 10)
	flowerBed(c, 4.6, front - 1.3, 3.6, 20)
	bush(c, -8.2, front - 0.6, 2.3, 3)
	bush(c, 8.2, front - 0.6, 2.3, 4)
	tree(c, -14, 13, 1.0, 5)
	tree(c, 14.5, 10, 0.9, 6)
end

local function modern(c)
	local W, D, H1, zc = 18, 13, 6.5, 3
	local front = zc - D / 2
	local wall = Util.pick({ rgb(240, 240, 238), rgb(222, 222, 218), rgb(234, 228, 216) }, c.seed, 1)
	local dark = Util.pick({ rgb(58, 60, 66), rgb(92, 88, 84), rgb(46, 70, 90) }, c.seed, 2)
	local wood = rgb(160, 112, 72)
	-- the upper box sticks out 2.5 studs over the front and covers the entrance
	local upFront = front - 2.5
	local upBack = zc + D / 2 - 1
	local upD = upBack - upFront
	local upZ = (upFront + upBack) / 2

	box(c, "Foundation", W + 0.6, 0.6, D + 0.6, 0, 0.3, zc, dark, M.Concrete, true)
	box(c, "GroundFloor", W, H1, D, 0, H1 / 2, zc, wall, M.Concrete, true)
	box(c, "LowerRoof", W + 0.8, 0.6, D + 0.8, 0, H1 + 0.3, zc, dark, M.Concrete, true)
	box(c, "UpperFloor", 12, 5.4, upD, 3, H1 + 0.6 + 2.7, upZ, dark, M.Concrete, true)
	box(c, "UpperRoof", 12.8, 0.6, upD + 0.8, 3, H1 + 0.6 + 5.4 + 0.3, upZ, wall, M.Concrete, true)
	box(c, "Column", 0.6, H1, 0.6, -2.7, H1 / 2, upFront + 0.4, dark, M.Metal, true)

	door(c, 1.5, 0, front, wood, DARK)
	windowFront(c, -5, 3.3, 6, 4.2, front, DARK)
	windowFront(c, 6.2, 3.2, 3.6, 3.6, front, DARK)
	windowFront(c, 3, 9.8, 8, 3.2, upFront, wall)
	windowSide(c, 1, 9, 9.8, upZ, 5, 3)
	windowSide(c, -1, 3, 9.8, upZ, 4, 3)
	windowSide(c, 1, W / 2, 3.3, zc, 5, 3.4)
	windowSide(c, -1, W / 2, 3.3, zc, 5, 3.4)

	path(c, 1.5, front, 2.6)
	flowerBed(c, -5.5, front - 1.3, 5, 10)
	bush(c, 6.5, front - 1.6, 2.2, 3)
	bush(c, 9.5, front - 1.8, 2.2, 4)
	tree(c, 15, 12, 0.8, 5)
	tree(c, -15, 14, 1.0, 6)
end

local function townhouse(c)
	local W, D, H, zc = 11, 14, 13, 3
	local front = zc - D / 2
	local facade = Util.pick({
		{ rgb(166, 84, 66), M.Brick },
		{ rgb(112, 74, 62), M.Brick },
		{ rgb(86, 100, 124), M.SmoothPlastic },
		{ rgb(196, 164, 98), M.SmoothPlastic },
		{ rgb(128, 148, 124), M.SmoothPlastic },
	}, c.seed, 1)
	local roofColor = Util.pick({ rgb(70, 72, 78), rgb(96, 64, 58) }, c.seed, 2)
	local doorColor = Util.pick({ rgb(40, 70, 100), rgb(150, 50, 50), rgb(50, 50, 56) }, c.seed, 3)
	local doorX = -2.8

	box(c, "Foundation", W + 0.7, 0.9, D + 0.7, 0, 0.45, zc, STONE, M.Concrete, true)
	box(c, "Walls", W, H, D, 0, H / 2, zc, facade[1], facade[2], true)
	box(c, "FloorBand", W + 0.5, 0.5, D + 0.5, 0, 6.6, zc, TRIM, M.SmoothPlastic, true)
	box(c, "Cornice", W + 1.2, 0.9, D + 1.2, 0, H + 0.45, zc, TRIM, M.SmoothPlastic, true)
	box(c, "Roof", W - 0.4, 0.5, D - 0.4, 0, H + 1.15, zc, roofColor, M.Slate, true)
	box(c, "RoofHut", 4, 2.6, 4.5, -2.2, H + 2.7, zc + 3.5, facade[1], facade[2], true)
	box(c, "Chimney", 1.8, 3.6, 1.8, 3, H + 3.2, zc - 3.5, BRICK, M.Brick, true)

	box(c, "Stoop", 5, 0.8, 3.4, doorX, 0.4, front - 2.0, STONE, M.Concrete, true)
	box(c, "StoopStep", 5, 0.4, 1.4, doorX, 0.2, front - 4.4, STONE, M.Concrete, true)
	door(c, doorX, 0.8, front, doorColor, TRIM)
	for _, dx in ipairs({ -2.2, 2.2 }) do
		box(c, "CanopyPost", 0.5, 6.2, 0.5, doorX + dx, 3.9, front - 3.3, TRIM, M.SmoothPlastic, true)
	end
	box(c, "Canopy", 5.6, 0.4, 3.8, doorX, 7.2, front - 2.0, roofColor, M.Slate, false)

	windowFront(c, 2.8, 4.2, 2.8, 3.2, front, TRIM)
	windowFront(c, -2.8, 9.8, 2.8, 3.4, front, TRIM)
	windowFront(c, 2.8, 9.8, 2.8, 3.4, front, TRIM)
	for _, side in ipairs({ 1, -1 }) do
		windowSide(c, side, W / 2, 4.2, zc, 3, 3.2)
		windowSide(c, side, W / 2, 9.8, zc, 3, 3.4)
	end

	path(c, doorX, front, 2.6)
	flowerBed(c, 2.8, front - 1.3, 4, 10)
	bush(c, -6.9, front - 1.0, 2.0, 3)
	tree(c, 14.5, 12, 1.0, 4)
	tree(c, -14.5, 14, 0.9, 5)
end

local function farmhouse(c)
	local W, D, H, zc = 18, 12, 7.5, 3
	local front = zc - D / 2
	local siding = Util.pick({ rgb(246, 244, 236), rgb(226, 236, 242), rgb(242, 230, 206) }, c.seed, 1)
	local roofColor = Util.pick({ rgb(78, 84, 92), rgb(138, 60, 52), rgb(70, 96, 80) }, c.seed, 2)
	local doorColor = Util.pick({ rgb(160, 50, 46), rgb(50, 92, 120), rgb(70, 110, 80) }, c.seed, 3)
	local barn = Util.pick({ rgb(170, 55, 45), rgb(150, 154, 158) }, c.seed, 4)
	local porch = 4.5

	box(c, "Foundation", W + 0.7, 0.9, D + 0.7, 0, 0.45, zc, STONE, M.Concrete, true)
	box(c, "Walls", W, H, D, 0, H / 2, zc, siding, M.WoodPlanks, true)
	gableRoof(c, W, D, zc, H, 40, 1.4, roofColor, M.Metal, siding, M.WoodPlanks)

	box(c, "PorchDeck", W - 1, 0.6, porch, 0, 0.3, front - porch / 2, rgb(150, 120, 90), M.WoodPlanks, true)
	for _, x in ipairs({ -8, -3.2, 3.2, 8 }) do
		box(c, "PorchPost", 0.6, 5.9, 0.6, x, 0.6 + 2.95, front - porch + 0.5, TRIM, M.Wood, true)
	end
	slab(c, "PorchRoof", V3(0, 6.55, front - porch - 0.5), V3(0, 6.95, front + 0.3), W + 0.6, 0.4, roofColor, M.Metal, false)

	door(c, 0, 0.6, front, doorColor, TRIM)
	windowFront(c, -5.2, 4.5, 2.6, 3.0, front, TRIM)
	windowFront(c, 5.2, 4.5, 2.6, 3.0, front, TRIM)
	for _, side in ipairs({ 1, -1 }) do
		windowSide(c, side, W / 2, 4.5, zc, 2.4, 2.6)
		windowSide(c, side, W / 2, H + 1.8, zc, 1.8, 1.8)
	end

	cylinder(c, "Silo", 4.8, 11, 15, 5.5, zc + 1, barn, M.Metal, true)
	ball(c, "SiloTop", 4.8, 15, 11, zc + 1, barn, M.Metal)
	for _, side in ipairs({ -1, 1 }) do
		box(c, "FenceRail", 15, 0.3, 0.25, side * 11.8, 1.2, -19.2, TRIM, M.Wood, false)
		for i = 0, 4 do
			box(c, "FencePost", 0.4, 1.8, 0.4, side * (4.3 + i * 3.75), 0.9, -19.2, TRIM, M.Wood, false)
		end
	end

	path(c, 0, front - porch + 0.3, 2.6)
	flowerBed(c, -6, front - porch - 1.3, 5, 10)
	flowerBed(c, 6, front - porch - 1.3, 5, 20)
	tree(c, -15, 11, 1.1, 4)
	tree(c, -10, 17, 0.9, 5)
end

local function tower(c)
	local W, D, H, zc = 10, 10, 19, 2
	local front = zc - D / 2
	local stone = Util.pick({ rgb(178, 172, 160), rgb(160, 150, 140), rgb(190, 180, 168) }, c.seed, 1)
	local roofColor = Util.pick({ rgb(70, 96, 140), rgb(112, 62, 100), rgb(60, 110, 92) }, c.seed, 2)
	local flagColor = Util.pick({ rgb(235, 90, 70), rgb(250, 200, 60), rgb(240, 240, 240) }, c.seed, 3)
	local pillar = rgb(132, 126, 116)

	box(c, "Foundation", W + 1, 0.9, D + 1, 0, 0.45, zc, STONE, M.Concrete, true)
	box(c, "Walls", W, H, D, 0, H / 2, zc, stone, M.Concrete, true)
	for _, x in ipairs({ -W / 2, W / 2 }) do
		for _, z in ipairs({ front, zc + D / 2 }) do
			box(c, "Pillar", 1.3, H, 1.3, x, H / 2, z, pillar, M.Concrete, true)
		end
	end
	box(c, "FloorBand", W + 0.8, 0.5, D + 0.8, 0, 6.4, zc, pillar, M.Concrete, false)
	box(c, "FloorBand", W + 0.8, 0.5, D + 0.8, 0, 12.8, zc, pillar, M.Concrete, false)

	-- stepped roof, then a spire with a flag
	local y = H
	for i = 1, 5 do
		local s = W + 1.8 - (i - 1) * 2.2
		box(c, "RoofStep", s, 1.0, s, 0, y + 0.5, zc, roofColor, M.Slate, true)
		y = y + 1.0
	end
	box(c, "Spire", 0.8, 4.5, 0.8, 0, y + 2.25, zc, DARK, M.Metal, false)
	box(c, "Flag", 3.2, 1.8, 0.12, 2.0, y + 3.6, zc, flagColor, M.Fabric, false)

	door(c, 0, 0, front, rgb(96, 64, 44), TRIM)
	box(c, "DoorStep", 4.6, 0.4, 1.8, 0, 0.2, front - 1.1, STONE, M.Concrete, true)
	for _, x in ipairs({ -3.2, 3.2 }) do
		windowFront(c, x, 3.8, 1.6, 3.0, front, TRIM)
		windowFront(c, x, 9.7, 1.8, 3.2, front, TRIM)
		windowFront(c, x, 15.9, 1.8, 3.2, front, TRIM)
	end
	windowFront(c, 0, 9.7, 1.8, 3.2, front, TRIM)
	windowFront(c, 0, 15.6, 2.2, 4.4, front, TRIM)
	for _, side in ipairs({ 1, -1 }) do
		windowSide(c, side, W / 2, 3.8, zc, 2.0, 3.0)
		windowSide(c, side, W / 2, 9.7, zc, 2.0, 3.2)
		windowSide(c, side, W / 2, 15.9, zc, 2.0, 3.2)
	end

	-- balcony in front of the top floor
	box(c, "Balcony", 6, 0.4, 2.6, 0, 13.0, front - 1.3, pillar, M.Concrete, true)
	box(c, "BalconyRail", 6, 0.15, 0.15, 0, 14.1, front - 2.5, DARK, M.Metal, false)
	for _, x in ipairs({ -2.9, 2.9 }) do
		box(c, "BalconyPost", 0.15, 1.1, 0.15, x, 13.55, front - 2.5, DARK, M.Metal, false)
	end

	path(c, 0, front - 1.8, 2.6)
	flowerBed(c, -4.2, front - 1.3, 3.2, 10)
	flowerBed(c, 4.2, front - 1.3, 3.2, 20)
	bush(c, -7.5, front - 0.8, 2.2, 3)
	bush(c, 7.5, front - 0.8, 2.2, 4)
	tree(c, -14, 12, 1.2, 5)
	tree(c, 14, 14, 1.0, 6)
end

local function villa(c)
	local W, D, H, zc = 20, 14, 6.5, 4
	local front = zc - D / 2
	local wall = Util.pick({ rgb(250, 250, 246), rgb(252, 240, 226) }, c.seed, 1)
	local accent = Util.pick({ rgb(36, 160, 186), rgb(232, 108, 88), rgb(60, 120, 200) }, c.seed, 2)

	box(c, "Foundation", W + 0.7, 0.9, D + 0.7, 0, 0.45, zc, rgb(220, 214, 200), M.Concrete, true)
	box(c, "Walls", W, H, D, 0, H / 2, zc, wall, M.SmoothPlastic, true)
	box(c, "Roof", W + 1.6, 0.6, D + 1.6, 0, H + 0.3, zc, accent, M.SmoothPlastic, true)
	Util.part(c.model, {
		name = "RoofRail",
		size = V3(W - 1, 1.1, 0.2),
		cframe = c.root * CF(0, H + 1.15, front - 0.5),
		color = rgb(190, 225, 235),
		material = M.Glass,
		transparency = 0.5,
	})
	box(c, "RoofHut", 5, 2.8, 4, -6, H + 2.0, zc + 3, wall, M.SmoothPlastic, true)
	box(c, "RoofHutTop", 5.8, 0.4, 4.8, -6, H + 3.6, zc + 3, accent, M.SmoothPlastic, false)

	door(c, 0, 0, front, accent, TRIM)
	for _, x in ipairs({ -6, 6 }) do
		windowFront(c, x, 3.6, 3.2, 3.8, front, TRIM)
		box(c, "Shutter", 0.9, 3.8, 0.3, x - 2.5, 3.6, front - 0.15, accent, M.Wood, false)
		box(c, "Shutter", 0.9, 3.8, 0.3, x + 2.5, 3.6, front - 0.15, accent, M.Wood, false)
	end
	for _, side in ipairs({ 1, -1 }) do
		windowSide(c, side, W / 2, 3.6, zc - 3, 2.6, 3.2)
		windowSide(c, side, W / 2, 3.6, zc + 3, 2.6, 3.2)
	end

	-- pool behind the house and a palm tree
	box(c, "PoolRim", 11, 0.3, 7, -4, 0.15, 15.3, rgb(235, 232, 225), M.Concrete, false)
	box(c, "PoolWater", 9.6, 0.2, 5.6, -4, 0.4, 15.3, rgb(70, 190, 220), M.SmoothPlastic, false)
	local px, pz = 13.5, 14
	cylinder(c, "PalmTrunk", 0.9, 9, px, 4.5, pz, rgb(140, 104, 72), M.Wood, true)
	for i = 1, 6 do
		local angle = math.rad(i * 60 + Util.rand(c.seed, 9, 60))
		slab(c, "PalmLeaf", V3(px, 9.1, pz), V3(px + math.cos(angle) * 5.2, 7.4, pz + math.sin(angle) * 5.2), 1.8, 0.15, Util.pick(GREENS, c.seed, i), M.Grass, false)
	end

	path(c, 0, front, 2.6)
	flowerBed(c, -6, front - 1.6, 4.4, 10)
	flowerBed(c, 6, front - 1.6, 4.4, 20)
	bush(c, -9.5, front - 1.0, 2.2, 3)
	bush(c, 9.5, front - 1.0, 2.2, 4)
	tree(c, -15, 14, 1.0, 5)
end

-- Style 7: Designer stone & wood two-story villa with turquoise plunge pool, pergola deck and metallic sports car.
local function luxuryVilla(c)
	local stoneWall = Util.pick({ rgb(238, 231, 218), rgb(228, 224, 214), rgb(242, 236, 226) }, c.seed, 1)
	local cedar = Util.pick({ rgb(146, 94, 54), rgb(126, 80, 48), rgb(158, 106, 62) }, c.seed, 2)
	local carPaint = Util.pick({ rgb(206, 214, 226), rgb(34, 88, 172), rgb(186, 38, 48) }, c.seed, 3)
	local front = -3.0

	-- Ground floor designer stone & wood volume
	boxOpt(c, "Foundation", 20.8, 0.7, 12.8, -1.0, 0.35, 3.0, rgb(196, 190, 178), M.Concrete, true)
	boxOpt(c, "Walls", 13.0, 7.2, 12.0, -4.5, 3.6, 3.0, stoneWall, M.Limestone, true)
	boxOpt(c, "WoodWing", 7.0, 7.2, 11.4, 5.5, 3.6, 3.3, cedar, M.WoodPlanks, true)
	boxOpt(c, "LowerRoof", 21.4, 0.6, 13.4, -1.0, 7.5, 3.0, DARK, M.Metal, true, { reflectance = 0.15 })

	-- Second story offset architectural volume + balcony glass rail
	boxOpt(c, "UpperWalls", 14.6, 6.2, 10.0, -3.5, 10.9, 4.0, stoneWall, M.Limestone, true)
	boxOpt(c, "UpperAccent", 5.2, 6.2, 10.0, -8.2, 10.9, 4.0, cedar, M.WoodPlanks, true)
	boxOpt(c, "UpperRoof", 16.4, 0.6, 11.8, -3.5, 14.3, 3.8, DARK, M.Metal, true, { reflectance = 0.15 })
	boxOpt(c, "GlassRail", 14.4, 1.2, 0.16, -3.5, 8.4, -3.3, rgb(185, 224, 236), M.Glass, false, { shadow = false, transparency = 0.45, reflectance = 0.25 })

	-- Rooftop pergola lounge deck over the cedar wing
	boxOpt(c, "PergolaDeck", 5.4, 0.24, 11.0, 6.8, 7.92, 3.0, cedar, M.WoodPlanks, false, { shadow = false })
	for _, px in ipairs({ 4.4, 9.2 }) do
		for _, pz in ipairs({ -2.2, 8.2 }) do
			boxOpt(c, "PergolaPost", 0.36, 4.7, 0.36, px, 10.35, pz, DARK, M.Metal, false, { shadow = false })
		end
		boxOpt(c, "PergolaBeam", 0.36, 0.36, 10.8, px, 12.75, 3.0, DARK, M.Metal, false, { shadow = false })
	end
	for i = 0, 5 do
		boxOpt(c, "PergolaSlat", 5.4, 0.20, 0.34, 6.8, 12.95, -2.0 + i * 2.0, cedar, M.Wood, false, { shadow = false })
	end

	-- Entry door, floor-to-ceiling windows and warm sconces
	doubleDoor(c, -1.0, 0, front, cedar, DARK, M.Metal)
	framedWindowFront(c, -7.2, 3.9, 4.2, 4.6, front, DARK, M.Metal, 0.15)
	framedWindowFront(c, 5.5, 3.9, 4.4, 4.4, -2.4, DARK, M.Metal, 0.15)
	framedWindowFront(c, -6.8, 10.9, 4.4, 3.8, -1.0, DARK, M.Metal, 0.15)
	framedWindowFront(c, 0.2, 10.9, 4.8, 3.8, -1.0, DARK, M.Metal, 0.15)
	glowWindow(c, 0.34, 4.2, 4.6, -11.16, 3.9, 3.0)
	glowWindow(c, 0.34, 3.6, 4.6, -10.96, 10.9, 4.0)
	glowWindow(c, 0.34, 4.2, 4.4, 9.16, 3.9, 3.3)
	framedWindowBack(c, -4.5, 3.9, 6.4, 4.6, 9.0, DARK, M.Metal, 0.15)
	for _, sx in ipairs({ -3.9, 1.9 }) do
		lampStrip(c, "WallSconce", 0.32, 1.1, 0.26, sx, 4.2, front - 0.18)
	end

	-- Backyard turquoise plunge pool and sun terrace
	boxOpt(c, "PoolPatio", 18.4, 0.24, 8.2, -1.2, 0.12, 14.5, rgb(228, 222, 210), M.Concrete, false, { shadow = false })
	boxOpt(c, "PoolRim", 11.4, 0.36, 6.0, -2.4, 0.18, 14.5, rgb(242, 238, 230), M.Limestone, false, { shadow = false })
	boxOpt(c, "PoolWater", 10.2, 0.22, 4.8, -2.4, 0.42, 14.5, POOL_WATER, M.SmoothPlastic, false, { shadow = false, reflectance = 0.28 })
	lounger(c, 5.2, 12.8, cedar, M.Wood)
	lounger(c, 5.2, 16.2, cedar, M.Wood)

	-- Path, driveway and metallic sports coupe parked in front
	luxuryPath(c, -1.0, front - 0.2, 3.2, rgb(210, 206, 196), M.Concrete)
	driveway(c, 15.0, -3.2, 5.4, rgb(172, 174, 178), M.Concrete, DARK)
	luxuryCar(c, 15.0, -10.5, "coupe", carPaint, DARK, BRIGHT_GOLD)

	-- Landscaping (keeping NpcSpot at -7.5, -12.5 clear)
	boxOpt(c, "Hedge", 4.4, 1.5, 1.4, -14.0, 0.75, -3.6, Util.pick(GREENS, c.seed, 4), M.Grass, false, { shadow = false })
	flowerBed(c, -7.2, front - 1.4, 4.2, 10)
	tree(c, -15.2, 14.2, 0.95, 5)
	tree(c, 14.8, 14.2, 0.9, 6)
end

-- Style 8: Modern chrome-and-glass residence with cantilevered deck, reflection pool, glowing neon accent trim and metallic convertible.
local function glassPenthouse(c)
	local neonAccent = Util.pick({ CYAN_NEON, rgb(100, 245, 220), rgb(255, 210, 110) }, c.seed, 1)
	local carPaint = Util.pick({ rgb(224, 230, 238), rgb(38, 116, 204), rgb(52, 58, 72) }, c.seed, 2)
	local front = -2.5

	-- Sleek obsidian base and chrome-framed ground level
	boxOpt(c, "Foundation", 18.6, 0.6, 12.6, -2.0, 0.3, 3.5, CARBON, M.Concrete, true)
	boxOpt(c, "Walls", 18.0, 7.2, 12.0, -2.0, 3.9, 3.5, rgb(242, 244, 248), M.SmoothPlastic, true)
	for _, cx in ipairs({ -10.9, -5.2, 1.2, 6.9 }) do
		boxOpt(c, "ChromePillar", 0.55, 7.2, 0.55, cx, 3.9, front - 0.15, CHROME, M.Metal, true, { reflectance = 0.5 })
	end

	-- Dramatic cantilevered deck overhanging front & left + glowing neon accent trim
	boxOpt(c, "CantileverDeck", 21.0, 0.7, 14.6, -3.4, 7.85, 1.6, rgb(246, 248, 252), M.SmoothPlastic, true)
	boxOpt(c, "NeonTrimFront", 20.6, 0.18, 0.22, -3.4, 7.42, -5.62, neonAccent, M.Neon, false, { shadow = false })
	boxOpt(c, "NeonTrimLeft", 0.22, 0.18, 14.2, -13.82, 7.42, 1.6, neonAccent, M.Neon, false, { shadow = false })

	-- Upper chrome-and-glass penthouse pavilion + sky terrace glass balustrade
	boxOpt(c, "UpperWalls", 15.6, 6.4, 10.4, -2.4, 11.4, 3.0, rgb(42, 46, 56), M.SmoothPlastic, true)
	for _, cx in ipairs({ -10.1, -2.4, 5.3 }) do
		boxOpt(c, "ChromeColumn", 0.5, 6.4, 0.5, cx, 11.4, -2.1, CHROME, M.Metal, false, { shadow = false, reflectance = 0.55 })
	end
	boxOpt(c, "UpperRoof", 18.8, 0.65, 13.0, -2.8, 14.92, 2.2, rgb(246, 248, 252), M.SmoothPlastic, true)
	boxOpt(c, "RoofNeonTrim", 18.4, 0.18, 0.22, -2.8, 14.54, -4.22, neonAccent, M.Neon, false, { shadow = false })
	boxOpt(c, "RoofCrown", 8.6, 2.4, 6.0, -2.4, 16.45, 3.4, CHROME, M.Metal, true, { reflectance = 0.45 })
	glowWindow(c, 7.2, 1.5, 0.34, -2.4, 16.45, 0.35)

	-- Cantilevered sky deck glass railings + chrome handrail
	boxOpt(c, "GlassRailFront", 20.4, 1.2, 0.16, -3.4, 8.8, -5.55, rgb(186, 228, 244), M.Glass, false, { shadow = false, transparency = 0.45, reflectance = 0.3 })
	boxOpt(c, "ChromeRailFront", 20.5, 0.14, 0.22, -3.4, 9.44, -5.55, CHROME, M.Metal, false, { shadow = false, reflectance = 0.6 })
	boxOpt(c, "GlassRailLeft", 0.16, 1.2, 14.0, -13.75, 8.8, 1.6, rgb(186, 228, 244), M.Glass, false, { shadow = false, transparency = 0.45, reflectance = 0.3 })

	-- Panoramic glass walls (tagged WINDOW_TAG) + chrome-framed glass entry door
	doubleDoor(c, -2.0, 0.6, front, rgb(48, 62, 78), CHROME, M.Metal)
	framedWindowFront(c, -7.8, 4.1, 4.6, 5.0, front, CHROME, M.Metal, 0.5)
	framedWindowFront(c, 3.8, 4.1, 4.6, 5.0, front, CHROME, M.Metal, 0.5)
	framedWindowFront(c, -6.2, 11.4, 6.2, 4.8, -2.2, CHROME, M.Metal, 0.5)
	framedWindowFront(c, 1.4, 11.4, 6.2, 4.8, -2.2, CHROME, M.Metal, 0.5)
	glowWindow(c, 0.34, 4.8, 7.2, -11.16, 4.1, 3.5)
	glowWindow(c, 0.34, 4.8, 7.2, 7.16, 4.1, 3.5)
	glowWindow(c, 0.34, 4.6, 6.8, -10.36, 11.4, 3.0)
	glowWindow(c, 0.34, 4.6, 6.8, 5.56, 11.4, 3.0)
	framedWindowBack(c, -2.0, 4.1, 10.6, 5.0, 9.5, CHROME, M.Metal, 0.5)

	-- Architectural reflection pool under the left cantilever (clear of NpcSpot at -7.5, -12.5)
	boxOpt(c, "ReflectionBasin", 8.2, 0.32, 6.4, -12.2, 0.16, -5.0, CARBON, M.Concrete, false, { shadow = false })
	boxOpt(c, "ReflectionWater", 7.4, 0.22, 5.6, -12.2, 0.38, -5.0, rgb(58, 186, 232), M.Glass, false, { shadow = false, reflectance = 0.5 })
	-- Rear infinity water patio
	boxOpt(c, "RearDeck", 17.6, 0.24, 7.2, -2.0, 0.12, 14.4, rgb(64, 68, 78), M.Slate, false, { shadow = false })
	boxOpt(c, "RearPool", 12.2, 0.22, 4.4, -2.0, 0.34, 14.8, POOL_WATER, M.SmoothPlastic, false, { shadow = false, reflectance = 0.35 })

	-- Modern chrome bollard lamps & soffit lights (tagged LAMP_TAG)
	for _, bx in ipairs({ -4.2, 0.2 }) do
		boxOpt(c, "BollardPost", 0.34, 1.8, 0.34, bx, 0.9, -11.5, CHROME, M.Metal, false, { shadow = false, reflectance = 0.5 })
		lampOrb(c, "BollardLight", 0.62, bx, 2.0, -11.5)
		lampOrb(c, "SoffitLight", 0.55, bx, 7.25, -4.4)
	end

	-- Path, driveway and metallic convertible parked out front
	luxuryPath(c, -2.0, front - 0.3, 3.4, rgb(216, 220, 228), M.Concrete)
	driveway(c, 15.0, -3.2, 5.4, rgb(56, 60, 70), M.Slate, CHROME)
	luxuryCar(c, 15.0, -10.5, "convertible", carPaint, CHROME, rgb(235, 62, 72))

	-- Minimalist architectural landscaping
	tree(c, -15.5, 14.5, 0.9, 5)
	tree(c, 14.8, 14.5, 0.9, 6)
end

-- Style 9: Grand marble & gold estate with columns, domed roof, gold finial, courtyard fountain and glossy metallic supercar.
local function royalPalace(c)
	local domeColor = Util.pick({ rgb(238, 226, 196), rgb(62, 92, 138), rgb(216, 182, 98) }, c.seed, 1)
	local carPaint = Util.pick({ rgb(28, 74, 168), rgb(178, 32, 46), rgb(208, 214, 224) }, c.seed, 2)
	local front = -1.5

	-- Marble plinth and sweeping front steps
	boxOpt(c, "Foundation", 23.0, 1.0, 14.2, -1.0, 0.5, 4.0, WARM_MARBLE, M.Marble, true)
	boxOpt(c, "EntryStep1", 7.6, 0.65, 1.5, -1.0, 0.325, -3.8, MARBLE, M.Marble, true, { shadow = false })
	boxOpt(c, "EntryStep2", 8.4, 0.32, 1.4, -1.0, 0.16, -5.0, MARBLE, M.Marble, true, { shadow = false })

	-- Central two-story marble palace + symmetric side wings
	boxOpt(c, "Walls", 13.6, 13.0, 11.8, -1.0, 7.5, 4.4, MARBLE, M.Marble, true, { reflectance = 0.08 })
	for _, wx in ipairs({ -9.8, 7.8 }) do
		boxOpt(c, "PalaceWing", 4.8, 10.4, 10.2, wx, 6.2, 4.6, MARBLE, M.Marble, true, { reflectance = 0.08 })
		boxOpt(c, "WingCornice", 5.4, 0.45, 10.8, wx, 11.55, 4.6, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.42 })
	end
	boxOpt(c, "FloorBand", 23.2, 0.42, 12.2, -1.0, 7.3, 4.4, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.4 })
	boxOpt(c, "MainCornice", 14.6, 0.55, 12.8, -1.0, 14.2, 4.4, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.42 })

	-- Columned marble portico with gold capitals and stepped marble pediment
	for _, cx in ipairs({ -5.6, -2.5, 0.5, 3.6 }) do
		boxOpt(c, "ColumnBase", 1.7, 0.6, 1.7, cx, 1.3, -2.4, WARM_MARBLE, M.Marble, false, { shadow = false })
		cylOpt(c, "Column", 1.25, 12.0, cx, 7.6, -2.4, MARBLE, M.Marble, true)
		boxOpt(c, "ColumnCapital", 1.75, 0.55, 1.75, cx, 13.75, -2.4, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.45 })
	end
	boxOpt(c, "PorticoHeader", 11.4, 0.8, 3.2, -1.0, 14.3, -1.8, MARBLE, M.Marble, true)
	boxOpt(c, "Pediment1", 9.6, 0.9, 2.6, -1.0, 15.15, -1.8, MARBLE, M.Marble, false, { shadow = false })
	boxOpt(c, "Pediment2", 6.2, 0.9, 2.2, -1.0, 16.05, -1.8, MARBLE, M.Marble, false, { shadow = false })
	boxOpt(c, "PedimentGold", 3.0, 0.6, 1.8, -1.0, 16.75, -1.8, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.45 })

	-- Domed roof, gold cupola lantern and gold finial spire
	cylOpt(c, "DomeDrum", 9.2, 2.8, -1.0, 15.6, 4.4, MARBLE, M.Marble, true)
	cylOpt(c, "DomeRing", 9.6, 0.45, -1.0, 17.1, 4.4, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.45 })
	boxOpt(c, "Dome", 9.0, 9.0, 9.0, -1.0, 17.4, 4.4, domeColor, M.Marble, false, { shape = Enum.PartType.Ball, shadow = false, reflectance = 0.14 })
	cylOpt(c, "Cupola", 2.3, 1.6, -1.0, 22.3, 4.4, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.48 })
	cylOpt(c, "GoldFinial", 0.38, 2.8, -1.0, 24.4, 4.4, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.55 })
	boxOpt(c, "FinialOrb", 1.1, 1.1, 1.1, -1.0, 26.0, 4.4, BRIGHT_GOLD, M.Metal, false, { shape = Enum.PartType.Ball, shadow = false, reflectance = 0.55 })

	-- Palace double doors and gold-framed tall windows
	doubleDoor(c, -1.0, 1.0, front, rgb(74, 46, 34), BRIGHT_GOLD, M.Metal)
	for _, x in ipairs({ -4.8, 2.8 }) do
		framedWindowFront(c, x, 4.3, 2.4, 4.0, front, BRIGHT_GOLD, M.Metal, 0.4)
		framedWindowFront(c, x, 10.6, 2.4, 4.2, front, BRIGHT_GOLD, M.Metal, 0.4)
	end
	framedWindowFront(c, -1.0, 10.6, 3.0, 4.4, front, BRIGHT_GOLD, M.Metal, 0.4)
	for _, wx in ipairs({ -9.8, 7.8 }) do
		framedWindowFront(c, wx, 4.3, 2.4, 3.8, -0.5, BRIGHT_GOLD, M.Metal, 0.4)
		framedWindowFront(c, wx, 9.5, 2.4, 3.0, -0.5, BRIGHT_GOLD, M.Metal, 0.4)
	end
	for _, side in ipairs({ -1, 1 }) do
		local sx = (side == -1) and -12.36 or 10.36
		glowWindow(c, 0.34, 3.8, 2.8, sx, 4.3, 4.6)
		glowWindow(c, 0.34, 3.2, 2.8, sx, 9.5, 4.6)
	end

	-- Courtyard marble plaza and tiered courtyard fountain (clear of NpcSpot and NameSign)
	boxOpt(c, "Courtyard", 8.8, 0.14, 11.0, -1.0, 0.07, -10.8, MARBLE, M.Marble, false, { shadow = false })
	cylOpt(c, "FountainBasin", 5.2, 0.85, -1.0, 0.425, -11.2, MARBLE, M.Marble, true, { shadow = false })
	cylOpt(c, "FountainWater", 4.5, 0.24, -1.0, 0.82, -11.2, POOL_WATER, M.SmoothPlastic, false, { shadow = false, reflectance = 0.32 })
	cylOpt(c, "FountainStem", 1.1, 2.1, -1.0, 1.55, -11.2, MARBLE, M.Marble, false, { shadow = false })
	cylOpt(c, "FountainTier", 2.4, 0.36, -1.0, 2.55, -11.2, MARBLE, M.Marble, false, { shadow = false })
	boxOpt(c, "FountainOrb", 0.85, 0.85, 0.85, -1.0, 3.15, -11.2, BRIGHT_GOLD, M.Metal, false, { shape = Enum.PartType.Ball, shadow = false, reflectance = 0.5 })

	-- Front marble walk, golden entrance pillars with glowing orbs, marble driveway and metallic supercar
	luxuryPath(c, -1.0, -15.8, 3.6, MARBLE, M.Marble)
	for _, gx in ipairs({ -3.9, 1.9 }) do
		boxOpt(c, "GatePillar", 1.2, 4.6, 1.2, gx, 2.3, -18.5, MARBLE, M.Marble, true, { shadow = false })
		boxOpt(c, "GateCap", 1.45, 0.32, 1.45, gx, 4.72, -18.5, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.45 })
		lampOrb(c, "GateLight", 0.92, gx, 5.35, -18.5)
	end
	driveway(c, 15.0, -3.2, 5.4, MARBLE, M.Marble, BRIGHT_GOLD)
	luxuryCar(c, 15.0, -10.5, "supercar", carPaint, CARBON, BRIGHT_GOLD)

	-- Sculpted estate cypress trees
	cypressTree(c, -15.5, 5.0, 8.2, 3)
	cypressTree(c, -15.5, 14.5, 8.8, 4)
	cypressTree(c, 14.8, 5.0, 8.0, 5)
	cypressTree(c, 14.8, 14.5, 8.6, 6)
end

-- Bespoke signature estate: grand marble & gold palace, infinity pool and metallic Lamborghini-style supercar.
local function signaturePalace(c)
	local front = -2.2

	-- Monumental marble terrace plinth and sweeping grand entry stairs
	boxOpt(c, "Foundation", 24.4, 1.2, 13.0, -1.0, 0.6, 3.1, MARBLE, M.Marble, true, { reflectance = 0.1 })
	boxOpt(c, "GrandStep1", 7.8, 0.8, 1.3, -1.0, 0.4, -3.9, MARBLE, M.Marble, true, { shadow = false })
	boxOpt(c, "GrandStep2", 8.8, 0.4, 1.3, -1.0, 0.2, -5.0, MARBLE, M.Marble, true, { shadow = false })
	for _, bx in ipairs({ -5.1, 3.1 }) do
		boxOpt(c, "StairBalustrade", 0.55, 1.5, 2.6, bx, 0.95, -4.4, MARBLE, M.Marble, false, { shadow = false })
		lampOrb(c, "StairOrb", 0.72, bx, 1.98, -5.4)
	end

	-- Central double-height grand marble palace hall + twin symmetric palace wings
	boxOpt(c, "Walls", 13.6, 14.2, 11.4, -1.0, 8.3, 3.5, MARBLE, M.Marble, true, { reflectance = 0.12 })
	for _, wx in ipairs({ -10.0, 8.0 }) do
		boxOpt(c, "PalaceWing", 5.6, 11.4, 10.0, wx, 6.9, 3.8, MARBLE, M.Marble, true, { reflectance = 0.12 })
		boxOpt(c, "WingGoldBand", 6.0, 0.36, 10.4, wx, 7.2, 3.8, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.48 })
		boxOpt(c, "WingCornice", 6.2, 0.48, 10.6, wx, 12.8, 3.8, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.48 })
		boxOpt(c, "WingGlassRail", 5.2, 1.1, 0.16, wx, 13.55, -1.2, rgb(206, 232, 244), M.Glass, false, { shadow = false, transparency = 0.42, reflectance = 0.3 })
		boxOpt(c, "WingGoldRail", 5.4, 0.16, 0.22, wx, 14.15, -1.2, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.5 })
	end
	boxOpt(c, "GrandFloorBand", 14.2, 0.44, 12.0, -1.0, 8.2, 3.5, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.48 })
	boxOpt(c, "GrandCornice", 14.8, 0.6, 12.4, -1.0, 15.65, 3.5, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.5 })

	-- 6 grand marble columns with gleaming brushed-gold bases and capitals
	for _, cx in ipairs({ -11.6, -5.8, -2.6, 0.6, 3.8, 9.6 }) do
		local colH = (cx < -7 or cx > 7) and 10.4 or 13.0
		local colZ = (cx < -7 or cx > 7) and -1.8 or -2.9
		boxOpt(c, "ColumnBase", 1.7, 0.55, 1.7, cx, 1.48, colZ, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.45 })
		cylOpt(c, "Column", 1.25, colH, cx, 1.75 + colH / 2, colZ, MARBLE, M.Marble, true)
		boxOpt(c, "ColumnCapital", 1.8, 0.55, 1.8, cx, 1.95 + colH, colZ, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.48 })
	end

	-- Grand portico architrave and brushed-gold stepped pediment
	boxOpt(c, "PorticoRoof", 12.2, 0.85, 3.6, -1.0, 15.6, -2.1, MARBLE, M.Marble, true)
	boxOpt(c, "Pediment1", 10.4, 0.9, 2.8, -1.0, 16.45, -2.1, MARBLE, M.Marble, false, { shadow = false })
	boxOpt(c, "Pediment2", 6.8, 0.9, 2.4, -1.0, 17.35, -2.1, MARBLE, M.Marble, false, { shadow = false })
	boxOpt(c, "PedimentCrown", 3.4, 0.65, 2.0, -1.0, 18.08, -2.1, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.52 })

	-- Ornate marble & gold grand dome with clerestory window, cupola and towering gold spire
	cylOpt(c, "DomeDrum", 9.8, 3.4, -1.0, 17.4, 3.5, MARBLE, M.Marble, true)
	cylOpt(c, "DomeGoldRing", 10.2, 0.48, -1.0, 19.2, 3.5, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.5 })
	glowWindow(c, 3.2, 1.8, 0.6, -1.0, 17.4, -1.30)
	boxOpt(c, "GrandDome", 9.6, 9.6, 9.6, -1.0, 19.6, 3.5, MARBLE, M.Marble, false, { shape = Enum.PartType.Ball, shadow = false, reflectance = 0.16 })
	cylOpt(c, "DomeCupola", 2.6, 1.8, -1.0, 24.8, 3.5, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.52 })
	cylOpt(c, "GoldSpire", 0.42, 3.0, -1.0, 27.1, 3.5, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.58 })
	boxOpt(c, "CrownOrb", 1.2, 1.2, 1.2, -1.0, 28.9, 3.5, BRIGHT_GOLD, M.Metal, false, { shape = Enum.PartType.Ball, shadow = false, reflectance = 0.58 })

	-- Grand double gold-inlaid doors and warm panoramic palace windows
	doubleDoor(c, -1.0, 1.2, front, rgb(42, 30, 28), BRIGHT_GOLD, M.Metal)
	for _, x in ipairs({ -4.8, 2.8 }) do
		framedWindowFront(c, x, 4.8, 2.6, 4.4, front, BRIGHT_GOLD, M.Metal, 0.48)
		framedWindowFront(c, x, 11.8, 2.6, 4.6, front, BRIGHT_GOLD, M.Metal, 0.48)
	end
	framedWindowFront(c, -1.0, 11.8, 3.4, 5.0, front, BRIGHT_GOLD, M.Metal, 0.48)
	for _, wx in ipairs({ -10.0, 8.0 }) do
		framedWindowFront(c, wx, 4.6, 2.8, 4.2, -1.2, BRIGHT_GOLD, M.Metal, 0.48)
		framedWindowFront(c, wx, 10.1, 2.8, 3.4, -1.2, BRIGHT_GOLD, M.Metal, 0.48)
	end
	for _, side in ipairs({ -1, 1 }) do
		local sx = (side == -1) and -12.96 or 10.96
		glowWindow(c, 0.34, 4.2, 3.2, sx, 4.6, 3.8)
		glowWindow(c, 0.34, 3.4, 3.2, sx, 10.1, 3.8)
	end
	framedWindowBack(c, -1.0, 4.8, 7.6, 4.8, 9.2, BRIGHT_GOLD, M.Metal, 0.48)
	framedWindowBack(c, -1.0, 11.8, 7.6, 4.4, 9.2, BRIGHT_GOLD, M.Metal, 0.48)

	-- Glowing turquoise backyard infinity pool & white marble sun deck
	boxOpt(c, "PoolTerrace", 24.4, 0.24, 8.4, -1.0, 0.12, 14.6, MARBLE, M.Marble, false, { shadow = false, reflectance = 0.08 })
	boxOpt(c, "InfinityRim", 15.8, 0.42, 6.8, -2.4, 0.21, 14.8, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.45 })
	boxOpt(c, "InfinityWater", 15.0, 0.28, 6.0, -2.4, 0.46, 14.8, POOL_WATER, M.SmoothPlastic, false, { shadow = false, reflectance = 0.35 })
	boxOpt(c, "InfinityGlow", 14.8, 0.12, 0.18, -2.4, 0.56, 17.82, CYAN_NEON, M.Neon, false, { shadow = false })
	lounger(c, 8.2, 12.8, BRIGHT_GOLD, M.Metal)
	lounger(c, 8.2, 16.6, BRIGHT_GOLD, M.Metal)

	-- Polished marble-and-gold arrival court, open golden entrance gates and topiaries
	boxOpt(c, "ArrivalCourt", 7.6, 0.12, 14.4, -1.0, 0.06, -12.55, MARBLE, M.Marble, false, { shadow = false, reflectance = 0.08 })
	for _, ix in ipairs({ -4.6, 2.6 }) do
		boxOpt(c, "CourtGoldTrim", 0.22, 0.15, 14.4, ix, 0.075, -12.55, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.45 })
	end
	for _, gx in ipairs({ -4.2, 2.2 }) do
		boxOpt(c, "GatePillar", 1.3, 5.0, 1.3, gx, 2.5, -18.5, MARBLE, M.Marble, true, { shadow = false })
		boxOpt(c, "GateGoldTrim", 1.5, 0.34, 1.5, gx, 5.1, -18.5, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.5 })
		lampOrb(c, "GateOrb", 0.96, gx, 5.75, -18.5)
	end
	angledBox(c, "GateWingLeft", 1.8, 3.2, 0.18, -3.1, 1.9, -17.7, 0, -28, 0, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.5 })
	angledBox(c, "GateWingRight", 1.8, 3.2, 0.18, 1.1, 1.9, -17.7, 0, 28, 0, BRIGHT_GOLD, M.Metal, false, { shadow = false, reflectance = 0.5 })

	-- Facade architectural uplights (tagged LAMP_TAG)
	for _, lx in ipairs({ -5.8, 3.8 }) do
		lampOrb(c, "FacadeLight", 0.65, lx, 1.65, -3.5)
	end

	-- Polished marble-and-gold driveway + bespoke metallic Lamborghini-style supercar
	driveway(c, 15.0, -3.2, 5.4, MARBLE, M.Marble, BRIGHT_GOLD)
	luxuryCar(c, 15.0, -10.5, "lamborghini", BRIGHT_GOLD, CARBON, rgb(255, 214, 38))

	-- Manicured cypress trees & topiary urns (keeping NpcSpot at -7.5, -12.5 clear)
	cypressTree(c, -15.8, 3.8, 8.6, 3)
	cypressTree(c, -15.8, 14.5, 9.2, 4)
	cypressTree(c, 15.0, 3.8, 8.4, 5)
	cypressTree(c, 15.0, 14.5, 9.0, 6)
end

local STYLES = { cottage, modern, townhouse, farmhouse, tower, villa, luxuryVilla, glassPenthouse, royalPalace }

----------------------------------------------------------------------
-- public functions
----------------------------------------------------------------------
-- Only the Instagram name is stored on the house, because every player's device can see these attributes.
-- (The Roblox username stays on the server.)
local function applyDetails(model, follower)
	model:SetAttribute("DisplayName", follower.display_name)
	model:SetAttribute("JoinedAt", follower.created_at or "")
	model:SetAttribute("JoinedText", Util.formatDate(follower.created_at))
end

local function populate(model, follower, plot)
	local c = { model = model, root = plot.root, seed = follower.id }
	Util.part(model, {
		name = "Anchor",
		size = V3(1, 0.2, 1),
		cframe = c.root * CF(0, 0.1, 0),
		transparency = 1,
		collide = false,
		query = false,
		shadow = false,
	})
	model.PrimaryPart = model:FindFirstChild("Anchor")

	local style = math.floor(math.clamp(tonumber(follower.house_style) or 1, 1, HouseBuilder.STYLE_COUNT))
	if HouseBuilder.isSignatureName(follower.display_name) then
		signaturePalace(c)
	else
		STYLES[style](c)
	end
	lamp(c, -17, -18)
	nameSign(c, tostring(Config.SignPrefix or "") .. follower.display_name)
	npcSpot(c)

	model:SetAttribute("IsFollowerHouse", true)
	model:SetAttribute("FollowerId", follower.id)
	model:SetAttribute("HouseStyle", style)
	model:SetAttribute("PlotNumber", plot.number)
	applyDetails(model, follower)
end

-- follower = one cleaned row from FollowerSync, plot = CityLayout.plotInfo(n).
-- Returns the finished Model (not parented yet). Throws an error if something goes wrong.
function HouseBuilder.build(follower, plot)
	local model = Instance.new("Model")
	model.Name = string.format("House_%d", plot.number)
	local ok, err = pcall(populate, model, follower, plot)
	if not ok then
		model:Destroy()
		error(err, 0)
	end
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end)
	Util.tag(model, HOUSE_TAG)
	return model
end

-- Changes the name on the sign (and the saved details) without rebuilding the house.
function HouseBuilder.updateDetails(model, follower)
	local board = model:FindFirstChild("NameSign")
	local gui = board and board:FindFirstChild("SignText")
	local label = gui and gui:FindFirstChild("Line1")
	if label then
		label.Text = tostring(Config.SignPrefix or "") .. follower.display_name
	end
	applyDetails(model, follower)
end

return HouseBuilder
