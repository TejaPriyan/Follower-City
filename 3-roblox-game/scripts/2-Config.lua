--[[
FOLLOWER CITY  -  Config
TYPE: ModuleScript      NAME: Config      PARENT: Main (the Script inside ServerScriptService)

This is the ONLY script you ever need to edit.
Change the two Supabase values in section 1. Leave everything else as it is.
]]

local Config = {}

----------------------------------------------------------------------
-- 1) YOUR TWO SUPABASE VALUES (you saved them in 0-notes.txt)
--    Keep the quote marks. Use the PUBLISHABLE key only.
--    NEVER paste a "secret" or "service_role" key anywhere in this game.
----------------------------------------------------------------------
Config.SupabaseUrl = "PASTE-YOUR-PROJECT-URL-HERE"                 -- looks like https://abcdefghijkl.supabase.co
Config.SupabasePublishableKey = "PASTE-YOUR-PUBLISHABLE-KEY-HERE"  -- looks like sb_publishable_xxxxxxxx

----------------------------------------------------------------------
-- 2) HOW OFTEN THE GAME LOOKS FOR CHANGES (seconds, allowed range 30 to 60)
----------------------------------------------------------------------
Config.SyncIntervalSeconds = 45

----------------------------------------------------------------------
-- 3) THE CITY (the defaults are good, change them later if you like)
----------------------------------------------------------------------
Config.StartingPlots = 100    -- the city starts with at least this many plots (rounded up to whole rings)
Config.PlotsAhead = 20        -- a new ring of plots is added when fewer than this many free plots are left
Config.OldTownRings = 2       -- the first 2 rings around the center are "Old Town" (cobblestone sidewalks)
Config.LotSize = 40           -- width of each lawn, in studs
Config.SidewalkWidth = 2      -- sidewalk around each lawn
Config.StreetWidth = 12       -- width of the streets between plots
Config.OuterMargin = 160      -- grass around the outside of the city
Config.SignPrefix = "@"       -- shown before each name on the signs ("" for no prefix)
Config.WelcomeTitle = "FOLLOWER CITY"                  -- big text on the welcome sign in the town square
Config.WelcomeLine = "Follow to get your own house!"  -- small text under it

----------------------------------------------------------------------
-- 4) CHARACTERS NEXT TO THE HOUSES
----------------------------------------------------------------------
Config.ShowCharacters = true             -- false = houses only, no characters
Config.AvatarLoadsAtOnce = 2             -- how many Roblox avatars the server loads at the same time (1 to 4). Lower = gentler on Roblox
Config.CharacterAnimationDistance = 160  -- characters further than this many studs from the camera stand still (saves battery on phones)
Config.InfoPanelDistance = 200           -- how close a player must be to click a house or a character (in studs)

----------------------------------------------------------------------
-- 5) PLAYERS WHO ARE FOLLOWERS
----------------------------------------------------------------------
Config.SpawnAtOwnHouse = true            -- a player whose Roblox name matches a follower starts next to their own house
Config.HighlightOwnHouse = true          -- ...and sees a glowing outline around it

----------------------------------------------------------------------
-- 6) MILESTONE DISTRICTS (they open by themselves when this many followers have a house)
----------------------------------------------------------------------
Config.BeachAt = 100
Config.HillAt = 500
Config.ParkAt = 1000
Config.PretendFollowerCount = 0          -- TESTING ONLY: type 100, 500 or 1000 to open a district without that many followers. Set it back to 0 afterwards!

----------------------------------------------------------------------
-- 7) DAY AND NIGHT
--    The sun and moon move by themselves. At night the windows and street lamps light up.
----------------------------------------------------------------------
Config.DayCycle = true        -- true = time passes. false = it stays at StartHour all the time
Config.DayMinutes = 12        -- how many REAL minutes the day lasts (6 in the morning until 6 in the evening). 1 to 120
Config.NightMinutes = 6       -- how many REAL minutes the night lasts (6 in the evening until 6 in the morning). 1 to 120
Config.StartHour = 14         -- the time of day when the game starts: 0 to 24. 14 = 2 pm, 22 = 10 pm
Config.BrighterNights = true  -- true = a soft blue glow at night, so players can still see the city. false = pitch dark

----------------------------------------------------------------------
-- 8) MUSIC (OPTIONAL)
--    Paste the number (Asset ID) of a sound. How to find one is explained in the guide.
--    Leave the quotes empty ("") for no music.
----------------------------------------------------------------------
Config.MusicId = ""           -- music for the daytime, for example "1234567890"
Config.NightMusicId = ""      -- music for the night. Empty = the day music just keeps playing
Config.MusicVolume = 0.3      -- 0 = silent, 1 = loud. Background music sounds nice around 0.2 to 0.4

----------------------------------------------------------------------
-- 9) THE BIG BOARD IN THE TOWN SQUARE
----------------------------------------------------------------------
Config.ShowBoard = true             -- the big board above the town square that counts your followers
Config.BoardTitle = "FOLLOWERS"     -- the word above the number
Config.WelcomeMessages = true       -- a short "Welcome, @name!" message for everybody when a new follower gets a house

----------------------------------------------------------------------
-- 10) SPEED AND TESTING
----------------------------------------------------------------------
Config.FakeFollowers = 0            -- TESTING ONLY: type 600 to add 600 pretend houses and see how your phone copes. Set it back to 0 afterwards!
Config.ShowStats = false            -- true = a small box on the screen with the frame rate and how many houses are loaded
Config.MobileAnimationFactor = 0.6  -- on phones and tablets the characters only move within this share of CharacterAnimationDistance (0.2 to 1)

----------------------------------------------------------------------
-- 11) BEHIND THE SCENES
----------------------------------------------------------------------
Config.BuildsPerStep = 4      -- houses built before the server takes a short breather
Config.Debug = false          -- true = print a line every time the game checks Supabase

return Config
