--[[
FOLLOWER CITY  -  SupabaseClient
TYPE: ModuleScript      NAME: SupabaseClient      PARENT: Main (the Script inside ServerScriptService)

Reads your followers from Supabase. It only ever READS, and it only uses the
publishable key, so the database rules (Row Level Security) stay in charge.
You never need to edit this one.
]]

local HttpService = game:GetService("HttpService")
local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)

local Client = {}

local PAGE_SIZE = 1000 -- Supabase sends at most 1000 rows per request
local MAX_PAGES = 50
local COLUMNS = "id,display_name,roblox_username,roblox_user_id,house_style,plot_number,created_at"
local BASE64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------
local function base64Decode(text)
	text = string.gsub(text, "%-", "+")
	text = string.gsub(text, "_", "/")
	text = string.gsub(text, "[^%w%+/]", "")
	local out, bits, count = {}, 0, 0
	for i = 1, #text do
		local index = string.find(BASE64, string.sub(text, i, i), 1, true)
		if index then
			bits = bits * 64 + (index - 1)
			count = count + 6
			if count >= 8 then
				count = count - 8
				local divisor = 2 ^ count
				local byte = math.floor(bits / divisor)
				bits = bits - byte * divisor
				out[#out + 1] = string.char(byte)
			end
		end
	end
	return table.concat(out)
end

-- True when the key is a "secret" or "service_role" key, which must never be used in a game.
local function looksLikeSecretKey(key)
	if string.sub(key, 1, 10) == "sb_secret_" then
		return true
	end
	if string.sub(key, 1, 3) == "eyJ" then
		local payload = string.match(key, "^[%w%-_]+%.([%w%-_]+)%.")
		if payload and string.find(base64Decode(payload), "service_role", 1, true) then
			return true
		end
	end
	return false
end

local function readSettings()
	local url = tostring(Config.SupabaseUrl or "")
	url = string.gsub(url, "%s+", "")
	url = string.gsub(url, "/+$", "")
	url = string.gsub(url, "/rest/v1$", "")
	local key = string.gsub(tostring(Config.SupabasePublishableKey or ""), "%s+", "")
	return url, key
end

local function failure(kind, message, status, retryAfter)
	return { ok = false, kind = kind, message = message, status = status or 0, retryAfter = retryAfter }
end

local function headerValue(headers, wanted)
	if type(headers) ~= "table" then
		return nil
	end
	for name, value in pairs(headers) do
		if string.lower(tostring(name)) == wanted then
			return value
		end
	end
	return nil
end

local function explainThrown(err)
	local text = tostring(err)
	local lower = string.lower(text)
	if string.find(lower, "not enabled", 1, true) or string.find(lower, "enable via game settings", 1, true) then
		return failure(
			"http_off",
			'Web requests are switched OFF for this game. In Studio open File > Experience Settings > Security, '
				.. 'turn ON "Allow HTTP Requests", click Save, then stop the test and press Play again.'
		)
	end
	if string.find(lower, "timed out", 1, true) or string.find(lower, "timedout", 1, true) then
		return failure("network", "Supabase did not answer in time. The game will try again.")
	end
	return failure("network", "Could not reach Supabase (" .. text .. "). Check SupabaseUrl in Config.")
end

local function explainStatus(status, bodyText, what)
	local detail = ""
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(bodyText)
	end)
	if ok and type(decoded) == "table" and type(decoded.message) == "string" then
		detail = " Supabase says: " .. string.sub(decoded.message, 1, 160)
	end
	if status == 401 or status == 403 then
		return failure(
			"auth",
			"Supabase refused the key (HTTP " .. status .. "). Check that SupabasePublishableKey in Config is the "
				.. "PUBLISHABLE key and that you copied all of it." .. detail,
			status
		)
	elseif status == 404 then
		return failure(
			"missing",
			"Supabase could not find '" .. what .. "' (HTTP 404). Run the SQL files from the 1-database folder in "
				.. "Supabase > SQL Editor (in order) and check SupabaseUrl in Config." .. detail,
			status
		)
	elseif status == 429 then
		return failure("rate", "Supabase says we are asking too often (HTTP 429). Slowing down." .. detail, status)
	elseif status >= 500 then
		return failure("server", "Supabase had a problem on its side (HTTP " .. status .. "). Trying again later." .. detail, status)
	end
	return failure("other", "Supabase did not accept the request (HTTP " .. status .. ")." .. detail, status)
end

----------------------------------------------------------------------
-- public functions
----------------------------------------------------------------------

-- Returns true, or false plus a message that says exactly what to fix.
function Client.checkConfig()
	local url, key = readSettings()
	if url == "" or string.find(url, "PASTE", 1, true) then
		return false, "Open Main > Config and paste your Supabase project URL (it looks like https://abcdefghijkl.supabase.co)."
	end
	if not string.match(url, "^https://[%w%-%.]+$") then
		return false, "SupabaseUrl in Config must start with https:// and contain only the project address, like https://abcdefghijkl.supabase.co"
	end
	if key == "" or string.find(key, "PASTE", 1, true) then
		return false, "Open Main > Config and paste your Supabase PUBLISHABLE key (it starts with sb_publishable_)."
	end
	if looksLikeSecretKey(key) then
		return false, "STOP: the key in Config is a SECRET key. Never put it in a game. Go to Supabase > Project Settings > API Keys, copy the PUBLISHABLE key instead, and delete the secret key from Config."
	end
	return true
end

-- Becomes true if Roblox ever refuses to pass our "apikey" header on. Then the (public) key
-- travels inside the web address instead, which Supabase accepts too.
local keyInUrl = false

local function headerWasLost(sent, response)
	if not sent then
		local lower = string.lower(tostring(response))
		return string.find(lower, "header", 1, true) ~= nil and string.find(lower, "not enabled", 1, true) == nil
	end
	if type(response) == "table" and tonumber(response.StatusCode) == 401 then
		return string.find(string.lower(tostring(response.Body or "")), "no api key", 1, true) ~= nil
	end
	return false
end

local function request(pathAndQuery, what)
	local url, key = readSettings()
	local web = url .. pathAndQuery
	local headers = { ["Accept"] = "application/json" }
	if keyInUrl then
		web = web .. (string.find(pathAndQuery, "?", 1, true) and "&" or "?") .. "apikey=" .. HttpService:UrlEncode(key)
	else
		headers["apikey"] = key
		if string.sub(key, 1, 3) == "eyJ" then
			headers["Authorization"] = "Bearer " .. key -- old-style (JWT) keys also need this header
		end
	end

	local sent, response = pcall(function()
		return HttpService:RequestAsync({ Url = web, Method = "GET", Headers = headers })
	end)
	if not keyInUrl and headerWasLost(sent, response) then
		keyInUrl = true
		Util.log("Roblox did not pass the apikey header on, so the key is now sent inside the web address instead. That is fine for a publishable key.")
		return request(pathAndQuery, what)
	end
	if not sent then
		return explainThrown(response)
	end
	if type(response) ~= "table" then
		return failure("network", "The web request returned nothing.")
	end
	if response.Success ~= true then
		local result = explainStatus(tonumber(response.StatusCode) or 0, response.Body, what)
		local wait = tonumber(headerValue(response.Headers, "retry-after"))
		if wait then
			result.retryAfter = wait
		end
		return result
	end

	local parsed, value = pcall(function()
		return HttpService:JSONDecode(response.Body)
	end)
	local isList = parsed and type(value) == "table"
	if isList then
		for key in pairs(value) do
			if type(key) ~= "number" then
				isList = false -- an object like {"message": ...} is not a list of rows
				break
			end
		end
	end
	if not isList then
		return failure("other", "Supabase sent something that is not a list. Is SupabaseUrl your project address?", response.StatusCode)
	end
	return { ok = true, status = response.StatusCode, data = value }
end

-- Tiny request (a few bytes): "has anything changed?" Needs 1-database/04-city-version.sql.
-- Returns { version, total, maxPlot }  or  nil, problem
function Client.fetchVersion()
	local res = request("/rest/v1/public_city_version?select=total,max_plot,version", "public_city_version")
	if not res.ok then
		return nil, res
	end
	local row = res.data[1]
	if type(row) ~= "table" or type(row.version) ~= "string" then
		return nil, failure("other", "public_city_version answered in an unexpected shape.", res.status)
	end
	return { version = row.version, total = tonumber(row.total) or 0, maxPlot = tonumber(row.max_plot) or 0 }
end

-- Downloads every visible follower (page by page).  Returns a list of rows  or  nil, problem
function Client.fetchFollowers()
	local all = {}
	local after = 0
	for _ = 1, MAX_PAGES do
		local path = "/rest/v1/public_followers?select=" .. COLUMNS
			.. "&plot_number=gt." .. string.format("%d", after)
			.. "&order=plot_number.asc&limit=" .. string.format("%d", PAGE_SIZE)
		local res = request(path, "public_followers")
		if not res.ok then
			return nil, res
		end
		local rows = res.data
		for _, row in ipairs(rows) do
			all[#all + 1] = row
		end
		if #rows < PAGE_SIZE then
			return all
		end
		local last = rows[#rows]
		if type(last) ~= "table" or type(last.plot_number) ~= "number" then
			return nil, failure("other", "A page of followers had no plot numbers.", res.status)
		end
		after = math.floor(last.plot_number)
	end
	Util.warn(string.format("Downloaded %d followers (the maximum in one sync). Followers beyond that are not shown.", #all))
	return all
end

return Client
