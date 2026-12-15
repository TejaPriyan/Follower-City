--[[
FOLLOWER CITY  -  DayNight
TYPE: ModuleScript      NAME: DayNight      PARENT: Main (the Script inside ServerScriptService)

Moves the sun and the moon.
  The game clock runs from 06:00 (sunrise) to 18:00 (sunset) = the day, and from 18:00 to 06:00 = the night.
  The day lasts Config.DayMinutes real minutes and the night lasts Config.NightMinutes real minutes.
  The windows and street lamps (HouseBuilder) light up by themselves when the clock says it is night.
  Config.DayCycle = false freezes the time at Config.StartHour.
  Config.BrighterNights = true adds a soft blue glow at night so that players can still see the city.

You never need to edit this one.
]]

local Lighting = game:GetService("Lighting")

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)

local DayNight = {}

local DAWN = 6 -- the sun comes up
local STEP = 0.25 -- seconds between two moves of the clock

-- The blue night glow (it is never darker than the daytime colors of your own Lighting settings).
local NIGHT_AMBIENT = Color3.fromRGB(64, 72, 104)
local NIGHT_OUTDOOR = Color3.fromRGB(88, 100, 140)

local started = false

----------------------------------------------------------------------
-- the settings, kept inside sensible limits (a typo in Config can never break the cycle)
----------------------------------------------------------------------
function DayNight.settings()
	return {
		cycle = (Config.DayCycle ~= false),
		dayMinutes = Util.number(Config.DayMinutes, 12, 1, 120),
		nightMinutes = Util.number(Config.NightMinutes, 6, 1, 120),
		startHour = Util.number(Config.StartHour, 14, 0, 24) % 24,
		brighterNights = (Config.BrighterNights ~= false),
	}
end

----------------------------------------------------------------------
-- the clock maths (plain functions, so they are easy to test)
----------------------------------------------------------------------
-- What does the game clock show this many real minutes after sunrise (06:00)? Always 0 or more, and less than 24.
function DayNight.hourAtMinutes(minutes, dayMinutes, nightMinutes)
	local t = minutes % (dayMinutes + nightMinutes)
	local sinceDawn
	if t < dayMinutes then
		sinceDawn = 12 * t / dayMinutes
	else
		sinceDawn = 12 + 12 * (t - dayMinutes) / nightMinutes
	end
	return (DAWN + sinceDawn) % 24
end

-- The other way round: how many real minutes after sunrise is it when the game clock shows this hour?
function DayNight.minutesAtHour(hour, dayMinutes, nightMinutes)
	local sinceDawn = (hour - DAWN) % 24
	if sinceDawn < 12 then
		return dayMinutes * sinceDawn / 12
	end
	return dayMinutes + nightMinutes * (sinceDawn - 12) / 12
end

-- 0 in full daylight, 1 in the middle of the night. It fades in from 17:30 to 19:00 and out from 05:00 to 06:30.
function DayNight.nightness(hour)
	local h = hour % 24
	if h >= 19 or h < 5 then
		return 1
	end
	if h >= 17.5 then
		return (h - 17.5) / 1.5
	end
	if h >= 5 and h < 6.5 then
		return (6.5 - h) / 1.5
	end
	return 0
end

-- 14.5 -> "14:30"
function DayNight.clockText(hour)
	local total = math.floor((hour % 24) * 60 + 0.001) % 1440 -- whole minutes since midnight (the 0.001 undoes tiny rounding errors)
	return string.format("%02d:%02d", math.floor(total / 60), total % 60)
end

local function brighten(dayColor, floorColor)
	return Color3.new(math.max(dayColor.R, floorColor.R), math.max(dayColor.G, floorColor.G), math.max(dayColor.B, floorColor.B))
end

----------------------------------------------------------------------
-- running it
----------------------------------------------------------------------
function DayNight.start()
	if started then
		return
	end
	started = true
	local s = DayNight.settings()

	local dayAmbient = Lighting.Ambient
	local dayOutdoor = Lighting.OutdoorAmbient
	local nightAmbient = brighten(dayAmbient, NIGHT_AMBIENT)
	local nightOutdoor = brighten(dayOutdoor, NIGHT_OUTDOOR)

	local function show(hour)
		Lighting.ClockTime = hour
		if s.brighterNights then
			local weight = DayNight.nightness(hour)
			Lighting.Ambient = dayAmbient:Lerp(nightAmbient, weight)
			Lighting.OutdoorAmbient = dayOutdoor:Lerp(nightOutdoor, weight)
		end
	end

	show(s.startHour)
	if not s.cycle then
		Util.log(string.format("Day and night: the time stays at %s (DayCycle is false).", DayNight.clockText(s.startHour)))
		return
	end

	local startMinutes = DayNight.minutesAtHour(s.startHour, s.dayMinutes, s.nightMinutes)
	local begin = Util.now()
	task.spawn(function()
		local complained = false
		while true do
			task.wait(STEP)
			local ok, err = pcall(function()
				local minutes = startMinutes + (Util.now() - begin) / 60
				show(DayNight.hourAtMinutes(minutes, s.dayMinutes, s.nightMinutes))
			end)
			if not ok and not complained then
				complained = true
				Util.warn("The day and night clock had a problem: " .. tostring(err))
			end
		end
	end)
	Util.log(string.format(
		"Day and night: one whole day takes %s real minutes (%s day, %s night). The game starts at %s.",
		tostring(s.dayMinutes + s.nightMinutes), tostring(s.dayMinutes), tostring(s.nightMinutes), DayNight.clockText(s.startHour)
	))
end

return DayNight
