--[[
FOLLOWER CITY  -  Main
TYPE: Script      NAME: Main      PARENT: ServerScriptService

The starting point. It builds the empty city, then keeps it in step with your
Supabase list of followers, and switches on the characters, the click card,
the "start at your own house" feature, the milestone districts, the day and night,
the big follower board, the music and the speed-test tools.
The other scripts live INSIDE this one:
  Config, Util, SupabaseClient, CityLayout, HouseBuilder, FollowerSync,
  HouseInteraction, Characters, PlayerHomes, Districts,
  DayNight, FollowerBoard, ClientSettings, StressTest
and the screen script  FollowerCityGui  (with its LocalScript  CityClient  inside).
]]

local Workspace = game:GetService("Workspace")

local Config = require(script.Config)
local Util = require(script.Util)
local Client = require(script.SupabaseClient)
local CityLayout = require(script.CityLayout)
local HouseBuilder = require(script.HouseBuilder)
local FollowerSync = require(script.FollowerSync)
local HouseInteraction = require(script.HouseInteraction)
local Characters = require(script.Characters)
local PlayerHomes = require(script.PlayerHomes)
local Districts = require(script.Districts)
local DayNight = require(script.DayNight)
local FollowerBoard = require(script.FollowerBoard)
local ClientSettings = require(script.ClientSettings)
local StressTest = require(script.StressTest)

Util.log("Follower City is starting...")

-- 1) The city brings its own ground and spawn point, so remove the template's.
for _, child in ipairs(Workspace:GetChildren()) do
	if child.Name == "Baseplate" or child:IsA("SpawnLocation") then
		child:Destroy()
	end
end

-- 2) Streets, town square and the empty plots.
CityLayout.init()

-- 3) The sun and moon move. Windows and street lamps glow when the clock says it is night.
DayNight.start()
HouseBuilder.watchClock()

-- 4) Switch on the features that react to followers. They must be switched on BEFORE
--    FollowerSync.start(), because they listen for the houses it builds.
HouseInteraction.init() -- click a house or character: info card. Also gives players the screen script.
Characters.init() -- a character next to every house
PlayerHomes.init() -- followers start next to their own house, which glows
Districts.init() -- beach / hill / park at 100 / 500 / 1000 followers
FollowerBoard.init() -- the big follower board above the town square, and the "Welcome, @name!" messages
StressTest.init() -- a loud reminder while Config.FakeFollowers (the speed test) is on
ClientSettings.init() -- music and the stats box: tells the players' screens what to do

-- 5) Start loading followers (only if the two Supabase values in Config are filled in).
local ready, problem = Client.checkConfig()
if not ready then
	Util.warn(problem)
	Util.warn("The empty city is built, but no followers can load until this is fixed. Fix it, then press Play again.")
	return
end

FollowerSync.start()
Util.log(string.format("Checking Supabase about every %d seconds.", math.floor(Util.number(Config.SyncIntervalSeconds, 45, 30, 60) + 0.5)))
