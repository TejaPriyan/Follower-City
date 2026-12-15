--[[
FOLLOWER CITY  -  Districts
TYPE: ModuleScript      NAME: Districts      PARENT: Main (the Script inside ServerScriptService)

Milestone districts that open by themselves when enough followers have a house:
    100 followers  ->  Beach   (sand, sea, palm trees, a pier)
    500 followers  ->  Hill    (a hill you can climb, with lamps, a flag and a telescope on top)
   1000 followers  ->  Park    (fountain, pond, playground, benches)
They sit just outside the edge of the city. When the city grows, they move outward with it
(and carry any players who are standing in them). A signpost in the town square shows
which way each district is and whether it is open yet.

You never need to edit this one (change the numbers in Config).
]]

local Players = game:GetService("Players")

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)
local CityLayout = require(script.Parent.CityLayout)
local HouseBuilder = require(script.Parent.HouseBuilder)
local FollowerSync = require(script.Parent.FollowerSync)
local HouseInteraction = require(script.Parent.HouseInteraction)

local Districts = {}

local V3 = Vector3.new
local CF = CFrame.new
local rgb = Color3.fromRGB
local M = Enum.Material

-- colors
local SAND = rgb(238, 214, 160)
local WET_SAND = rgb(214, 188, 136)
local SEABED = rgb(214, 196, 150)
local SEA = rgb(58, 150, 210)
local WHITE = rgb(246, 246, 240)
local RED = rgb(214, 66, 66)
local WOOD = rgb(160, 114, 72)
local WOOD_DARK = rgb(110, 78, 52)
local DARK = rgb(44, 46, 52)
local STONE = rgb(190, 190, 184)
local STONE_DARK = rgb(132, 132, 136)
local TRUNK = rgb(112, 80, 56)
local PALM_TRUNK = rgb(150, 112, 78)
local PALM_LEAF_A = rgb(58, 150, 72)
local PALM_LEAF_B = rgb(84, 172, 84)
local COCONUT = rgb(96, 64, 40)
local GREENS = { rgb(70, 130, 70), rgb(86, 150, 76), rgb(58, 116, 84) }
local FLOWERS = { rgb(235, 90, 110), rgb(255, 200, 60), rgb(250, 250, 250), rgb(170, 110, 220), rgb(255, 150, 60) }
local UMBRELLAS = { rgb(222, 70, 70), rgb(250, 200, 60), rgb(60, 130, 220), rgb(245, 140, 50), rgb(70, 180, 140), rgb(200, 90, 200) }
local SIGN_GREEN = rgb(13, 92, 69)
local SIGN_GRAY = rgb(120, 124, 130)
local LAMP_DAY = rgb(226, 226, 212)
local WATER = rgb(70, 160, 210)
local SOIL = rgb(88, 62, 44)
local PATH_STONE = rgb(206, 200, 186)

local folder = nil -- Workspace.FollowerCity.Districts
local built = {} -- [name] = { model, anchor, half }
local signs = {} -- [name] = { board, tip, guis }
local firstRun = true
local failedBefore = {}

----------------------------------------------------------------------
-- building blocks. A district has its own little coordinate system:
--   x = across, y = up (0 = street level), d = how far OUTWARD from the edge of the city.
----------------------------------------------------------------------
local function at(x, y, d)
	return CF(x, y, -d)
end

local function box(c, name, sx, sy, sz, x, y, d, color, material, collide, yaw)
	return Util.part(c.model, {
		name = name,
		size = V3(sx, sy, sz),
		cframe = c.anchor * at(x, y, d) * CFrame.Angles(0, yaw or 0, 0),
		color = color,
		material = material,
		collide = collide,
	})
end

-- A cylinder standing upright (Roblox cylinders lie on their side, so we turn them).
local function cylinder(c, name, diameter, height, x, y, d, color, material, collide)
	return Util.part(c.model, {
		name = name,
		shape = Enum.PartType.Cylinder,
		size = V3(height, diameter, diameter),
		cframe = c.anchor * at(x, y, d) * CFrame.Angles(0, 0, math.rad(90)),
		color = color,
		material = material,
		collide = collide,
	})
end

local function ball(c, name, diameter, x, y, d, color, material)
	return Util.part(c.model, {
		name = name,
		shape = Enum.PartType.Ball,
		size = V3(diameter, diameter, diameter),
		cframe = c.anchor * at(x, y, d),
		color = color,
		material = material,
	})
end

-- A flat board that runs from one point to another (ramps, slides).
local function slab(c, name, x0, y0, d0, x1, y1, d1, width, thickness, color, material, collide)
	local a = c.anchor * V3(x0, y0, -d0)
	local b = c.anchor * V3(x1, y1, -d1)
	return Util.part(c.model, {
		name = name,
		size = V3(width, thickness, (b - a).Magnitude),
		cframe = CFrame.lookAt((a + b) / 2, b),
		color = color,
		material = material,
		collide = collide,
	})
end

local function tree(c, x, y, d, scale, salt)
	cylinder(c, "TreeTrunk", 1.1 * scale, 4.2 * scale, x, y + 2.1 * scale, d, TRUNK, M.Wood, true)
	ball(c, "TreeLeaves", 6 * scale, x, y + 6.4 * scale, d, Util.pick(GREENS, c.seed, salt), M.Grass)
end

-- A street lamp that glows at night. baseY = the height of the ground it stands on (0 = street level).
local function lamp(c, x, d, baseY)
	local y = baseY or 0
	cylinder(c, "LampPost", 0.5, 6, x, y + 3, d, DARK, M.Metal, false)
	local bulb = ball(c, "LampLight", 1.5, x, y + 6.4, d, LAMP_DAY, M.SmoothPlastic)
	HouseBuilder.registerLamp(bulb)
end

local function bench(c, x, d, yaw)
	box(c, "BenchSeat", 4.4, 0.35, 1.4, x, 1.35, d, WOOD, M.Wood, false, yaw)
	local back = c.anchor * at(x, 2.25, d) * CFrame.Angles(0, yaw, 0) * CF(0, 0, 0.62)
	Util.part(c.model, { name = "BenchBack", size = V3(4.4, 1.2, 0.25), cframe = back, color = WOOD, material = M.Wood, collide = false })
	for _, side in ipairs({ -1.8, 1.8 }) do
		local leg = c.anchor * at(x, 0.65, d) * CFrame.Angles(0, yaw, 0) * CF(side, 0, 0)
		Util.part(c.model, { name = "BenchLeg", size = V3(0.35, 1.3, 1.3), cframe = leg, color = DARK, material = M.Metal, collide = false })
	end
end

local function flowerBed(c, x, d, width, salt)
	box(c, "FlowerBed", width, 0.5, 3, x, 0.27, d, SOIL, M.SmoothPlastic, false)
	local count = math.max(3, math.floor(width / 1.1))
	for i = 1, count do
		local fx = x - width / 2 + (i - 0.5) * (width / count)
		local fd = d + ((i % 2 == 0) and 0.5 or -0.5)
		ball(c, "Flower", 0.8, fx, 0.9, fd, Util.pick(FLOWERS, c.seed, salt + i), M.SmoothPlastic)
	end
end

-- The big sign at the entrance of a district. It faces the city.
local function entranceSign(c, title, line, x, d)
	for _, dx in ipairs({ -6, 6 }) do
		box(c, "SignPost", 0.6, 5.6, 0.6, x + dx, 2.8, d, WOOD_DARK, M.Wood, false)
	end
	local board = Util.part(c.model, {
		name = "EntranceBoard",
		size = V3(15, 4.2, 0.5),
		cframe = c.anchor * at(x, 6.3, d) * CFrame.Angles(0, math.pi, 0),
		color = SIGN_GREEN,
		collide = false,
	})
	Util.signText(board, { { text = title, height = 0.5 }, { text = line, height = 0.24 } }, Enum.NormalId.Front, 1080, 300)
end

----------------------------------------------------------------------
-- BEACH
----------------------------------------------------------------------
local function palm(c, x, d, height, index)
	local lean = math.rad(4 + Util.rand(c.seed, index, 9))
	local yaw = math.rad(Util.rand(c.seed, index + 20, 360))
	local base = c.anchor * at(x, 0, d) * CFrame.Angles(0, yaw, 0)
	local tilt = CFrame.Angles(0, 0, lean)
	Util.part(c.model, {
		name = "PalmTrunk",
		shape = Enum.PartType.Cylinder,
		size = V3(height, 1.1, 1.1),
		cframe = base * tilt * CF(0, height / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = PALM_TRUNK,
		material = M.Wood,
		collide = true,
	})
	local crown = base * tilt * CF(0, height, 0)
	for i = 0, 5 do
		Util.part(c.model, {
			name = "PalmLeaf",
			size = V3(2.4, 0.15, 7.5),
			cframe = crown * CFrame.Angles(0, math.rad(60 * i), 0) * CFrame.Angles(math.rad(-24), 0, 0) * CF(0, 0, -3.6),
			color = (i % 2 == 0) and PALM_LEAF_A or PALM_LEAF_B,
			material = M.Grass,
			collide = false,
		})
	end
	for _, side in ipairs({ -0.5, 0.5 }) do
		Util.part(c.model, {
			name = "Coconut",
			shape = Enum.PartType.Ball,
			size = V3(0.9, 0.9, 0.9),
			cframe = crown * CF(side, -0.4, 0),
			color = COCONUT,
			material = M.Wood,
			collide = false,
		})
	end
end

local function umbrella(c, x, d, index)
	local color = UMBRELLAS[((index - 1) % #UMBRELLAS) + 1]
	cylinder(c, "UmbrellaPole", 0.3, 7, x, 3.5, d, WHITE, M.SmoothPlastic, false)
	cylinder(c, "UmbrellaTop", 9, 0.35, x, 7.0, d, color, M.Fabric, false)
	cylinder(c, "UmbrellaTop", 5.4, 0.35, x, 7.3, d, WHITE, M.Fabric, false)
	ball(c, "UmbrellaKnob", 0.7, x, 7.65, d, color, M.SmoothPlastic)
	box(c, "BeachTowel", 3.2, 0.06, 6.4, x + 2.6, 0.07, d + 3.4, color, M.Fabric, false, math.rad(Util.rand(c.seed, index, 40) - 20))
end

local function lifeguardTower(c, x, d)
	for _, sx in ipairs({ -2, 2 }) do
		for _, sd in ipairs({ -2, 2 }) do
			box(c, "TowerLeg", 0.5, 6.4, 0.5, x + sx, 3.2, d + sd, WHITE, M.SmoothPlastic, true)
		end
	end
	box(c, "TowerBrace", 4.6, 0.3, 0.3, x, 2.4, d - 2, RED, M.SmoothPlastic, false)
	box(c, "TowerBrace", 4.6, 0.3, 0.3, x, 2.4, d + 2, RED, M.SmoothPlastic, false)
	box(c, "TowerFloor", 5.4, 0.4, 5.4, x, 6.6, d, WOOD, M.WoodPlanks, true)
	box(c, "TowerBackWall", 5.4, 2.4, 0.3, x, 8.0, d + 2.6, WHITE, M.SmoothPlastic, true)
	box(c, "TowerStripe", 5.4, 0.5, 0.34, x, 8.4, d + 2.6, RED, M.SmoothPlastic, false)
	for _, sx in ipairs({ -2.6, 2.6 }) do
		box(c, "TowerRail", 0.3, 1.2, 5.0, x + sx, 7.4, d, WHITE, M.SmoothPlastic, false)
		box(c, "TowerPost", 0.3, 3.4, 0.3, x + sx, 8.5, d - 2.6, WHITE, M.SmoothPlastic, false)
	end
	box(c, "TowerRoof", 6.8, 0.4, 6.8, x, 10.4, d, RED, M.SmoothPlastic, false)
	box(c, "TowerLadder", 0.3, 6.4, 1.6, x - 3.0, 3.2, d, WOOD_DARK, M.Wood, false)
	cylinder(c, "TowerFlagPole", 0.2, 3, x + 2.8, 12.1, d + 2.8, WHITE, M.SmoothPlastic, false)
	box(c, "TowerFlag", 0.08, 0.9, 1.6, x + 2.8, 13.0, d + 3.6, RED, M.Fabric, false)
end

local function volleyNet(c, x, d)
	for _, sx in ipairs({ -5, 5 }) do
		cylinder(c, "NetPost", 0.35, 5.2, x + sx, 2.6, d, WOOD_DARK, M.Wood, true)
	end
	local net = box(c, "Net", 10, 1.5, 0.1, x, 4.2, d, WHITE, M.Fabric, false)
	net.Transparency = 0.45
	box(c, "NetTape", 10, 0.2, 0.14, x, 5.0, d, WHITE, M.Fabric, false)
end

local function sandcastle(c, x, d)
	box(c, "CastleBase", 7, 2, 7, x, 1.0, d, WET_SAND, M.Sand, true)
	for _, sx in ipairs({ -3.5, 3.5 }) do
		for _, sd in ipairs({ -3.5, 3.5 }) do
			cylinder(c, "CastleTower", 1.8, 3.6, x + sx, 1.8, d + sd, WET_SAND, M.Sand, true)
			cylinder(c, "CastleTowerTop", 2.3, 0.5, x + sx, 3.85, d + sd, WET_SAND, M.Sand, false)
		end
	end
	box(c, "CastleKeep", 3.2, 4.2, 3.2, x, 4.1, d, WET_SAND, M.Sand, true)
	cylinder(c, "CastleFlagPole", 0.15, 2.4, x, 7.3, d, WHITE, M.SmoothPlastic, false)
	box(c, "CastleFlag", 1.4, 0.8, 0.08, x + 0.8, 7.9, d, RED, M.Fabric, false)
end

local function pier(c, x, d0, d1)
	local length = d1 - d0
	box(c, "PierDeck", 5, 0.3, length, x, 0.35, (d0 + d1) / 2, WOOD, M.WoodPlanks, true)
	local k = 0
	while d0 + 1 + k * 6 <= d1 do
		for _, sx in ipairs({ -2.2, 2.2 }) do
			cylinder(c, "PierPost", 0.6, 2.4, x + sx, 0.4, d0 + 1 + k * 6, WOOD_DARK, M.Wood, false)
		end
		k = k + 1
	end
	for _, sx in ipairs({ -2.2, 2.2 }) do
		box(c, "PierRope", 0.14, 0.14, length, x + sx, 1.25, (d0 + d1) / 2, rgb(226, 214, 180), M.Fabric, false)
	end
	cylinder(c, "PierLampPost", 0.4, 5, x, 3, d1 - 1.5, DARK, M.Metal, false)
	local bulb = ball(c, "LampLight", 1.4, x, 5.8, d1 - 1.5, LAMP_DAY, M.SmoothPlastic)
	HouseBuilder.registerLamp(bulb)
end

local function buildBeach(c)
	local seaStart = 70
	local seaDepth = math.max(30, Util.number(Config.OuterMargin, 160, 40, 1000) - seaStart)
	box(c, "Sand", 150, 1, 70, 0, -0.48, 35, SAND, M.Sand, true)
	box(c, "WetSand", 150, 0.06, 8, 0, 0.05, 66, WET_SAND, M.Sand, true)
	box(c, "SeaBed", 300, 0.4, seaDepth, 0, -0.25, seaStart + seaDepth / 2, SEABED, M.Sand, true)
	local sea = box(c, "Sea", 300, 0.34, seaDepth, 0, 0.13, seaStart + seaDepth / 2, SEA, M.Glass, false)
	sea.Transparency = 0.4
	box(c, "Promenade", 140, 0.3, 5, 0, 0.12, 4, WOOD, M.WoodPlanks, true)

	local palms = { { -66, 8, 11 }, { -44, 58, 12 }, { -30, 14, 10 }, { 30, 12, 12 }, { 62, 30, 11 }, { 52, 60, 10 }, { -64, 42, 12 }, { 6, 60, 10 } }
	for i, p in ipairs(palms) do
		palm(c, p[1], p[2], p[3], i)
	end
	local umbrellas = { { -50, 32 }, { -26, 46 }, { -8, 30 }, { 12, 46 }, { 44, 24 }, { 62, 48 } }
	for i, u in ipairs(umbrellas) do
		umbrella(c, u[1], u[2], i)
	end
	lifeguardTower(c, -66, 24)
	volleyNet(c, 36, 40)
	sandcastle(c, -38, 24)
	ball(c, "BeachBall", 2.4, -14, 1.2, 38, RED, M.SmoothPlastic)
	pier(c, 26, 50, 104)
	local rocks = { { -60, 66, 4.2 }, { -52, 69, 3 }, { 40, 66, 3.6 }, { 49, 69, 4.4 }, { 70, 64, 3.2 } }
	for _, r in ipairs(rocks) do
		ball(c, "Rock", r[3], r[1], r[3] * 0.3, r[2], STONE_DARK, M.Granite).CanCollide = true
	end
	entranceSign(c, "BEACH", string.format("Opened at %d followers!", c.threshold), -12, 4)
end

----------------------------------------------------------------------
-- HILL
----------------------------------------------------------------------
local HILL_LAYERS = 24
local HILL_STEP = 0.7
local HILL_BASE = 116
local HILL_SHRINK = 4.4

local function buildHill(c)
	local cd = 66 -- how far out the middle of the hill is
	local top = HILL_LAYERS * HILL_STEP
	for i = 0, HILL_LAYERS - 1 do
		local t = i / (HILL_LAYERS - 1)
		cylinder(c, "HillStep", HILL_BASE - i * HILL_SHRINK, HILL_STEP, 0, HILL_STEP * (i + 0.5), cd,
			rgb(86 + 46 * t, 146 + 40 * t, 78 + 22 * t), M.Grass, true)
	end
	local function onStep(i, degrees, inset)
		local radius = (HILL_BASE - i * HILL_SHRINK) / 2 - inset
		local phi = math.rad(degrees)
		return radius * math.sin(phi), cd - radius * math.cos(phi), HILL_STEP * (i + 1)
	end

	-- stepping stones that wind up the hill (a path to follow)
	for i = 0, HILL_LAYERS - 2 do
		local degrees = i * 26
		local x, d, y = onStep(i, degrees, HILL_SHRINK / 4)
		box(c, "TrailStone", 2.4, 0.12, 3.6, x, y + 0.06, d, PATH_STONE, M.Concrete, true, math.rad(degrees) - math.pi / 2)
	end

	-- lamps along the trail (so the hill is not dark at night); they glow like all the other street lamps
	for _, i in ipairs({ 3, 8, 13, 18 }) do
		local x, d, y = onStep(i, i * 26 + 13, 0.6)
		lamp(c, x, d, y)
	end

	-- trees on the lower steps (layer, angle)
	local trees = { { 2, 150 }, { 2, 250 }, { 4, 160 }, { 4, 300 }, { 6, 20 }, { 6, 230 }, { 8, 90 }, { 8, 330 }, { 10, 170 }, { 10, 330 } }
	for i, t in ipairs(trees) do
		local x, d, y = onStep(t[1], t[2], 1.2)
		tree(c, x, y, d, 0.75 + 0.05 * Util.rand(c.seed, i, 5), i)
	end

	-- rocks around the bottom
	local rocks = { { 40, 3.4 }, { 100, 4.4 }, { 150, 3 }, { 200, 4 }, { 250, 3.2 }, { 310, 4.6 } }
	for _, r in ipairs(rocks) do
		local phi = math.rad(r[1])
		local radius = HILL_BASE / 2 + 1.5
		ball(c, "Rock", r[2], radius * math.sin(phi), r[2] * 0.3, cd - radius * math.cos(phi), STONE_DARK, M.Granite).CanCollide = true
	end

	-- the top: stone circle, flag, bench, telescope, two lamps
	cylinder(c, "SummitStone", 11, 0.25, 0, top + 0.125, cd, STONE, M.Cobblestone, true)
	lamp(c, -3.8, cd + 2.6, top + 0.25)
	lamp(c, 1.2, cd + 4.8, top + 0.25)
	cylinder(c, "FlagPole", 0.4, 10, 0, top + 5.2, cd, WHITE, M.Metal, false)
	box(c, "Flag", 4.2, 2.4, 0.12, 2.3, top + 8.7, cd, RED, M.Fabric, false)
	ball(c, "FlagTop", 0.8, 0, top + 10.4, cd, rgb(240, 200, 60), M.Metal)
	bench(c, -3.4, cd - 2.6, math.rad(20))
	bench(c, 3.6, cd + 2.4, math.rad(200))
	cylinder(c, "TelescopeStand", 0.5, 3.2, 3.6, top + 1.6, cd - 2.6, DARK, M.Metal, false)
	local tube = c.anchor * at(3.6, top + 3.5, cd - 2.6) * CFrame.Angles(math.rad(-18), math.rad(30), 0)
	Util.part(c.model, { name = "TelescopeTube", size = V3(0.7, 0.7, 2.8), cframe = tube, color = rgb(170, 130, 60), material = M.Metal, collide = false })

	entranceSign(c, "HILL", string.format("Opened at %d followers!", c.threshold), -12, 4)
end

----------------------------------------------------------------------
-- PARK
----------------------------------------------------------------------
local function fountain(c, x, d)
	cylinder(c, "FountainBasin", 14, 1.0, x, 0.73, d, STONE, M.Concrete, true)
	local water = cylinder(c, "FountainWater", 12.4, 0.2, x, 1.15, d, WATER, M.Glass, false)
	water.Transparency = 0.35
	cylinder(c, "FountainPedestal", 2.4, 3.6, x, 3.03, d, STONE, M.Concrete, true)
	cylinder(c, "FountainBowl", 6, 0.7, x, 5.0, d, STONE, M.Concrete, false)
	local upper = cylinder(c, "FountainUpperWater", 5.2, 0.2, x, 5.3, d, WATER, M.Glass, false)
	upper.Transparency = 0.35
	cylinder(c, "FountainSpout", 0.8, 2.2, x, 6.4, d, STONE, M.Concrete, false)
	local spray = ball(c, "FountainSpray", 2.4, x, 7.8, d, rgb(205, 232, 255), M.Glass)
	spray.Transparency = 0.45
end

local function pond(c, x, d)
	cylinder(c, "PondBed", 26, 0.05, x, 0.015, d, rgb(40, 92, 122), M.SmoothPlastic, false)
	local water = cylinder(c, "PondWater", 26, 0.28, x, 0.16, d, WATER, M.Glass, false)
	water.Transparency = 0.35
	for k = 0, 13 do
		local angle = math.rad(k * 360 / 14)
		ball(c, "PondRock", 2.8, x + 13.4 * math.cos(angle), 0.5, d + 13.4 * math.sin(angle), STONE_DARK, M.Granite)
	end
	for i, spot in ipairs({ { -4, 3 }, { 2, -5 }, { 5, 4 } }) do
		cylinder(c, "LilyPad", 2.4, 0.06, x + spot[1], 0.33, d + spot[2], rgb(70, 150, 70), M.Grass, false)
		if i == 2 then
			ball(c, "LilyFlower", 0.7, x + spot[1], 0.55, d + spot[2], rgb(250, 160, 200), M.SmoothPlastic)
		end
	end
	for _, duck in ipairs({ { -4.5, -2 }, { 4, 6 } }) do
		ball(c, "DuckBody", 1.7, x + duck[1], 0.55, d + duck[2], WHITE, M.SmoothPlastic)
		ball(c, "DuckHead", 0.95, x + duck[1] + 0.7, 1.3, d + duck[2], WHITE, M.SmoothPlastic)
		box(c, "DuckBeak", 0.5, 0.2, 0.4, x + duck[1] + 1.3, 1.25, d + duck[2], rgb(250, 160, 40), M.SmoothPlastic, false)
	end
end

local function playground(c)
	-- swing set
	for _, sx in ipairs({ 39, 53 }) do
		for _, sd in ipairs({ 96, 100 }) do
			box(c, "SwingPost", 0.5, 7.4, 0.5, sx, 3.7, sd, rgb(70, 130, 210), M.Metal, false)
		end
	end
	box(c, "SwingBar", 15, 0.5, 0.5, 46, 7.4, 98, rgb(70, 130, 210), M.Metal, false)
	for _, sx in ipairs({ 43, 49 }) do
		box(c, "SwingChain", 0.12, 5, 0.12, sx - 0.7, 4.9, 98, DARK, M.Metal, false)
		box(c, "SwingChain", 0.12, 5, 0.12, sx + 0.7, 4.9, 98, DARK, M.Metal, false)
		box(c, "SwingSeat", 1.8, 0.25, 0.9, sx, 2.3, 98, rgb(240, 190, 60), M.SmoothPlastic, false)
	end
	-- slide
	for _, sx in ipairs({ 48.6, 51.4 }) do
		for _, sd in ipairs({ 82.6, 85.4 }) do
			box(c, "SlidePost", 0.4, 4.2, 0.4, sx, 2.1, sd, WOOD_DARK, M.Wood, false)
		end
	end
	box(c, "SlidePlatform", 3.2, 0.3, 3.2, 50, 4.2, 84, WOOD, M.WoodPlanks, true)
	box(c, "SlideLadder", 2.2, 4.2, 0.2, 50, 2.1, 82.3, rgb(240, 190, 60), M.SmoothPlastic, false)
	slab(c, "SlideRamp", 50, 4.15, 85.4, 50, 0.5, 93, 2.4, 0.25, RED, M.SmoothPlastic, true)
	-- sandbox
	for _, side in ipairs({ -4.2, 4.2 }) do
		box(c, "SandboxSide", 9, 0.7, 0.6, 36, 0.35, 84 + side, WOOD, M.Wood, false)
		box(c, "SandboxSide", 0.6, 0.7, 8.4, 36 + side, 0.35, 84, WOOD, M.Wood, false)
	end
	box(c, "SandboxSand", 8.4, 0.5, 8.4, 36, 0.27, 84, SAND, M.Sand, false)
	cylinder(c, "ToyBucket", 1.1, 0.9, 34.5, 0.9, 83, rgb(220, 70, 70), M.SmoothPlastic, false)
	-- seesaw
	box(c, "SeesawBase", 0.8, 1.4, 1.6, 36, 0.7, 100, DARK, M.Metal, false)
	local plank = c.anchor * at(36, 1.45, 100) * CFrame.Angles(0, 0, math.rad(12))
	Util.part(c.model, { name = "SeesawPlank", size = V3(9, 0.35, 1.2), cframe = plank, color = rgb(240, 190, 60), material = M.SmoothPlastic, collide = false })
end

local function gazebo(c, x, d)
	cylinder(c, "GazeboFloor", 11, 0.4, x, 0.22, d, WHITE, M.Concrete, true)
	for k = 0, 5 do
		local angle = math.rad(k * 60)
		cylinder(c, "GazeboPillar", 0.6, 6.4, x + 4.8 * math.cos(angle), 3.6, d + 4.8 * math.sin(angle), WHITE, M.SmoothPlastic, false)
	end
	cylinder(c, "GazeboRoof", 13, 0.6, x, 7.1, d, rgb(60, 140, 150), M.Slate, false)
	cylinder(c, "GazeboRoofTop", 7, 0.6, x, 7.7, d, rgb(60, 140, 150), M.Slate, false)
	ball(c, "GazeboKnob", 1, x, 8.3, d, rgb(240, 200, 60), M.Metal)
	bench(c, x, d + 1.5, math.rad(180))
end

local function buildPark(c)
	box(c, "Lawn", 150, 1, 124, 0, -0.48, 62, rgb(120, 178, 96), M.Grass, true)
	box(c, "MainPath", 6, 0.1, 124, 0, 0.07, 62, PATH_STONE, M.Concrete, true)
	box(c, "CrossPath", 150, 0.1, 6, 0, 0.075, 62, PATH_STONE, M.Concrete, true)
	cylinder(c, "Plaza", 26, 0.2, 0, 0.13, 62, rgb(220, 214, 198), M.Cobblestone, true)
	fountain(c, 0, 62)
	pond(c, -42, 86)
	playground(c)
	gazebo(c, -44, 36)

	for _, b in ipairs({ { -6.5, 22, -math.pi / 2 }, { 6.5, 22, math.pi / 2 }, { -6.5, 104, -math.pi / 2 }, { 6.5, 104, math.pi / 2 },
		{ -30, 56.8, 0 }, { 30, 56.8, 0 }, { -30, 67.2, math.pi }, { 30, 67.2, math.pi } }) do
		bench(c, b[1], b[2], b[3])
	end
	local trees = {
		{ -68, 12, 1.2 }, { -68, 50, 1.1 }, { -66, 100, 1.2 }, { 68, 12, 1.1 }, { 68, 48, 1.2 }, { 68, 112, 1.1 },
		{ -50, 114, 1.0 }, { -28, 112, 1.2 }, { 28, 114, 1.1 }, { 50, 116, 1.2 }, { -54, 14, 1.0 }, { -28, 10, 0.9 },
		{ 26, 10, 1.0 }, { 52, 12, 1.0 }, { -20, 98, 0.9 }, { 22, 96, 1.0 }, { -20, 34, 1.0 }, { 22, 36, 0.9 },
	}
	for i, t in ipairs(trees) do
		tree(c, t[1], 0, t[2], t[3], i)
	end
	for _, d in ipairs({ 12, 36, 88, 112 }) do
		lamp(c, -4.2, d)
		lamp(c, 4.2, d)
	end
	for i, f in ipairs({ { -20, 53 }, { 20, 53 }, { -20, 71 }, { 20, 71 }, { -14, 14 }, { 14, 14 } }) do
		flowerBed(c, f[1], f[2], 6, i * 10)
	end
	entranceSign(c, "PARK", string.format("Opened at %d followers!", c.threshold), -12, 4)
end

----------------------------------------------------------------------
-- the list of districts
----------------------------------------------------------------------
local DEFS = {
	{ name = "Beach", key = "BeachAt", default = 100, dir = V3(0, 0, 1), build = buildBeach, seed = 1 },
	{ name = "Hill", key = "HillAt", default = 500, dir = V3(1, 0, 0), build = buildHill, seed = 2 },
	{ name = "Park", key = "ParkAt", default = 1000, dir = V3(0, 0, -1), build = buildPark, seed = 3 },
}

local function thresholdOf(def)
	return math.floor(Util.number(Config[def.key], def.default, 1, 10000000))
end

local function currentCount()
	local pretend = math.floor(Util.number(Config.PretendFollowerCount, 0, 0, 10000000))
	if pretend > 0 then
		return pretend
	end
	return FollowerSync.getCount()
end

-- Where a district's local coordinate system sits: on the middle of the city's outer edge, looking outward.
local function anchorFor(def, half)
	local origin = def.dir * half
	return CFrame.lookAt(origin, origin + def.dir)
end

----------------------------------------------------------------------
-- players standing in a district
----------------------------------------------------------------------
local function playersInside(anchor)
	local found = {}
	local depth = Util.number(Config.OuterMargin, 160, 40, 1000) + 20
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root then
			local p = anchor:PointToObjectSpace(root.Position)
			if math.abs(p.X) <= 160 and -p.Z >= -3 and -p.Z <= depth and p.Y >= -5 and p.Y <= 60 then
				found[#found + 1] = { character = character, root = root, x = p.X }
			end
		end
	end
	return found
end

----------------------------------------------------------------------
-- opening, moving and closing a district
----------------------------------------------------------------------
local function makeModel(def, anchor)
	local model = Instance.new("Model")
	model.Name = "District_" .. def.name
	local c = { model = model, anchor = anchor, seed = def.seed, threshold = thresholdOf(def) }
	local ok, err = pcall(def.build, c)
	if not ok then
		model:Destroy()
		return nil, err
	end
	model:SetAttribute("District", def.name)
	model:SetAttribute("OpensAt", c.threshold)
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end)
	model.Parent = folder
	return model
end

local function setSign(def, open)
	local entry = signs[def.name]
	if not entry then
		return
	end
	local color = open and SIGN_GREEN or SIGN_GRAY
	entry.board.Color = color
	entry.tip.Color = color
	for _, gui in ipairs(entry.guis) do
		gui.Line2.Text = open and "OPEN - this way!" or string.format("opens at %d followers", thresholdOf(def))
		gui.Line2.TextColor3 = open and rgb(170, 255, 190) or rgb(222, 222, 222)
	end
end

local function openDistrict(def, half, announce)
	local anchor = anchorFor(def, half)
	local model, err = makeModel(def, anchor)
	if not model then
		if not failedBefore[def.name] then
			failedBefore[def.name] = true
			Util.warn(string.format("The %s district could not be built: %s", def.name, tostring(err)))
		end
		return
	end
	built[def.name] = { model = model, anchor = anchor, half = half }
	Util.log(string.format("%s district is open (%d followers).", def.name, thresholdOf(def)))
	if announce then
		HouseInteraction.toastAll(string.format("New district unlocked: %s! The city reached %d followers.", def.name, thresholdOf(def)))
	end
end

-- The city got bigger: build the district again further out and carry the players who stand in it.
local function moveDistrict(def, state, half)
	local newAnchor = anchorFor(def, half)
	local passengers = playersInside(state.anchor)
	local model, err = makeModel(def, newAnchor)
	if not model then
		if not failedBefore[def.name] then
			failedBefore[def.name] = true
			Util.warn(string.format("The %s district could not be moved: %s", def.name, tostring(err)))
		end
		return
	end
	local shift = newAnchor * state.anchor:Inverse()
	for _, p in ipairs(passengers) do
		p.character:PivotTo(shift * p.root.CFrame)
	end
	state.model:Destroy()
	state.model = model
	state.anchor = newAnchor
	state.half = half
	Util.log(string.format("The city grew, so the %s district moved outward.", def.name))
end

local function closeDistrict(def, state)
	for _, p in ipairs(playersInside(state.anchor)) do
		p.character:PivotTo(state.anchor * CF(math.clamp(p.x, -40, 40), 4, 6)) -- back onto the road
	end
	state.model:Destroy()
	built[def.name] = nil
	Util.log(string.format("%s district closed (fewer than %d followers now).", def.name, thresholdOf(def)))
end

----------------------------------------------------------------------
-- the signpost in the town square
----------------------------------------------------------------------
local SIGNPOST_X, SIGNPOST_Z = -13, 4

local function buildSignpost()
	local root = CityLayout.getRoot()
	local square = root and root:FindFirstChild("TownSquare")
	if not square then
		return
	end
	local model = Instance.new("Model")
	model.Name = "DistrictSignpost"
	local ground = CityLayout.SidewalkTop
	Util.part(model, {
		name = "SignpostPole",
		shape = Enum.PartType.Cylinder,
		size = V3(11.4, 0.9, 0.9),
		cframe = CF(SIGNPOST_X, ground + 5.7, SIGNPOST_Z) * CFrame.Angles(0, 0, math.rad(90)),
		color = WOOD_DARK,
		material = M.Wood,
		collide = true,
	})
	for index, def in ipairs(DEFS) do
		local y = ground + 5.2 + (index - 1) * 2.2
		local center = V3(SIGNPOST_X, y, SIGNPOST_Z) + def.dir * 4.8
		local board = Util.part(model, {
			name = def.name .. "Board",
			size = V3(0.3, 1.8, 9),
			cframe = CFrame.lookAt(center, center + def.dir),
			color = SIGN_GRAY,
			collide = false,
		})
		local tipAt = center + def.dir * 4.5
		local tip = Util.part(model, {
			name = def.name .. "Tip",
			size = V3(0.3, 1.27, 1.27),
			cframe = CFrame.lookAt(tipAt, tipAt + def.dir) * CFrame.Angles(math.rad(45), 0, 0),
			color = SIGN_GRAY,
			collide = false,
		})
		local lines = { { text = string.upper(def.name), height = 0.5 }, { text = "", height = 0.26 } }
		local guiRight = Util.signText(board, lines, Enum.NormalId.Right, 1000, 200)
		local guiLeft = Util.signText(board, lines, Enum.NormalId.Left, 1000, 200)
		guiLeft.Name = "SignTextOtherSide"
		signs[def.name] = { board = board, tip = tip, guis = { guiRight, guiLeft } }
		setSign(def, false)
	end
	model.Parent = square
end

----------------------------------------------------------------------
-- public
----------------------------------------------------------------------
-- Looks at the follower count and opens, moves or closes districts as needed.
-- fromSync = true when the follower list has just been loaded from Supabase. The very first time that happens,
-- districts that are already earned open quietly (no "New district unlocked" message at every server start).
function Districts.update(fromSync)
	if not folder then
		return
	end
	local count = currentCount()
	local half = CityLayout.getHalfSize()
	for _, def in ipairs(DEFS) do
		local want = count >= thresholdOf(def)
		local state = built[def.name]
		if want and not state then
			openDistrict(def, half, not firstRun)
		elseif want and state and state.half ~= half then
			moveDistrict(def, state, half)
		elseif state and not want then
			closeDistrict(def, state)
		end
		setSign(def, built[def.name] ~= nil)
	end
	if fromSync then
		firstRun = false
	end
end

function Districts.getBuilt()
	return built
end

-- For the big board: the followers needed for each district, smallest first: { { name = "Beach district", at = 100 }, ... }
function Districts.getMilestones()
	local list = {}
	for _, def in ipairs(DEFS) do
		list[#list + 1] = { name = def.name .. " district", at = thresholdOf(def) }
	end
	table.sort(list, function(a, b)
		return a.at < b.at
	end)
	return list
end

-- The follower count that the districts (and the big board) go by. It includes PretendFollowerCount.
function Districts.getCount()
	return currentCount()
end

function Districts.init()
	folder = Instance.new("Folder")
	folder.Name = "Districts"
	folder.Parent = CityLayout.getRoot()
	buildSignpost()
	local pretend = math.floor(Util.number(Config.PretendFollowerCount, 0, 0, 10000000))
	if pretend > 0 then
		Util.warn(string.format("PretendFollowerCount is %d: the districts open as if you had that many followers. Set it back to 0 for the real city.", pretend))
	end
	FollowerSync.onSynced(function()
		Districts.update(true)
	end)
	Districts.update()
end

return Districts
