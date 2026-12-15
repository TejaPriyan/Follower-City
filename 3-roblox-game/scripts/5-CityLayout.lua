--[[
FOLLOWER CITY  -  CityLayout
TYPE: ModuleScript      NAME: CityLayout      PARENT: Main (the Script inside ServerScriptService)

Builds the streets and the empty plots, and knows where every plot number lives.

The plots form a square spiral around the town square:
    plot 1 is right next to the square, so early followers live in "Old Town",
    and every new follower gets a spot a little further out.
Ring 1 holds plots 1-8, ring 2 holds 9-24, ring 3 holds 25-48 ... ring k holds 8k plots.
When the city is nearly full, a whole new ring of plots is added automatically.

You never need to edit this one.
]]

local Workspace = game:GetService("Workspace")

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)

local CityLayout = {}

local LOT = Util.number(Config.LotSize, 40, 20, 200)
local SIDEWALK = Util.number(Config.SidewalkWidth, 2, 0, 20)
local STREET = Util.number(Config.StreetWidth, 12, 4, 60)
local PAD = LOT + 2 * SIDEWALK -- lawn plus sidewalk
local PITCH = PAD + STREET -- distance between two neighbouring plot centers
local SIDEWALK_TOP = 0.4 -- height of the sidewalk surface
local LAWN_TOP = 0.6 -- height of the lawn surface (houses stand on this)
local MAX_PART = 2000 -- Roblox parts cannot be bigger than 2048 studs

CityLayout.LotSize = LOT
CityLayout.Pitch = PITCH
CityLayout.LawnTop = LAWN_TOP
CityLayout.SidewalkTop = SIDEWALK_TOP
CityLayout.SpawnPosition = Vector3.new(0, SIDEWALK_TOP + 0.1, 12) -- where new players appear (the invisible CitySpawn)

local ROAD = Color3.fromRGB(58, 60, 64)
local GRASS_OUTER = Color3.fromRGB(96, 150, 84)
local LAWN_A = Color3.fromRGB(112, 168, 92)
local LAWN_B = Color3.fromRGB(104, 160, 86)
local SIDEWALK_NEW = Color3.fromRGB(196, 196, 190)
local SIDEWALK_OLD = Color3.fromRGB(172, 148, 120)
local PLAZA = Color3.fromRGB(205, 190, 160)
local SIGN_GREEN = Color3.fromRGB(13, 92, 69)
local POST_WOOD = Color3.fromRGB(110, 78, 52)

local rootFolder, groundFolder, plotsFolder, housesFolder
local ringsBuilt = 0
local infoCache = {}

----------------------------------------------------------------------
-- the spiral
----------------------------------------------------------------------

-- Which ring is plot n in?  (ring k ends at plot 4k(k+1))
function CityLayout.ringOf(n)
	if n < 1 then
		return 1
	end
	local k = math.max(1, math.ceil((-1 + math.sqrt(1 + n)) / 2))
	while 4 * k * (k + 1) < n do
		k = k + 1
	end
	while k > 1 and 4 * (k - 1) * k >= n do
		k = k - 1
	end
	return k
end

-- How many whole rings are needed to hold this many plots?
function CityLayout.ringsForPlots(count)
	local k = 0
	while 4 * k * (k + 1) < count do
		k = k + 1
	end
	return k
end

-- Grid cell (gx, gz) of plot n. The town square is cell (0, 0).
function CityLayout.cellOf(n)
	local k = CityLayout.ringOf(n)
	local i = n - 4 * k * (k - 1) - 1 -- 0 .. 8k-1, position inside the ring
	local side = math.floor(i / (2 * k))
	local t = i - side * 2 * k
	if side == 0 then
		return k, -k + 1 + t
	elseif side == 1 then
		return k - 1 - t, k
	elseif side == 2 then
		return -k, k - 1 - t
	end
	return -k + 1 + t, -k
end

-- Houses face the town square: returns the direction (dx, dz) the front door looks.
function CityLayout.facingOf(gx, gz)
	if math.abs(gx) >= math.abs(gz) then
		return (gx > 0) and -1 or 1, 0
	end
	return 0, (gz > 0) and -1 or 1
end

-- Everything a house needs to know about its plot.
--   root  = a CFrame on the lawn, at the plot center, whose LookVector points at the street
function CityLayout.plotInfo(n)
	local cached = infoCache[n]
	if cached then
		return cached
	end
	local gx, gz = CityLayout.cellOf(n)
	local dx, dz = CityLayout.facingOf(gx, gz)
	local center = Vector3.new(gx * PITCH, 0, gz * PITCH)
	local origin = center + Vector3.new(0, LAWN_TOP, 0)
	local front = Vector3.new(dx, 0, dz)
	local info = {
		number = n,
		ring = CityLayout.ringOf(n),
		gx = gx,
		gz = gz,
		center = center,
		front = front,
		root = CFrame.lookAt(origin, origin + front),
	}
	infoCache[n] = info
	return info
end

-- Where a player stands (feet position, looking at the house) when they arrive at plot n:
-- on the sidewalk in front of the garden path.
function CityLayout.homeStand(n)
	local info = CityLayout.plotInfo(n)
	local offset = CFrame.new(0, SIDEWALK_TOP - LAWN_TOP, -(LOT / 2 + SIDEWALK / 2))
	return info.root * offset * CFrame.Angles(0, math.pi, 0)
end

function CityLayout.capacity()
	return 4 * ringsBuilt * (ringsBuilt + 1)
end

function CityLayout.getRings()
	return ringsBuilt
end

-- Half the width of the road area = how far the city reaches from the center, in studs.
-- (The milestone districts sit just outside this edge.)
function CityLayout.getHalfSize()
	return ((2 * ringsBuilt + 1) * PITCH + STREET) / 2
end

function CityLayout.getHousesFolder()
	return housesFolder
end

function CityLayout.getRoot()
	return rootFolder
end

----------------------------------------------------------------------
-- building the ground, the plots and the town square
----------------------------------------------------------------------

-- One big flat area, cut into pieces so no piece is larger than Roblox allows.
local function tile(parent, name, sizeX, sizeZ, topY, thickness, color, material)
	local nx = math.ceil(sizeX / MAX_PART)
	local nz = math.ceil(sizeZ / MAX_PART)
	local w = sizeX / nx
	local d = sizeZ / nz
	for ix = 1, nx do
		for iz = 1, nz do
			Util.part(parent, {
				name = name,
				size = Vector3.new(w, thickness, d),
				cframe = CFrame.new(-sizeX / 2 + w * (ix - 0.5), topY - thickness / 2, -sizeZ / 2 + d * (iz - 0.5)),
				color = color,
				material = material,
				collide = true,
				shadow = false,
			})
		end
	end
end

local function rebuildGround()
	groundFolder:ClearAllChildren()
	local cells = 2 * ringsBuilt + 1
	local roadSide = cells * PITCH + STREET
	local margin = Util.number(Config.OuterMargin, 160, 40, 1000)
	local grassSide = roadSide + 2 * margin
	tile(groundFolder, "Grass", grassSide, grassSide, -0.15, 2, GRASS_OUTER, Enum.Material.Grass)
	tile(groundFolder, "Road", roadSide, roadSide, 0, 1, ROAD, Util.material("Asphalt", "Concrete"))
end

local function buildPad(n)
	local info = CityLayout.plotInfo(n)
	local oldTownRings = math.floor(Util.number(Config.OldTownRings, 2, 0, 20))
	local oldTown = info.ring <= oldTownRings

	local model = Instance.new("Model")
	model.Name = string.format("Plot_%d", n)
	model:SetAttribute("PlotNumber", n)
	model:SetAttribute("Ring", info.ring)

	Util.part(model, {
		name = "Sidewalk",
		size = Vector3.new(PAD, SIDEWALK_TOP, PAD),
		cframe = CFrame.new(info.center.X, SIDEWALK_TOP / 2, info.center.Z),
		color = oldTown and SIDEWALK_OLD or SIDEWALK_NEW,
		material = oldTown and Enum.Material.Cobblestone or Enum.Material.Concrete,
		collide = true,
		shadow = false,
	})
	Util.part(model, {
		name = "Lawn",
		size = Vector3.new(LOT, LAWN_TOP - SIDEWALK_TOP, LOT),
		cframe = CFrame.new(info.center.X, (LAWN_TOP + SIDEWALK_TOP) / 2, info.center.Z),
		color = ((info.gx + info.gz) % 2 == 0) and LAWN_A or LAWN_B,
		material = Enum.Material.Grass,
		collide = true,
		shadow = false,
	})
	model.Parent = plotsFolder
end

local function buildRing(k)
	for i = 1, 8 * k do
		buildPad(4 * k * (k - 1) + i)
	end
end

local function buildPlaza()
	local model = Instance.new("Model")
	model.Name = "TownSquare"

	Util.part(model, {
		name = "Paving",
		size = Vector3.new(PAD, SIDEWALK_TOP, PAD),
		cframe = CFrame.new(0, SIDEWALK_TOP / 2, 0),
		color = PLAZA,
		material = Enum.Material.Cobblestone,
		collide = true,
		shadow = false,
	})

	-- Where new players appear (invisible). Players spawn facing the welcome sign.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "CitySpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(12, 0.2, 12)
	spawn.CFrame = CFrame.new(CityLayout.SpawnPosition)
	spawn.Transparency = 1
	spawn.CanCollide = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = model

	-- Welcome sign at the far side of the square, facing the spawn point.
	for _, x in ipairs({ -7, 7 }) do
		Util.part(model, {
			name = "WelcomePost",
			size = Vector3.new(0.7, 6, 0.7),
			cframe = CFrame.new(x, SIDEWALK_TOP + 3, -12.5),
			color = POST_WOOD,
			material = Enum.Material.Wood,
			collide = true,
		})
	end
	local board = Util.part(model, {
		name = "WelcomeBoard",
		size = Vector3.new(18, 5, 0.5),
		cframe = CFrame.lookAt(Vector3.new(0, 7, -12), Vector3.new(0, 7, -11)),
		color = SIGN_GREEN,
		collide = true,
	})
	-- The same words on both sides, so the sign reads well from behind too.
	for _, side in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		Util.signText(board, {
			{ text = tostring(Config.WelcomeTitle or "FOLLOWER CITY"), height = 0.5 },
			{ text = tostring(Config.WelcomeLine or ""), height = 0.24 },
		}, side, 1080, 300)
	end

	model.Parent = rootFolder
end

----------------------------------------------------------------------
-- public
----------------------------------------------------------------------

-- Adds whole rings of plots until there are at least `count` plots.
-- Returns true when something new was built.
function CityLayout.ensureCapacity(count)
	local startingPlots = math.floor(Util.number(Config.StartingPlots, 100, 1, 10000))
	local safeCount = math.floor(Util.number(count, 0, 0, 1000000))
	local need = CityLayout.ringsForPlots(math.max(safeCount, startingPlots))
	if need <= ringsBuilt then
		return false
	end
	for k = ringsBuilt + 1, need do
		buildRing(k)
	end
	ringsBuilt = need
	rebuildGround()
	return true
end

-- Builds the empty city: ground, town square, spawn point and the starting plots.
function CityLayout.init()
	local old = Workspace:FindFirstChild("FollowerCity")
	if old then
		old:Destroy()
	end
	ringsBuilt = 0
	infoCache = {}

	rootFolder = Instance.new("Folder")
	rootFolder.Name = "FollowerCity"
	groundFolder = Instance.new("Folder")
	groundFolder.Name = "Ground"
	groundFolder.Parent = rootFolder
	plotsFolder = Instance.new("Folder")
	plotsFolder.Name = "Plots"
	plotsFolder.Parent = rootFolder
	housesFolder = Instance.new("Folder")
	housesFolder.Name = "Houses"
	housesFolder.Parent = rootFolder

	buildPlaza()
	CityLayout.ensureCapacity(0)
	rootFolder.Parent = Workspace
	Util.log(string.format("City ready: %d plots (%d rings).", CityLayout.capacity(), ringsBuilt))
end

return CityLayout
