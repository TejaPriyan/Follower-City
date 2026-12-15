--[[
FOLLOWER CITY  -  ClientSettings
TYPE: ModuleScript      NAME: ClientSettings      PARENT: Main (the Script inside ServerScriptService)

Hands the few settings that the players' own screens need over to those screens:
  - the music (Config.MusicId, Config.NightMusicId, Config.MusicVolume),
  - whether to show the small stats box (Config.ShowStats, or automatically while Config.FakeFollowers is on),
  - how many houses the city has right now (the stats box shows it).
They are stored in the folder  ReplicatedStorage > FollowerCitySettings.
Only music numbers, a volume and counts are put there. Nothing private, never a key.

You never need to edit this one.
]]

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)
local FollowerSync = require(script.Parent.FollowerSync)
local StressTest = require(script.Parent.StressTest)

local ClientSettings = {}

-- Turns what you typed into the plain number of a sound.
--   "1234567890"  /  1234567890  /  "rbxassetid://1234567890"  /  a Creator Store link  ->  "1234567890"
-- Returns the digits, or nil. When you typed something that is not usable, a second value says why.
function ClientSettings.parseSoundId(value)
	if value == nil then
		return nil
	end
	local text
	if type(value) == "number" then
		if value ~= value or value < 0 or value == math.huge then
			return nil, "that is not a sound number"
		end
		text = string.format("%.0f", value)
	elseif type(value) == "string" then
		text = string.gsub(string.gsub(value, "^%s+", ""), "%s+$", "")
	else
		return nil, "it must be a number in quotes, like \"1234567890\""
	end
	if text == "" then
		return nil
	end
	local digits = string.match(text, "%d%d%d%d%d+")
	if not digits or #digits > 19 then
		return nil, "\"" .. string.sub(text, 1, 40) .. "\" does not contain a sound number (a long number like 1234567890)"
	end
	return digits
end

function ClientSettings.init()
	local folder = Util.publicSettings()

	local day, dayProblem = ClientSettings.parseSoundId(Config.MusicId)
	local night, nightProblem = ClientSettings.parseSoundId(Config.NightMusicId)
	if dayProblem then
		Util.warn("Config.MusicId is ignored: " .. dayProblem .. ".")
	end
	if nightProblem then
		Util.warn("Config.NightMusicId is ignored: " .. nightProblem .. ".")
	end
	local volume = Util.number(Config.MusicVolume, 0.3, 0, 1)

	-- "Ready" goes last: the screen script waits for it, so it never reads half of the settings.
	folder:SetAttribute("MusicDay", day or "")
	folder:SetAttribute("MusicNight", night or "")
	folder:SetAttribute("MusicVolume", volume)
	folder:SetAttribute("FakeHouses", StressTest.count())
	folder:SetAttribute("ShowStats", Config.ShowStats == true or StressTest.count() > 0)
	folder:SetAttribute("Houses", FollowerSync.getCount())
	folder:SetAttribute("Ready", true)

	FollowerSync.onSynced(function(houseCount)
		folder:SetAttribute("Houses", houseCount)
	end)

	if day or night then
		Util.log(string.format(
			"Music: day %s, night %s, volume %s. Players can switch it off with the MUSIC button.",
			day or "(none)", night or "(same as day)", tostring(volume)
		))
	end
end

return ClientSettings
