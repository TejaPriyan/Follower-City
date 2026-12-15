> **Where this file comes from.** It is a Markdown copy of the guide the previous assistant (Claude) wrote for the owner, originally a Claude Doc (https://claude.ai/artifact/UmMrqiNh3WoNbNhYsD2t5v, revision 12, exported 2026-12-08). In this guide "I" means that assistant. **From now on this copy is the one to maintain.** Keep it in step with the scripts' Output messages (see `AGENTS.md`).
>
> **Added at hand-off:** before the game is made public two Roblox-rule questions must be answered (Instagram names on signs, and Roblox's text filter). They are explained in `HANDOFF.md` section 12 (R1 and R2) and in `START-HERE.md`. Nothing in this guide has been run in real Roblox Studio yet.

# Follower City: testing checklist and troubleshooting guide

Use this after you install the Phase 4 file. It lists what to set once, what to test, how to try 1,000 houses on your own phone, what every Output message means, and how to fix the problems people hit most. Nothing here was run in real Roblox Studio while it was written, so your first Play test is the real test: tick the boxes in order and note anything that differs.

## Launch checklist

Do these once, in this order. Each one stops a common problem before it starts.

- [ ] **Install the game file.** In Studio, open the Explorer, delete the old `Main` script inside `ServerScriptService`, then right-click `ServerScriptService`, choose Insert from File, and pick `FollowerCity-Phase4.rbxmx`. You should see one `Main` script containing 14 modules (Config, Util, SupabaseClient, CityLayout, HouseBuilder, FollowerSync, HouseInteraction, Characters, PlayerHomes, Districts, DayNight, FollowerBoard, ClientSettings, StressTest) and a `FollowerCityGui` item.
- [ ] **Paste your two Supabase values.** Open `Main` > `Config`. Put your project URL in `SupabaseUrl` and the PUBLISHABLE key (it starts with `sb_publishable_`) in `SupabasePublishableKey`. Never a secret or service_role key; the game refuses it and prints a STOP warning.
- [ ] **Allow web requests.** File > Experience Settings > Security > turn on Allow HTTP Requests > Save. Without it the game cannot read your followers.
- [ ] **Turn streaming on.** Click `Workspace` in the Explorer. In Properties set `StreamingEnabled` to on, `ModelStreamingBehavior` to Improved and `StreamOutBehavior` to Opportunistic. Keep `StreamingMinRadius` at 64; `StreamingTargetRadius` of about 512 is a good start. Scripts cannot change these, so only you can. Streaming is what lets 500+ houses run on a phone: each device only loads the houses near it.
- [ ] **Keep the test switches off.** `Config.FakeFollowers` and `Config.PretendFollowerCount` must both be `0` before real players join. The game prints a loud TEST MODE warning when they are not.
- [ ] **Music is optional.** Leave `MusicId` and `NightMusicId` empty for a silent city. To add music, see Everyday tasks below.
- [ ] **Run the SQL files.** In Supabase > SQL Editor you ran `01-tables.sql`, `02-security.sql`, `03-test-data.sql` (optional test followers) and `04-city-version.sql` (makes the game download far less data).
- [ ] **Switch off public sign-ups.** In Supabase open Authentication > Sign In / Providers > User Signups and turn off "Allow new users to sign up", so strangers cannot register extra accounts on your project.
- [ ] **Publish.** File > Publish to Roblox. Servers that are already running keep the old version, so after every update open the Creator Hub > Creations > your experience > Server Management and restart servers. Tick "Restart only servers with outdated versions"; players are moved to new servers running the latest version.
- [ ] **Check the keys one last time.** Open `Main` > `Config` and the website's `config.js`. The key in both must start with `sb_publishable_`. A key that starts with `sb_secret_`, or that Supabase labels `service_role`, is the wrong one: replace it. The game and the website both refuse such a key and say so.

## Testing checklist

Run these in order. Each line says what to do and, after the arrow, what you should see. If a line fails, find its message in the sections below.

### 1. Website and database (3 minutes)

- [ ] Open your website and sign in with the admin account → the page shows a follower counter and the list "Everyone in the city".
- [ ] Under "Add a follower" type an Instagram name such as `test.one`, leave the Roblox username empty, pick a house style, press Add follower → the name appears in the list with the next free plot number, and the counter goes up by one.
- [ ] Press Hide on that row → the row says Hidden, the counter drops and a note says "1 hidden, not counted". Press Show → it comes back.
- [ ] Type the same name again → "That Instagram name is already in the city."
- [ ] Under "Add many at once" paste three names, one per line → the preview counts them and the button says "Add 3 followers".
- [ ] Sign out and sign in with a wrong password → "Wrong email or password."

### 2. The game in Studio

Press Play in Studio and open the Output window (View > Output).

- [ ] Output shows `[Follower City] Follower City is starting...` then `City ready: 120 plots (5 rings).` then `Day and night: one whole day takes 18 real minutes (12 day, 6 night). The game starts at 14:00.` then `Checking Supabase about every 45 seconds.` then `Synced with Supabase: N houses (added N, updated 0, removed 0).` → N is the number of visible followers. Orange warnings mean something needs fixing: see the message table.
- [ ] You start in the town square, facing the welcome sign ("FOLLOWER CITY"). Walk out → every follower has a house with a name sign (`@name`) and a character beside it. Signs only show within 140 studs of you.
- [ ] Click a house or a character → an info card shows the Instagram name, the date joined and the plot number, and nothing else.
- [ ] In the website add a new follower. Within about a minute → a new house appears on the next free plot, everybody sees "Welcome, @name! The city now has N followers.", and the board number counts up.
- [ ] Hide that follower in the website. Within about a minute → the house, sign and character disappear and the board number drops by one.
- [ ] Add a follower whose Roblox username is a real account → after a short wait their character looks like that avatar. A wrong Roblox name gives a plain character and one orange line: "Could not load the Roblox avatar of @name ...".

### 3. Day, night, board, districts and music

- [ ] **Night quickly.** In Config set `StartHour = 17.5` and `DayMinutes = 2`, press Play → within about 15 seconds the sky turns blue, the windows and street lamps light up, and the board glows. Set them back to `14` and `12` afterwards.
- [ ] **Board.** Stand at the spawn and look up → a wide dark board with a green frame shows FOLLOWERS, the count, a progress bar and a line such as "Beach district opens at 100 followers - 95 to go". Walk round to the back → the same board reads correctly from behind.
- [ ] **Districts.** Set `PretendFollowerCount = 100` and press Play → Output prints a PretendFollowerCount warning and "Beach district is open (100 followers)." and a beach appears at the edge of the city. Try 500 (Hill) and 1000 (Park). Set it back to `0` when done.
- [ ] **Music (only if you added a number).** Press Play → music fades in softly after a few seconds and a MUSIC: ON button sits at the top right. Press it → it switches to MUSIC: OFF and the sound stops at once. An unusable number prints "The music N could not be loaded ...".
- [ ] **Phone screen shape.** In Studio's Test tab use the device emulator to see how the info card and buttons fit a phone screen. It shows layout only; it cannot measure speed. Speed is tested on a real phone: see the next section.

### 4. Privacy and safety

- [ ] Click ten houses → no real names, only the Instagram name, date and plot. A Roblox username never appears on a sign, the board or a welcome message.
- [ ] Hide someone and wait a minute → they vanish from the game. Hidden followers are never sent to the game.
- [ ] In Studio open `Main` > `Config` and look at `SupabasePublishableKey` → the key starts with `sb_publishable_`. Do the same in the website's `config.js` → it also starts with `sb_publishable_`. If a key starts with `sb_secret_`, the game prints a STOP line and the website shows its Setup needed page instead of the login: replace it with the publishable key.
- [ ] `Config.FakeFollowers` and `Config.PretendFollowerCount` are `0` and `Config.ShowStats` is `false` before you publish.

## Phone stress test

The `FakeFollowers` switch adds pretend houses to your city, so you can see how a real phone copes with 600 or 1,200 houses before you have that many followers. Nothing is written to Supabase: the pretend houses exist only in the running game. Each house is about 51 parts, so 600 houses are roughly 31,000 parts. Streaming makes that workable, because a phone only holds the part of the city around it. I could count parts but not measure frame rate here, so your phone gives the real answer.

1. Keep the experience private while you test, so no visitor meets pretend houses.
2. In `Config` set `FakeFollowers = 600`. The stats box appears by itself; `ShowStats = true` shows it without the test too.
3. Press Play in Studio first. Output prints an orange `TEST MODE: Config.FakeFollowers is 600 ...` warning, then `Stress test: 605 houses (31,056 parts, about 51 per house), city about 1,524 x 1,524 studs.` (the exact numbers depend on your real followers). Wait for the `Characters ready` line.
4. File > Publish to Roblox, then restart servers (Creator Hub > Creations > your experience > Server Management).
5. On your phone open the Roblox app, sign in with the same account and open your experience. If you cannot find it, type `https://www.roblox.com/games/` followed by your Place ID (Creator Hub > your experience > Places) into the phone's browser and press Play.
6. Read the box in the bottom left corner while you walk for two minutes: the square, along a street, out to the edge of the city.
7. Repeat with `FakeFollowers = 1200` to open all three districts.
8. Finish: set `FakeFollowers` back to `0` (and `ShowStats` to `false`), publish, and restart servers.

### Reading the box

| Line | Meaning | Good sign |
| --- | --- | --- |
| TEST MODE: 600 pretend houses | The stress test is on | Orange line only while testing |
| FPS 58 (lowest 52) | Frames per second now, and the lowest in the last 10 seconds | Green is 45 or more, gold 30 to 44, red below 30 |
| Houses loaded: 120 of 605 | Houses your device holds right now, out of all houses | A much smaller first number means streaming works |
| Streaming: ON (good) | Whether Workspace streaming is on | ON. If it says OFF, turn it on (see the Launch checklist) |

### What to change after the test

| Lowest FPS on your phone | What it means | Change, one step at a time, then test again |
| --- | --- | --- |
| 45 or more | Smooth | Nothing |
| 30 to 44 | Playable but heavy | `CharacterAnimationDistance` from 160 to 100, then `MobileAnimationFactor` from 0.6 to 0.4 |
| Below 30 | Too heavy for that phone | Set Workspace `StreamingTargetRadius` to 300, then `ShowCharacters = false` to keep houses only |
| Short stutter at sunset | The city restyles every window and lamp when night starts | `DayCycle = false` and pick a fixed `StartHour` |

Two more facts help when you read the numbers. Characters farther than `CharacterAnimationDistance` studs from the camera (96 studs on phones by default) stand still to save battery, which is why a far character can look stiff. The most the test allows is 3,000 pretend houses; a larger number is cut to 3,000 with a warning.

## What the Output messages mean

Every line from the game starts with `[Follower City]`. Plain lines are information; orange lines are warnings that say what to fix. Messages that begin with the name of a screen part (for example "The music ... could not be loaded") come from a player's own screen and show in that player's Output or developer console (F9). Numbers in the examples change with your city.

### Normal lines

| Message | What it means |
| --- | --- |
| `Follower City is starting...` | The game script started. |
| `City ready: 120 plots (5 rings).` | Streets, town square and empty plots are built. |
| `Day and night: one whole day takes 18 real minutes (12 day, 6 night). The game starts at 14:00.` | The clock runs. Set by `DayMinutes`, `NightMinutes`, `StartHour`. |
| `Day and night: the time stays at 14:00 (DayCycle is false).` | Time is frozen at `StartHour`. |
| `Checking Supabase about every 45 seconds.` | The check interval, from `SyncIntervalSeconds` (30 to 60). |
| `Synced with Supabase: 5 houses (added 5, updated 0, removed 0).` | The houses now match your database. Updated means a style or name changed; removed means hidden or deleted. |
| `The city grew: it now has 200 plots.` | A new ring of plots was added because fewer than `PlotsAhead` free plots were left. |
| `Characters ready: 0 with a real Roblox avatar, 5 plain.` | Characters stand beside the houses. Plain means the default look (no Roblox name yet, or still loading). It prints at most every 20 seconds and may add "N will be tried again later". |
| `Beach district is open (100 followers).` | A milestone district opened. Hill and Park work the same way. |
| `The city grew, so the Beach district moved outward.` | The district moved to stay beyond the last plots. |
| `Beach district closed (fewer than 100 followers now).` | Followers dropped below the milestone (for example after hiding people). |
| `Music: day 1234567890, night (same as day), volume 0.3. Players can switch it off with the MUSIC button.` | Your music numbers were accepted. |
| `Supabase is answering again.` | A problem that was reported has passed. |
| `Checked Supabase: nothing changed.` | Only shown when `Config.Debug` is true. |
| `Stress test: 605 houses (31,056 parts, about 51 per house), city about 1,524 x 1,524 studs.` | Only while `FakeFollowers` is on. |

### Warnings and what to do

| Message starts with | Cause | What to do |
| --- | --- | --- |
| `Open Main > Config and paste your Supabase project URL` | `SupabaseUrl` is still the placeholder | Paste the URL from Supabase (https://abcdefghijkl.supabase.co). |
| `SupabaseUrl in Config must start with https://` | The URL has extra parts or no https | Use only the project address. |
| `Open Main > Config and paste your Supabase PUBLISHABLE key` | The key is still the placeholder | Paste the key that starts with `sb_publishable_`. |
| `STOP: the key in Config is a SECRET key` | A secret or service_role key was pasted | Replace it with the publishable key. Remove the secret key from Config, and rotate it in Supabase if it was ever shared. |
| `The empty city is built, but no followers can load until this is fixed` | Follows any of the four lines above | Fix the value, then press Play again. |
| `Web requests are switched OFF for this game` | HTTP requests are not allowed | File > Experience Settings > Security > Allow HTTP Requests > Save, then Play again. |
| `Supabase refused the key (HTTP 401` or `403)` | Wrong or partly copied key | Copy the whole publishable key again. |
| `Supabase could not find '...' (HTTP 404)` | The SQL files were not run, or the URL is wrong | Run `01` to `04` in Supabase > SQL Editor, in order. Check `SupabaseUrl`. |
| `Supabase says we are asking too often (HTTP 429)` | Too many requests | The game slows down by itself. If it repeats, set `SyncIntervalSeconds = 60`. |
| `Supabase had a problem on its side (HTTP 5xx)` / `Supabase did not answer in time` | Supabase is busy or unreachable | Nothing to do. The city stays as it is and the game tries again. |
| `Could not reach Supabase (...). Check SupabaseUrl in Config.` | The address cannot be reached | Check the URL for typos. |
| `Tip: run 1-database/04-city-version.sql in Supabase` | The small version view is missing | Run that file. The game works without it but downloads more data. |
| `Downloaded 50000 followers (the maximum in one sync)` | More than 50,000 visible followers in the database | The sync page cap was reached; contact your assistant to raise `MAX_PAGES` if your city exceeds 50,000. |
| `Plot 7 is already taken, so @name was skipped.` | Two followers share one plot | Hide one of them in the website and add them again. |
| `Could not build the house for @name: ...` | One house failed to build | The other houses are fine. If it repeats, copy the whole line. |
| `A listener failed: ...` | One feature failed on one update | The city keeps running. Copy the whole line if it repeats. |
| `Could not load the Roblox avatar of @name (...)` | Wrong Roblox username, or Roblox is busy | A plain character stands there and the game retries on its own. Fix the name in the website if it is wrong. |
| `Could not make the plain default character` / `A character could not be made` | Roblox's avatar service had a problem | It retries by itself. |
| `Characters are turned off in Config` | `ShowCharacters = false` | Intended. Set it to `true` for characters. |
| `The item FollowerCityGui is missing inside Main` | The screen part was deleted | Insert the `.rbxmx` file again. |
| `The Beach district could not be built` / `could not be moved` | A district failed to build | Other districts are fine. Copy the whole line. |
| `PretendFollowerCount is 100: the districts open as if you had that many followers` | Test switch is on | Set it back to `0`. |
| `The day and night clock had a problem` | The clock loop hit an error | Set `DayCycle = false` to freeze the time, and copy the line. |
| `The big board could not be built because the city is not ready` | The town square is missing | Insert the `.rbxmx` file again. |
| `Config.MusicId is ignored` / `Config.NightMusicId is ignored` | The text has no usable sound number | Type the number in quotes, like `"1234567890"`. |
| `TEST MODE: Config.FakeFollowers is 600` | The stress test is on | Set it back to `0` before real players visit. |
| `Config.FakeFollowers is 5000, but the most the test allows is 3000` | Number too big | Nothing; it uses 3000. |
| `StreamingEnabled is OFF in Workspace` | Streaming is off | Turn it on (see the Launch checklist). |
| `The message channel was not found` / `The info-card channel was not found` | The server part did not start on this server | Look for an earlier orange line in the server Output. |
| `A character's idle animation could not be loaded` | Roblox did not load the idle animation | Characters stand still. Nothing else breaks. |
| `The music 123 could not be loaded` | Wrong number, or the sound is not allowed in your experience | Try another sound from the Creator Store (see Everyday tasks). |
| `The settings from the server did not arrive` | The server did not publish its settings in time | Rejoin. If it repeats, check the server Output for errors. |
| `... stopped working: ...` | One screen part hit an error and stopped | Copy the whole line; the other parts keep running. |

## Problems you can see

First open the Output window and read the first orange line: most problems explain themselves there (see the table above). If Output is clean, find what you see below.

### In the game

| What you see | Most likely cause | Fix |
| --- | --- | --- |
| Only an empty city, no houses | The game cannot read Supabase | Read the first orange Output line. Usual causes: the two values in `Config`, Allow HTTP Requests off, or the SQL files not run. |
| Houses show in Studio but not in the published game | Not published, or old servers are still running | File > Publish to Roblox, then Creator Hub > Creations > your experience > Server Management > restart servers. |
| A new follower is not there after two minutes | Not checked yet, hidden, or an old server | The game checks every 30 to 60 seconds. Look for `Synced with Supabase ... added 1`. Check the website row says "In the city". Restart servers. |
| A hidden follower still has a house | The server has not checked yet, or it is an old server | Wait a minute. If it stays, restart servers. |
| Two houses on one plot | The same plot number is used twice | The Output says `Plot N is already taken`. Hide one follower in the website and add them again. |
| Houses pop in and out while you walk | Streaming at work | Normal: your device only holds houses near you. A larger `StreamingTargetRadius` loads more, at a cost in speed. |
| `Houses loaded: 120 of 605` looks like houses are missing | Streaming at work | Normal. The first number is what your device holds right now. |
| Name signs are blank or missing | You are more than 140 studs away | Walk closer. Signs only draw near you, to save speed. |
| Characters stand stiff with arms out | They are farther than the animation distance (160 studs, 96 on phones), or the idle animation did not load | Walk closer. If it happens close up, look for `A character's idle animation could not be loaded`. |
| A character looks plain, not like the follower | No Roblox username, a wrong one, or still loading | Fix the Roblox username in the website. The game retries by itself and prints `Characters ready` when done. |
| No characters at all | `ShowCharacters` is false, or they are still being made | Set `ShowCharacters = true`. Big cities need a minute. |
| Studio starts slowly with many followers | Houses are built a few at a time | `BuildsPerStep` (default 4) controls it. About a minute for 1,000 houses is normal. |

### Districts, board, day and night, music

| What you see | Most likely cause | Fix |
| --- | --- | --- |
| A district is missing | Not enough visible followers yet | Beach opens at 100, Hill at 500, Park at 1,000 visible followers. Hidden followers do not count. Test with `PretendFollowerCount`, then set it back to `0`. |
| The board number differs from the website | Different counting moments | The board counts followers shown in the city and updates within about a minute. It includes pretend houses while `FakeFollowers` is on. |
| No board above the square | Switched off or not built | `ShowBoard = true`. Look for `The big board could not be built`. |
| No welcome message | Messages are only for followers who arrive while the game is running | Add a follower while the game runs. Check `WelcomeMessages = true`. |
| It never gets dark | The clock is frozen | `DayCycle = true`. A whole day is `DayMinutes` + `NightMinutes` (12 + 6 minutes by default). |
| Night is too dark | The soft blue glow is off | `BrighterNights = true`. |
| No music | No number, music switched off, or the sound failed | Fill `MusicId`. The top right button must say MUSIC: ON. Look for `The music N could not be loaded`. Check the device volume. |
| Music is too loud or too quiet | Volume setting | `MusicVolume` between 0.2 and 0.4 suits background music. |
| Lag or low frame rate on a phone | Too many parts or moving characters | Run the Phone stress test and follow its table. |

### On the website

| What you see | Fix |
| --- | --- |
| "Setup needed" instead of the login | Put your two Supabase values into `config.js` and publish the website again. |
| "Wrong email or password." | Use the account you made in Supabase > Authentication > Users. |
| "This login isn't confirmed ..." | Delete that user in Supabase and create it again with Auto Confirm User ticked. |
| "This login isn't the city admin ..." | Sign in with the admin account. If it is that account, run `02-security.sql` again. |
| "The database tables aren't set up yet ..." | Run the SQL files in Supabase > SQL Editor, in order. |
| "That Instagram name is already in the city." | The name exists, possibly hidden. Search for it and press Show. |
| "Your session ended. Sign in again." | Sign in again. |

## Everyday tasks

| Task | Steps |
| --- | --- |
| Add a follower | Website > Add a follower. Type the Instagram name (letters, numbers, dots and underscores, up to 30 characters), optionally their Roblox username (3 to 20 letters, numbers or underscores), pick a house style, press Add follower. The house appears in the game within about a minute. |
| Add many at once | Website > Add many at once. Paste one name per line. Tick "The first name in my list is the newest follower" if you copied from Instagram, so the oldest follower gets the plot nearest Old Town. Check the preview, then press the Add button. |
| Hide someone who asks | Website > search their name > Hide. The house, sign and character vanish within about a minute and the person is never sent to the game. Show brings them back with the same plot. |
| Change a Roblox name or house style | Website > Edit > Save changes. The plot stays the same and the game rebuilds that house within a minute. |
| Remove someone for good | Website > Delete. This cannot be undone; Hide keeps the record and is usually better. |
| Update the game with a new file | Delete the old `Main` in `ServerScriptService`, Insert from File with the new `.rbxmx`, paste your URL and publishable key into `Config` again (a new file has the placeholders), File > Publish to Roblox, then restart servers in the Creator Hub (Server Management). |
| Change the milestones | Change `BeachAt`, `HillAt`, `ParkAt` in `Config`. The website's progress line has its own copy of 100, 500 and 1,000 in `app.js` (`MILESTONES`); change both so they agree. |
| Add music | In the Creator Store (or Studio's Toolbox, Audio), pick a free track, open it and copy its Asset ID (a long number). Paste it into `Config.MusicId` in quotes, for example `"1234567890"`. Optionally put another track in `NightMusicId`. Keep `MusicVolume` around 0.3. Publish and test. If Output says the music could not be loaded, pick another track: some sounds are not allowed in every experience. |
| Change the sign and board words | `WelcomeTitle`, `WelcomeLine` (the welcome sign), `BoardTitle` (the word above the number), `SignPrefix` (the character before each name). |
| Switch a feature off | `ShowBoard`, `ShowCharacters`, `WelcomeMessages`, `DayCycle` and `HighlightOwnHouse` each take `false`. |
| Replace a Supabase key | In Supabase open Project Settings > API Keys and follow its steps to create or rotate the key. Put the new publishable key in `Config.SupabasePublishableKey` and in the website's `config.js`, publish both, then remove the old key. |
| Keep a backup of your followers | Supabase > Table Editor > `followers` > export to CSV. |

## Settings cheat sheet

Every setting lives in `Main` > `Config`. Values outside the safe range are cut back to the nearest allowed value, so a typo cannot break the game. Change one thing at a time, then press Play.

| Setting | What it does | Default | Safe range |
| --- | --- | --- | --- |
| `SupabaseUrl` | Your project address | placeholder | `https://abcdefghijkl.supabase.co` |
| `SupabasePublishableKey` | The PUBLISHABLE key, never a secret key | placeholder | starts with `sb_publishable_` |
| `SyncIntervalSeconds` | How often the game checks for changes | 45 | 30 to 60 |
| `StartingPlots` | Plots at the start, rounded up to whole rings | 100 | 100 or more |
| `PlotsAhead` | A new ring is added when fewer free plots are left | 20 | 10 to 60 |
| `OldTownRings` | Rings around the centre with cobblestone sidewalks | 2 | 0 to 4 |
| `LotSize`, `SidewalkWidth`, `StreetWidth`, `OuterMargin` | Sizes in studs | 40, 2, 12, 160 | change only if you know why |
| `SignPrefix` | Text before each name on the signs | `@` | `""` for none |
| `WelcomeTitle`, `WelcomeLine` | Words on the welcome sign | FOLLOWER CITY, Follow to get your own house! | short text |
| `ShowCharacters` | Characters beside the houses | `true` | `false` = houses only |
| `AvatarLoadsAtOnce` | Roblox avatars loaded at the same time | 2 | 1 to 4 (lower is gentler) |
| `CharacterAnimationDistance` | Characters farther than this many studs from the camera stand still | 160 | 100 to 200 |
| `InfoPanelDistance` | How close a player must be to click a house | 200 | 50 to 300 |
| `SpawnAtOwnHouse` | A player whose Roblox name matches a follower starts at their house | `true` | `true` or `false` |
| `HighlightOwnHouse` | A gold outline around that player's house | `true` | `true` or `false` |
| `BeachAt`, `HillAt`, `ParkAt` | Visible followers needed for each district | 100, 500, 1000 | any positive numbers, in that order |
| `PretendFollowerCount` | TEST ONLY: opens districts as if you had that many followers | 0 | 0 outside tests |
| `DayCycle` | Time passes (true) or stays at `StartHour` (false) | `true` | `true` or `false` |
| `DayMinutes` | Real minutes from 6 am to 6 pm | 12 | 1 to 120 |
| `NightMinutes` | Real minutes from 6 pm to 6 am | 6 | 1 to 120 |
| `StartHour` | Time of day when the game starts | 14 | 0 to 24 |
| `BrighterNights` | A soft blue night glow so players can still see | `true` | `true` or `false` |
| `MusicId`, `NightMusicId` | Asset ID of the day and night music | `""` | a long number in quotes, or empty |
| `MusicVolume` | How loud the music is | 0.3 | 0 to 1 (0.2 to 0.4 for background) |
| `ShowBoard` | The big follower board above the square | `true` | `true` or `false` |
| `BoardTitle` | The word above the number on the board | FOLLOWERS | short text |
| `WelcomeMessages` | "Welcome, @name!" message when a follower gets a house | `true` | `true` or `false` |
| `FakeFollowers` | TEST ONLY: pretend houses for the phone stress test | 0 | 0 outside tests, up to 3000 |
| `ShowStats` | The small frame-rate box on every screen | `false` | `true` while testing |
| `MobileAnimationFactor` | Phones animate characters only within this share of `CharacterAnimationDistance` | 0.6 | 0.2 to 1 |
| `BuildsPerStep` | Houses built before the server takes a short breather | 4 | 1 to 10 |
| `Debug` | Print a line at every check | `false` | `true` only when hunting a problem |

### Settings you change in Studio, not in Config

Click `Workspace` in the Explorer and use the Properties window. Scripts cannot change these.

| Property | Set it to | Why |
| --- | --- | --- |
| `StreamingEnabled` | on | Each device loads only the houses near it, which is what lets 500+ houses run on a phone |
| `ModelStreamingBehavior` | Improved | Streams whole models smoothly |
| `StreamOutBehavior` | Opportunistic | Frees far parts when a device is short of memory |
| `StreamingMinRadius` | 64 (leave as is) | Parts this close are always loaded |
| `StreamingTargetRadius` | about 512 | How far Roblox tries to load. Roblox's own default is 1024, which loads a lot of houses in a dense city. 512 is a good start; use 300 for slow phones |

The settings above were checked against Roblox's documentation; the game itself could only be exercised in a simulator while this was written, so confirm the streaming values in your own Studio.

## Sources

- [Roblox Creator Hub: Instance streaming](https://create.roblox.com/docs/workspace/streaming)
- [Roblox Developer Forum: Revamped Server Restarts and Server Management](https://devforum.roblox.com/t/revamped-server-restarts-and-server-management/4537709)
- [Roblox Developer Forum: Introducing Server Management](https://devforum.roblox.com/t/introducing-server-management/3941907)
- [Roblox Creator Hub: Sound class reference](https://create.roblox.com/docs/reference/engine/classes/Sound)
- [Roblox Creator Hub: Workspace class reference](https://create.roblox.com/docs/reference/engine/classes/Workspace)
