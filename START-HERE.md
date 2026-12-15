# Follower City - START HERE

You type a new follower's Instagram name into your private website. Within about a minute a house with their name on a sign appears in your Roblox city, with a character standing next to it. This folder is the complete, finished project (Phases 0 to 4), set up so that Google Antigravity can take it over.

The long guide (every Output message, every setting, every fix, how to test on your phone) is here:
https://claude.ai/artifact/UmMrqiNh3WoNbNhYsD2t5v
A copy of it is in this folder: `docs/testing-and-troubleshooting-guide.md`.

## What is in this folder

| Folder or file | What it is |
|---|---|
| `START-HERE.md` | This page. |
| `1-database/` | 5 SQL files for Supabase. Run 01 to 04 in order (and run `05-luxury-styles.sql` once if upgrading an older database to unlock luxury styles 7–9). |
| `2-admin-website/` | Your private admin website (4 small files). |
| `3-roblox-game/FollowerCity-Phase4.rbxmx` | The whole game as ONE file for Roblox Studio. |
| `3-roblox-game/scripts/` | The same code as plain text files, in case you want to read it. You never need to open them. |
| `previews/` | Two drawings of the town square (see the note at the end). |
| `HANDOFF.md`, `AGENTS.md`, `.agents/`, `docs/` | Everything the next assistant (Antigravity) needs: the full description of the project, its rules, a first message to paste, the original brief. You do not need to read these. |
| `tools/` | Automatic checks for the game, the database and the website. For the assistant. |

Phase 4 changed only the Roblox game. The database files and the website files are exactly the ones from Phases 1 and 2, so if those already work for you, leave them alone.

---

## Moving to Google Antigravity (do this next)

1. Unzip this folder. In Antigravity open the `follower-city-handoff` folder itself as your workspace (usually File > Open Folder). The file `AGENTS.md` loads by itself and tells the assistant the rules of this project.
2. Open `docs/KICKOFF-PROMPT.md`, copy the text inside the box and paste it as your first message to the assistant.
3. The assistant will probably ask you to do three or four clicks in Roblox Studio so that it can test the game for you. Roblox Studio has a built-in "MCP server" and Roblox's own page lists Antigravity as a supported tool. Do this on a **copy** of your place: Roblox warns that connected tools can read and change the place that is open.
4. Never give a secret key to anyone or anything. You only ever paste two values yourself: your Supabase project address and the key that starts with `sb_publishable_`.

## Read this before you make the game public

I found two Roblox rule questions that I could not settle. I did not change the game for either one. **Until you have an answer, keep the experience Private.**

1. **Instagram names on signs.** Roblox's Community Standards say you may not "link to, share, or display URLs of any external websites or services", and that other efforts to send players to outside sites are not allowed. They also list "Internet Identifiers such as usernames and handles not linked to Roblox" as personal information that some players may not share. On Roblox's developer forum, experienced developers say an Instagram name could count as a "partial link" and might lead to action against your game or account; no Roblox staff member answered there. I could not find a clear Roblox rule that allows or forbids a plain follower name on a sign. (I read these pages through a tool, so please read the Community Standards yourself.) What to do: ask Roblox Support, and decide whether the signs should show something else, for example the follower's Roblox username. Tell Antigravity what you decide.
2. **Roblox's text filter.** Roblox says that you, the developer, are responsible for filtering text that comes from outside Roblox, for example from a database. The game shows follower names straight from Supabase and does not use Roblox's text filter yet. Ask Antigravity to add it before the game goes public.

---

## A. You already finished Phase 3 (do this)

1. **Open your place in Roblox Studio.** Open the Explorer (View > Explorer).
2. **Delete the old `Main`** script inside `ServerScriptService`.
3. Right-click `ServerScriptService` > **Insert from File** > pick `FollowerCity-Phase4.rbxmx`. You should see one `Main` script with 14 modules and `FollowerCityGui` inside it.
4. Open `Main` > `Config`. The new file has the placeholders again, so paste your two values (you saved them in `0-notes.txt`):
   - `SupabaseUrl`: your project address, like `https://abcdefghijkl.supabase.co`
   - `SupabasePublishableKey`: the key that starts with `sb_publishable_`
   - Never a "secret" or "service_role" key. The game refuses it.
5. **File > Experience Settings > Security > turn on Allow HTTP Requests > Save.** (You did this in Phase 2. Check that it is still on.)
6. **Streaming settings.** Click `Workspace` in the Explorer and set these in the Properties window (scripts cannot change them):
   - `StreamingEnabled` = on
   - `ModelStreamingBehavior` = Improved
   - `StreamOutBehavior` = Opportunistic
   - `StreamingMinRadius` = 64 (leave it)
   - `StreamingTargetRadius` = about 512 (use 300 if phones struggle)

   Streaming is what lets 500+ houses run on a phone: each device only loads the houses near it.
7. Press **Play** and run the 10-minute test below.
8. **File > Publish to Roblox.**
9. **Restart the running servers**, otherwise players keep getting the old version: Creator Hub > Creations > your experience > Server Management, tick "Restart only servers with outdated versions", and restart.

If you have not yet run `1-database/04-city-version.sql` in Supabase (SQL Editor > New query > paste > Run), run it once. It makes the game download far less data. If your database was set up earlier with only house styles 1 to 6, also run `1-database/05-luxury-styles.sql` once to unlock luxury upgrade styles 7 to 9 (Luxury villa, Glass penthouse, Royal palace).

## B. You are starting from zero

1. **Supabase**: create a project. Create ONE admin login first (Authentication > Users > Add user > Create new user, tick "Auto Confirm User"), then switch off public sign-ups (Authentication > Sign In / Providers > User Signups > turn OFF "Allow new users to sign up") so strangers cannot register accounts on your project. Then in the SQL Editor run, in order: `01-tables.sql`, `02-security.sql`, `03-test-data.sql` (optional demo followers), `04-city-version.sql` (and `05-luxury-styles.sql` if upgrading an earlier database from 6 to 9 house styles; it is safe to run anytime).
2. **Your two values**: from your Supabase project settings (Project Settings > API Keys) copy the project URL and the PUBLISHABLE key into `0-notes.txt`.
3. **Website**: paste the two values into `2-admin-website/config.js`, then put the `2-admin-website` folder online (Netlify or GitHub Pages, as in your Phase 1 steps). Open the page and sign in with the admin login.
4. **Game**: follow section A, steps 1 to 9. (In step 2 there is no old `Main` to delete.)

---

## 10-minute test (tick each line)

Press **Play** and open the Output window (View > Output).

- [ ] Output shows `City ready: 120 plots (5 rings).`, then `Day and night: ...`, then `Checking Supabase about every 45 seconds.`, then `Synced with Supabase: N houses ...`
- [ ] You stand in the town square facing the green welcome sign. Look up: a big dark board shows `FOLLOWERS`, the number and a progress bar.
- [ ] Walk out: every follower has a house, a name sign (`@name`) and a character. Click a house: the card shows only the Instagram name, the date and the plot.
- [ ] Add a follower in the website. Within about a minute a house appears on the next free plot, everybody sees `Welcome, @name! The city now has N followers.`, and the board number goes up by one.
- [ ] Press **Hide** on that follower. Within about a minute the house, sign and character disappear and the board number goes down by one.
- [ ] **Night:** in Config set `StartHour = 17.5` and `DayMinutes = 2`, press Play. Within about 15 seconds the sky turns blue and the windows, street lamps and board glow. Set them back to `14` and `12`.
- [ ] **Districts:** set `PretendFollowerCount = 100` and press Play: a beach appears. Try `500` (hill) and `1000` (park). Set it back to `0`.
- [ ] **Music (optional):** put a sound's Asset ID in quotes into `MusicId`, e.g. `"1234567890"`. Music fades in and a MUSIC button appears at the top right. Find a free sound in the Creator Store (Studio's Toolbox > Audio) and copy its Asset ID.

## Try it with many houses on your phone

1. Make the experience private, so no visitor meets pretend houses.
2. In Config set `FakeFollowers = 600` (nothing is written to Supabase). Publish and restart servers.
3. Open the experience on your phone. Read the small box in the bottom-left corner while you walk for two minutes: green FPS (45 or more) is smooth, gold (30 to 44) is playable, red (below 30) is too heavy. "Houses loaded: 120 of 605" is good: it shows streaming at work.
4. Try `FakeFollowers = 1200` too.
5. **Finish:** set `FakeFollowers` back to `0` and `ShowStats` to `false`, publish, restart servers.

If your phone is below 30 FPS: set `StreamingTargetRadius` to 300, then `CharacterAnimationDistance` to 100, then `ShowCharacters = false`. Change one thing at a time.

---

## The 8 most common problems

| What you see | Do this |
|---|---|
| Empty city, no houses | Read the FIRST orange line in Output. Usual causes: the two Supabase values in Config, Allow HTTP Requests off, SQL files not run. |
| Houses in Studio, not in the published game | File > Publish to Roblox, then restart servers (Server Management). |
| New follower missing after two minutes | Look for `Synced with Supabase ... added 1`. Check the website row says "In the city". Restart servers. |
| Hidden follower still has a house | Wait a minute. If it stays, restart servers. |
| Name signs are blank | Walk closer. Signs only draw within 140 studs. |
| Characters stand stiff or look plain | Stiff, maybe with arms out = they are far away (160 studs, 96 on phones) or the idle animation did not load. Plain = no or wrong Roblox username; fix it in the website. |
| No music | Output says `The music N could not be loaded`: pick another sound; some are not allowed in every experience. |
| Website says "Setup needed" | Put your two Supabase values into `config.js` and publish the website again. |

## Rules built in (please keep them)

- Only the PUBLISHABLE key goes into `Config` and `config.js`: it starts with `sb_publishable_`. A key that starts with `sb_secret_`, or that Supabase labels `service_role`, is the wrong one. The game and the website both refuse such a key and say so.
- Keep public sign-ups turned off in Supabase (Authentication > Sign In / Providers > User Signups > turn OFF "Allow new users to sign up") so no extra accounts can be created.
- Only Instagram names are ever shown. Roblox usernames never appear on signs, the board or messages.
- Hide removes a person from the game within about a minute, and hidden people are never sent to the game.
- `FakeFollowers` and `PretendFollowerCount` must be `0` before real players visit. The game prints a loud TEST MODE warning when they are not.

## What I could not check

- **Nothing was run in real Roblox Studio.** I tested the game's logic with 1,405 automatic checks in a program that pretends to be Roblox. Your first Play test is the real test. If anything differs, copy the whole orange line from Output and send it to your assistant.
- **Frame rate on a phone could not be measured here.** The stats box and the `FakeFollowers` test on your own phone are the real check.
- **Roblox's rules about showing Instagram names, and Roblox's text filter** (see "Read this before you make the game public" above). I could not settle either one.
- Characters farther than the animation distance stand still to save battery. I expect them to hold a stiff pose with their arms out, but I have not seen it in Studio.
- At sunset and sunrise the game restyles every window and lamp. With thousands of houses that can cause a short stutter; `DayCycle = false` avoids it.
- Music needs a sound that your experience is allowed to use.
- The pictures in `previews/` were drawn by my own test program, not by Roblox. Roblox's lighting and textures will look different.

## Sources

- Roblox Creator Hub: Instance streaming - https://create.roblox.com/docs/workspace/streaming
- Roblox Developer Forum: Revamped Server Restarts and Server Management - https://devforum.roblox.com/t/revamped-server-restarts-and-server-management/4537709
- Roblox Developer Forum: Introducing Server Management - https://devforum.roblox.com/t/introducing-server-management/3941907
- Roblox Creator Hub: Sound class reference - https://create.roblox.com/docs/reference/engine/classes/Sound
- Roblox Creator Hub: Workspace class reference - https://create.roblox.com/docs/reference/engine/classes/Workspace
- Roblox Creator Hub: Roblox Studio MCP server - https://create.roblox.com/docs/studio/mcp
- Roblox Creator Hub: Text filtering - https://create.roblox.com/docs/ui/text-filtering
- Roblox Community Standards - https://about.roblox.com/community-standards
- Roblox Developer Forum: Can I put my Instagram in my game? - https://devforum.roblox.com/t/can-i-put-my-instagram-in-my-game/1966957
- Google Antigravity: Rules and AGENTS.md - https://antigravity.google/docs/rules.md
