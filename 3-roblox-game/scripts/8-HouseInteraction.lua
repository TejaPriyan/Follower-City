--[[
FOLLOWER CITY  -  HouseInteraction
TYPE: ModuleScript      NAME: HouseInteraction      PARENT: Main (the Script inside ServerScriptService)

Makes every house and every character clickable (or tappable on a phone).
When a player clicks one, this script sends THAT player a small card with:
the Instagram name, the date joined and the plot number. Nothing else is ever sent:
no Roblox names, no ids, nothing private.

It also hands every player the screen script (FollowerCityGui) that draws the card, and tells
the player's own screen which house is theirs (so it can glow).

You never need to edit this one.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)
local FollowerSync = require(script.Parent.FollowerSync)
local HouseBuilder = require(script.Parent.HouseBuilder)

local HouseInteraction = {}

local CLICK_GAP = 0.25 -- seconds: one player can open at most 4 cards per second
local MAX_TOAST_LENGTH = 140

local showEvent = nil -- server -> player: "show this card"
local toastEvent = nil -- server -> player: "show this short message"
local guiTemplate = nil
local lastClick = {} -- [player] = time of the last accepted click
local homes = {} -- [player] = { id, plot, name, highlight }: which house is theirs (told to us by PlayerHomes)

local function cleanText(text, limit)
	if type(text) ~= "string" then
		return ""
	end
	return string.sub(text, 1, limit)
end

-- The card for one follower. Only these five things are sent.
local function makePayload(entry, player)
	local data = entry.data
	return {
		name = tostring(Config.SignPrefix or "") .. data.display_name,
		joined = Util.formatDate(data.created_at),
		plot = data.plot_number,
		style = HouseBuilder.STYLE_NAMES[data.house_style] or "",
		mine = (homes[player] ~= nil and homes[player].id == data.id),
	}
end

----------------------------------------------------------------------
-- "which house is mine?" (only the player's OWN screen is told)
-- The details go onto the player's own copy of FollowerCityGui. Nothing inside a player's PlayerGui is ever
-- sent to the other players, so nobody else can find out which Roblox account belongs to which follower.
----------------------------------------------------------------------
local function writeHome(gui, home)
	if home then
		-- the name goes last: the screen script reacts to it, so the other details are already in place
		gui:SetAttribute("HomeHighlight", home.highlight == true)
		gui:SetAttribute("HomePlot", home.plot)
		gui:SetAttribute("HomeName", home.name)
	else
		gui:SetAttribute("HomeName", nil)
		gui:SetAttribute("HomePlot", nil)
		gui:SetAttribute("HomeHighlight", nil)
	end
end

-- home = { id = followerId, plot = plotNumber, name = "@name", highlight = true/false }, or nil for "no house".
function HouseInteraction.setHome(player, home)
	if typeof(player) ~= "Instance" then
		return
	end
	homes[player] = home
	local playerGui = player:FindFirstChild("PlayerGui")
	local gui = playerGui and guiTemplate and playerGui:FindFirstChild(guiTemplate.Name)
	if gui then
		writeHome(gui, home)
	end
end

-- A player clicked the house (or character) of follower followerId.
function HouseInteraction.onClick(player, followerId)
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end
	local now = Util.now()
	local last = lastClick[player]
	if last and now - last < CLICK_GAP then
		return
	end
	lastClick[player] = now
	local entry = FollowerSync.getHouses()[followerId]
	if not entry or not showEvent then
		return
	end
	showEvent:FireClient(player, makePayload(entry, player))
end

-- Adds the invisible "click detector" to a house or a character.
function HouseInteraction.attach(model, followerId)
	local detector = Instance.new("ClickDetector")
	detector.Name = "InfoClick"
	detector.MaxActivationDistance = Util.number(Config.InfoPanelDistance, 200, 10, 1000)
	detector.MouseClick:Connect(function(player)
		HouseInteraction.onClick(player, followerId)
	end)
	detector.Parent = model
end

-- A short message in the top middle of the screen. toast(player, text) for one player, toastAll(text) for everyone.
function HouseInteraction.toast(player, text)
	local cleaned = cleanText(text, MAX_TOAST_LENGTH)
	if toastEvent and cleaned ~= "" and typeof(player) == "Instance" then
		toastEvent:FireClient(player, cleaned)
	end
end

function HouseInteraction.toastAll(text)
	local cleaned = cleanText(text, MAX_TOAST_LENGTH)
	if toastEvent and cleaned ~= "" then
		toastEvent:FireAllClients(cleaned)
	end
end

local function giveGui(player)
	local playerGui = player:WaitForChild("PlayerGui", 30)
	if player.Parent == nil or not playerGui or playerGui:FindFirstChild(guiTemplate.Name) then
		return
	end
	local copy = guiTemplate:Clone()
	copy.ResetOnSpawn = false -- so it is not thrown away every time the player respawns
	writeHome(copy, homes[player]) -- before it is handed over, so the screen script already knows when it starts
	copy.Parent = playerGui
end

function HouseInteraction.init()
	local old = ReplicatedStorage:FindFirstChild("FollowerCityRemotes")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "FollowerCityRemotes"
	showEvent = Instance.new("RemoteEvent")
	showEvent.Name = "ShowHouse"
	showEvent.Parent = folder
	toastEvent = Instance.new("RemoteEvent")
	toastEvent.Name = "Toast"
	toastEvent.Parent = folder
	folder.Parent = ReplicatedStorage

	FollowerSync.onHouseAdded(function(id, entry)
		HouseInteraction.attach(entry.model, id)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastClick[player] = nil
		homes[player] = nil
	end)

	guiTemplate = script.Parent:FindFirstChild("FollowerCityGui")
	if not guiTemplate then
		Util.warn("The item FollowerCityGui is missing inside Main, so players will not see the info card, the highlight or the idle animations. Insert the latest FollowerCity .rbxmx file again (see the guide).")
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(giveGui, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(giveGui, player)
	end)
end

return HouseInteraction
