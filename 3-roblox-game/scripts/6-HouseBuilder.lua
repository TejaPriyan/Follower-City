--[[
FOLLOWER CITY  -  HouseBuilder
TYPE: ModuleScript      NAME: HouseBuilder      PARENT: Main (the Script inside ServerScriptService)

Builds one house, out of plain Parts, for one follower:
  6 styles, a door, windows that glow at night, a garden, a path, a street lamp and a name sign.
Every house also gets an invisible spot called "NpcSpot" where the follower's
character stands (the Characters script puts it there).

You never need to edit this one.
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)

local HouseBuilder = {}

HouseBuilder.STYLE_COUNT = 6
HouseBuilder.STYLE_NAMES = { "Cozy cottage", "Modern box", "Townhouse", "Farmhouse", "Tall tower", "Seaside villa" }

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
local GOLD = rgb(220, 180, 60)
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
-- the 6 house styles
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

local STYLES = { cottage, modern, townhouse, farmhouse, tower, villa }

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
	STYLES[style](c)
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
