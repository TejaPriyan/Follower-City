# Follower City: hand-off to Antigravity

Written on 2026-12-07 by Claude (Anthropic) for the project owner, who is moving the project to Google Antigravity ("Google Neon", which I understand to be the Gemini 4 Neon model inside Antigravity). This file, `AGENTS.md` and the files under `docs/` hold everything I know about the project. Nothing in the project depends on Claude or on any particular model.

> If "Google Neon" was meant to be Neon, the Postgres hosting company: this project does not use it. The database is Supabase (Postgres). Keep Supabase unless the owner asks for a change.

**How to read this:** sections 0 to 3 tell you what the project is and who you are working for. Section 9 is your first job. Sections 11 to 13 tell you what not to undo, what is risky and what to do next. Sections 6 and 7 are summaries; the full detail is in `docs/DATA-CONTRACT.md` and `docs/GAME-REFERENCE.md`.

## Contents

0. [Status in one page](#0-status-in-one-page)
1. [The owner and how to work with them](#1-the-owner-and-how-to-work-with-them)
2. [The product and its flows](#2-the-product-and-its-flows)
3. [The original brief and where each requirement lives](#3-the-original-brief-and-where-each-requirement-lives)
4. [History: the five phases](#4-history-the-five-phases)
5. [Architecture](#5-architecture)
6. [Data contract (summary)](#6-data-contract-summary)
7. [The Roblox game (summary)](#7-the-roblox-game-summary)
8. [The admin website](#8-the-admin-website)
9. [Not yet verified in Roblox Studio](#9-not-yet-verified-in-roblox-studio)
10. [Test suites](#10-test-suites)
11. [Decisions not to undo](#11-decisions-not-to-undo)
12. [Known limits, risks and open questions](#12-known-limits-risks-and-open-questions)
13. [Backlog](#13-backlog)
14. [Deliverables: what was output](#14-deliverables-what-was-output)
15. [Rebuild and release process](#15-rebuild-and-release-process)
16. [Conventions](#16-conventions)
17. [Sources](#17-sources)

---

## 0. Status in one page

**What it is.** "Follower City" is a private admin website plus a Roblox game. The owner types a new Instagram follower's name (and optionally their Roblox username) into the website. Within 30 to 60 seconds the running Roblox game builds that follower's house on the next free plot of a 3D city, with a name sign and a character (the follower's Roblox avatar, or a default one) standing next to it. Anyone can join the game, walk around, and click a house to see who lives there. The city grows with the follower count.

**State today (2026-12-07).**

* All five phases of the original brief (0 to 4) are built and were delivered to the owner as zip files and a guide (section 14).
* The code is feature-complete against the brief.
* Three offline test suites pass: the Roblox game logic (1,405 checks in 26 sections), the database and its security rules (83 checks, run twice, plus 20 simultaneous inserts), and the admin website (84 checks in a real browser). See section 10.
* **Nothing has been run in real Roblox Studio, against a real Supabase project, or on a real phone by me.** The Roblox suite runs the scripts in a small simulator I wrote (`tools/lua/shim.lua`) that models Roblox as I understand it from the documentation. The owner has not sent me any real-world test result, so assume the real first run has not happened. The project is "complete and simulator-tested, not field-tested".

**Your first job.** Do the first real run (section 9) and fix what differs. **Roblox Studio has a built-in MCP server and its documentation lists Antigravity as a quick-connect client** (section 9, "How to do the first run"). That means you can probably run the game in real Studio yourself, read its Output window, take screenshots and inspect the world, which is the thing I could not do. The owner only has to switch the server on.

**Two Roblox-rule questions must be answered before the game is public** (section 12, R1 and R2):

1. Roblox's rules may not allow showing Instagram names (off-platform handles) in a game. Unresolved.
2. Roblox says developers must filter text that comes from outside Roblox. The game shows follower names from Supabase and does **not** use Roblox's text filter yet.

I did not change the code for either. Both need a decision from the owner and a test in Studio. Until they are settled, tell the owner to keep the experience **Private**.

**Where to start.** `AGENTS.md` (loaded automatically if you open this folder as the workspace root), then this file, then `docs/KICKOFF-PROMPT.md` (a ready first message), then `docs/GAME-REFERENCE.md` and `docs/DATA-CONTRACT.md` when you touch code.

---

## 1. The owner and how to work with them

* **A beginner.** They run an Instagram account and are not a developer. The original instruction was: "You are my senior Roblox + web developer and teacher... I am a beginner, so explain every step simply and give me complete, copy-paste-ready code with no placeholders and no 'add your code here'."
* **Plain English, exact click paths.** Say "Studio > View > Output", not "open the console". Give every step in order. After every change, tell them exactly how to test it.
* **Complete files, never fragments.** If you change a script, give the whole new file or do the change yourself in the project folder and rebuild the single `.rbxmx` they insert (section 15).
* **At most 3 short questions**, and only when you are truly blocked; otherwise choose a sensible default and say which one you chose. (Original rule: "If you need to ask me anything, ask at most 3 short questions and otherwise choose sensible defaults.")
* **Phases and "next".** The original rule was to work in phases and wait for the owner to say "next" before starting each phase. For new features keep working in small steps and wait for "next". For fixes of things that are broken, just fix them.
* **How they write.** Short messages, often in capitals, sometimes with typos ("OHASE 4" meant Phase 4, "AL" meant "all"). Mostly "CONTINUE" or "NEXT". Read them generously. They may be away for hours or days between messages; leave the project in a working state at the end of every session.
* **Never ask for or accept secrets.** The owner only ever needs two values: the Supabase project URL and the **publishable** key (starts with `sb_publishable_`). If they paste anything that starts with `sb_secret_`, or a long key that mentions `service_role`, tell them it is the wrong key, that it must not be shared or put in the game or website, and that they can create a new one in Supabase (Project Settings > API Keys). Never write real keys into any file in this folder.
* **Be honest about what is verified.** The owner trusts what you say. Do not say something works until you have seen it work (in Studio, in a browser, in the tests). Say what you could not check.

---

## 2. The product and its flows

**Privacy promise (from the brief):** only Instagram names are ever shown. Never real names or other personal data. A Hide button removes anyone who asks.

| Flow | What happens |
|---|---|
| **Add a follower** | Owner signs in to the website, types the Instagram name (optional Roblox username, house style or Random), clicks Add. A row is inserted in Supabase; a database trigger gives it the lowest free plot number. The game notices within a minute, builds the house, loads the avatar, shows "Welcome, @name! The city now has N followers." to everybody, and the board number counts up. |
| **Bulk add** | Owner pastes a list (one name per line, or separated by commas or semicolons; `@name` and `instagram.com/name` links are cleaned automatically); names that are already in the city or repeated are skipped; the rest are added in chunks of 100. |
| **Edit** | Changing the name changes the sign. Changing the house style or plot rebuilds the house. Changing the Roblox username swaps the character. |
| **Hide / Show** | Hide sets `hidden = true`. The database stops serving that row to the game, so the house, sign and character disappear within a minute. The plot stays reserved, so Show brings the person back to the same house. |
| **Delete** | Removes the row. The plot is freed and the next new follower takes it. (Use Delete, not Hide, if someone wants their data gone.) |
| **Visitor** | Anyone joins the game, walks around and clicks (taps) a house or character: a small card shows the Instagram name, the date joined, the plot number and the house style. Nothing else. |
| **Follower joins the game** | If a joining player's Roblox name or id matches a follower's, they start next to their own house (every respawn too), see a glowing outline on it and a welcome message. Others start in the town square. |
| **Milestones** | At 100, 500 and 1000 visible followers a beach, a hill and a park open outside the city, announced to everybody. They close again if the count drops below the number (for example after hiding people). |
| **Atmosphere** | Day and night cycle (windows and street lamps glow at night), an optional music slot, a big board above the town square with the follower count and progress to the next milestone. |

---

## 3. The original brief and where each requirement lives

The complete brief is in `docs/original-spec.txt`. The rules at its end, verbatim:

> Keep the Supabase service key private. The game and website may only use the anon key with Row Level Security set up correctly.
> Only show Instagram names, never real names or other personal data. Include a Hide button so I can remove anyone who asks.
> Use only features that work in current Roblox Studio and Luau.
> Work in phases. Wait for me to say "next" before starting each phase.
> After each phase, tell me exactly how to test that it works before moving on.
> If you need to ask me anything, ask at most 3 short questions and otherwise choose sensible defaults.

("anon key" is Supabase's old name for what its dashboard now calls the **publishable** key. Same role.)

| Requirement in the brief | Where it lives | Status |
|---|---|---|
| Table `followers` with the listed columns | `1-database/01-tables.sql` | Done; database suite |
| RLS: anyone reads non-hidden rows through a public view; only the admin writes | `1-database/02-security.sql` | Done; database suite |
| SQL plus steps to create the admin user | `02-security.sql` header, `START-HERE.md` section B, the guide | Done |
| Website login (email and password), only the owner | `2-admin-website/app.js` plus the `admins` table and RLS | Done; browser suite (with a pretend supabase-js) |
| Form: Instagram name, Roblox username (optional), house style or Random | `index.html`, `app.js` | Done; browser suite |
| Bulk add | same | Done; browser suite |
| Table with search, edit, delete, Hide/Show | same | Done; browser suite |
| Live counter and next milestone | same | Done; browser suite |
| Clean, modern design that works on a phone | `style.css` | Done; checked at phone width in a desktop browser, not on a phone |
| Spiral or grid city of plots, 100 to start, growing in rings, Old Town in the center | `5-CityLayout.lua` | Done; simulator and my own preview renderer |
| 6 house styles from Parts; door, windows that glow at night, garden, name sign | `6-HouseBuilder.lua` | Done; simulator and preview renderer; never seen in Studio |
| Auto-sync every 30 to 60 s, rate limits handled, add/update/remove without a restart | `7-FollowerSync.lua`, `4-SupabaseClient.lua` | Done against a fake Supabase in the simulator |
| Characters from the Roblox username, real avatar, idle animation, default fallback, cache, `pcall` | `9-Characters.lua`, `12-CityClient.lua` | Done in the simulator; real Roblox avatar APIs unverified |
| Click a house for a panel | `8-HouseInteraction.lua`, `12-CityClient.lua` | Done in the simulator |
| Matching player spawns near their house and it is highlighted | `10-PlayerHomes.lua`, `12-CityClient.lua` | Done in the simulator |
| Districts at 100, 500, 1000 (beach, hill, park) | `11-Districts.lua` | Done; simulator and preview renderer |
| Day/night, music slot, big board | `13-DayNight.lua`, `15-ClientSettings.lua` with `12-CityClient.lua`, `14-FollowerBoard.lua` | Done in the simulator |
| Performance: anchored, low part count, StreamingEnabled, 500+ houses on mobile | Design in `3-Util.lua`, `6-HouseBuilder.lua`, `9-Characters.lua`, Atomic models; Studio settings are manual | **Logic done; mobile frame rate never measured** |
| Rule: service key private; game and website use only the anon/publishable key | `4-SupabaseClient.lua` and `app.js` refuse secret keys; RLS | Done; tests |
| Rule: only Instagram names shown | Click card payload, signs, board, messages | Done; `privacy` test section. **But see R1 in section 12** |
| Rule: Hide button | Website plus the view that filters `hidden = false` | Done; tests |
| Rule: only features that work in current Roblox Studio and Luau | All scripts | Best effort from the Roblox docs; **unverified in Studio** |

---

## 4. History: the five phases

The phases are exactly those of the brief. Each phase was delivered as a zip with test instructions.

| Phase | Scope | Main files |
|---|---|---|
| 0 | Folder structure; checklist of accounts (Supabase, Netlify or GitHub, Roblox) with exact steps | (plan only) |
| 1 | Database SQL and the admin website, with deployment and testing steps | `1-database/01` to `03`, `2-admin-website/*` |
| 2 | Studio setup (where scripts go, HTTP requests, publishing), plots, houses, sync. `04-city-version.sql` (cheap change check) was added here. | `Main`, `Config`, `Util`, `SupabaseClient`, `CityLayout`, `HouseBuilder`, `FollowerSync` |
| 3 | Characters, click panel, player spawn, milestone districts | `HouseInteraction`, `Characters`, `PlayerHomes`, `Districts`, `CityClient` |
| 4 | Polish: day and night, music slot, follower board, performance (streaming, shadows, distance-limited animation), speed-test tools, testing checklist and troubleshooting guide, START-HERE | `DayNight`, `FollowerBoard`, `ClientSettings`, `StressTest`, the guide |

The script numbers (1 to 16) follow this order. After Phase 4 I also made the three test suites portable and bundled them (`tools/`), wrote `START-HERE.md`, and corrected one piece of guidance: earlier text told the owner to search Studio for "secret" or "service_role" and expect no match, which is wrong (the code legitimately contains those words in its refusal messages). The guidance now says: the key must start with `sb_publishable_`.

---

## 5. Architecture

```
  Owner (phone or PC)                                       Roblox players
        |                                                        |
        v                                                        v
  Admin website  ---- email + password, publishable key --->  Roblox game servers
  (static files:                                               (ServerScriptService.Main)
   index.html, app.js,                                               |
   config.js, style.css;                                             | HttpService GET every 30-60 s
   Netlify or GitHub Pages)                                          | (publishable key only)
        |                                                            v
        |  insert / update / delete                      +--------------------------+
        +----------------------------------------------> |  Supabase (free tier)    |
                                                         |  Postgres + Auth + REST  |
                                                         |   followers (table)      |
                                                         |   admins                 |
                                                         |   public_followers (view)|
                                                         |   public_city_version    |
                                                         +--------------------------+

  Inside a game server:
    FollowerSync (poll) -> HouseBuilder (Parts) -> Workspace.FollowerCity
          |                                              |
          +-> listeners: Characters, HouseInteraction, PlayerHomes, Districts, FollowerBoard
    RemoteEvents + Attributes + ReplicatedStorage.FollowerCitySettings -> each player's CityClient
```

Why polling: `HttpService` can only make requests, it cannot keep a connection open, and the brief asks for 30 to 60 seconds. Each live server polls on its own, with jitter and back-off.

---

## 6. Data contract (summary)

Full detail: `docs/DATA-CONTRACT.md`.

* Table `public.followers`: `id`, `display_name` (`^[a-z0-9._]{1,30}$`, unique), `roblox_username` (optional, `^[A-Za-z0-9_]{3,20}$`), `roblox_user_id` (optional, greater than 0), `house_style` (1 to 9: 1–6 standard, 7–9 luxury upgrades), `plot_number` (unique, set by a trigger), `hidden`, `created_at`.
* The trigger gives each new row the lowest free plot number under an advisory lock. Hidden rows keep their plot; deleted rows free it.
* `public.admins` holds the one admin user; `public.is_admin()` is used by every write policy.
* `anon` (the game, anyone with the publishable key) can only `SELECT` visible rows (`hidden = false`). The owner's login can insert, update (only the five editable columns) and delete.
* Views `public_followers` (what the game downloads) and `public_city_version` (a row count and an md5 fingerprint, so the game can ask "anything new?" with a tiny request).
* All five SQL files (`01-tables.sql` to `05-luxury-styles.sql`) are re-runnable.

---

## 7. The Roblox game (summary)

Full detail: `docs/GAME-REFERENCE.md`.

* One `Script` (`Main`) in `ServerScriptService` with 14 `ModuleScript` children and a `ScreenGui` (`FollowerCityGui`) holding the `LocalScript` `CityClient`. The owner inserts a single generated file, `3-roblox-game/FollowerCity-Phase4.rbxmx`.
* `Config` is the only file the owner edits (two Supabase values, then optional settings).
* Startup: build the empty city and spawn, start day and night, switch on the listeners (characters, click card, player homes, districts, board, stress test, client settings), then start syncing with Supabase.
* Sync: ask `public_city_version` for the fingerprint; if it changed, download `public_followers` in pages of 1000; validate every row; build, rebuild, update or remove houses; grow the city by whole rings when needed.
* Houses are anchored Parts built from code, nine styles (6 standard + 3 luxury upgrades). Houses, districts and characters are Atomic models so they stream in as a unit.
* Characters are server-side anchored NPCs; their idle animation is played only on each player's own screen, only when near.
* Players see only: the Instagram name, the join date, the plot number and the style name.

---

## 8. The admin website

`2-admin-website/` has four files and no build step. It can be hosted as plain static files (Netlify drop, GitHub Pages).

* `index.html`: login panel, setup-needed panel, counter, "Add a follower" form, "Add many at once" form, searchable list, edit dialog. Loads `@supabase/supabase-js@2.120.0` from jsDelivr (pinned with a Subresource Integrity hash), then `config.js`, then `app.js`.
* `config.js`: `window.FOLLOWER_CITY_CONFIG = {SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY}`. Placeholders until the owner fills them in. If a placeholder, a secret key or a bad URL is found, the page shows a "Setup needed" message in plain English instead of starting.
* `app.js`: one IIFE. Builds all DOM with an `el()` helper that uses `textContent` (never `innerHTML`), so a name can never inject markup. `cleanInstagram` accepts `@name`, upper case and `instagram.com/name` links. After sign-in it asks for its own row in `admins`; a login that is not the admin is signed out with a message. Lists all rows in pages of 1000 (`range`), shows 50 at a time. Friendly messages for the usual Supabase error codes (`23505` already in the city, `23514` value not allowed, missing tables, auth errors).
* Constants that mirror the game: `HOUSE_STYLES` (1 to 9), `MILESTONES` (100/500/1000), `IG_RE`, `ROBLOX_RE`.
* Security does not depend on the page: Row Level Security and the `admins` table decide who can write. The page may be public.
* Tests: `tools/web-tests/ui-test.js` (section 10).

---

## 9. Not yet verified in Roblox Studio

Everything in this section is something I could only reason about from the Roblox documentation. The simulator cannot confirm any of it, because the simulator is my reading of the documentation. Work through the items in the order below (an early failure often explains a later one) and write what you actually saw into a log (suggested: `docs/FIRST-RUN-LOG.md`, which you create; one line per item: result, date, notes).

**Order.** Session 1, to see the city at all: V16, V1, V2, V3, V6, V7, V15. Session 2: V5, V8, V9, V10, V14, V17, V18, V19, V20, V21. Session 3, needs a real phone or real players: V4, V11, V12, V13.

### How to do the first run

**Option A (recommended): let the agent drive Studio through Roblox's built-in MCP server.** Roblox's documentation ("Connect to the Roblox Studio MCP server", https://create.roblox.com/docs/studio/mcp) says Studio includes an MCP server and lists **Antigravity** among the clients with a quick-connect button. I have not used it; what follows is from that page, so read it first.

1. The owner opens Studio and makes a **copy** to test with (a new place from the Baseplate template, saved under a name like "Follower City test"). Roblox's own warning: "MCP clients can read and modify content in your open Roblox places. Make sure to only connect clients you trust." Never connect it to the real, published place for experiments.
2. In Studio: Assistant > "..." > Manage MCP Servers > turn on **Enable Studio as MCP server**. Connect Antigravity with Assistant Settings > MCP Servers > Quick connect (or paste the JSON entry from the docs page into Antigravity's MCP settings). Restart Studio and Antigravity.
3. The owner turns on File > Experience Settings > Security > **Allow HTTP Requests**, and sets the two Supabase values in `Main > Config` (project URL and the **publishable** key). Do not write these into any file in this folder.
4. Install the game the way the owner will: right-click `ServerScriptService` > Insert from File > `3-roblox-game/FollowerCity-Phase4.rbxmx`. (This also tests item V16.) Alternative: create the scripts from the `.lua` files with the `multi_edit` tool; that skips the `.rbxmx` and the `FollowerCityGui` ScreenGui, so only use it as a fallback.
5. Set the Workspace streaming properties (Workspace in the Explorer): `StreamingEnabled` on, `ModelStreamingBehavior` Improved, `StreamOutBehavior` Opportunistic, `StreamingMinRadius` 64, `StreamingTargetRadius` about 512. Try `execute_luau` in the Edit data model; if Studio refuses, the owner sets them in the Properties window.
6. Tools named in the Roblox documentation that you will probably need: `list_roblox_studios` (every call needs a `studio_id`), `start_stop_play`, `get_console_output`, `screen_capture`, `search_game_tree`, `inspect_instance`, `script_read`, `multi_edit`, `execute_luau` (needs a data model type of Edit, Client or Server), `character_navigation`, `user_keyboard_input`, `user_mouse_input`, `save_place` (never publishes). While a playtest runs, `execute_luau` with the Server data model can probably read the live state, for example `require(game.ServerScriptService.Main.FollowerSync).getCount()`.
7. Press Play with `start_stop_play`, wait about 20 seconds, read `get_console_output`, and compare with the expected lines in `START-HERE.md` ("10-minute test"). Take a `screen_capture`. Walk around with `character_navigation`.

**Option B: the owner does it.** `START-HERE.md` has a 10-minute test with tick boxes; ask the owner to paste the Output window text back to you (the first orange line is the one that matters).

Either way, a phone check (V11 to V13) needs a real phone. Studio's device emulator is not a performance measurement.

### The items

**V16. The `.rbxmx` itself opens in current Studio.** *Look for:* Insert from File produces one `Main` Script with 14 ModuleScripts and a `FollowerCityGui` ScreenGui containing a LocalScript `CityClient`; every script's source is intact; no red or yellow Script Analysis marks. *I assumed:* my generator (`tools/build/make_rbxmx.py`) writes XML that current Studio accepts (class names, `Source` property, UUID-style referents). I checked it is well-formed XML and equals the `.lua` files (`verify_rbxmx.py`); I never opened it in Studio. *If it differs:* save a small hand-made hierarchy from Studio as `.rbxmx` (right-click > Save to File), compare its XML with ours, and fix the generator. Everything else depends on this.

**V1. First real sync.** *Look for, in this order, in Output:* `City ready: 120 plots (5 rings).`, `Day and night: ...`, `Checking Supabase about every 45 seconds.`, `Synced with Supabase: N houses (added N, updated 0, removed 0).` *I assumed:* `HttpService:RequestAsync` GET with the headers `Accept` and `apikey` works against a real project with a `sb_publishable_` key (no `Authorization` header is needed for that key type); both views answer with JSON arrays; Allow HTTP Requests is the only switch needed. *If it differs:* the warnings are plain English and name the cause (`http_off`, `network`, `auth` 401/403, `missing` 404 = SQL not run, `rate` 429, `server` 5xx). If you get 401 with a correct key, read the body quoted in the warning. A fallback that puts the key in the URL exists (`SupabaseClient.lua`, function `request`).

**V2. A new, hidden and shown follower appears and disappears.** *Look for:* add a follower on the website; within about a minute the house appears on the next free plot, a "Welcome, @name! The city now has N followers." message shows for everybody and the board number counts up. Hide removes house, sign and character within a minute; Show brings them back on the same plot; Edit changes the sign. *I assumed:* the fingerprint view changes whenever a visible row changes. *If it differs:* set `Config.Debug = true` (one Output line per poll) and open `{url}/rest/v1/public_city_version?select=*` with the `apikey` header.

**V3. Real avatars (the largest Roblox-API risk).** *Look for:* the demo rows `demo_roblox_test` (Roblox) and `demo_builder_test` (builderman) get their real avatars, every other follower a plain default character; characters stand on the ground (feet not sunk, not floating), face the house or street, have a normal size, no name tag or health bar, and keep their accessories; Output shows `Characters ready: ...` with sensible numbers. *I assumed:* `Players:GetUserIdFromNameAsync`, `Players:GetHumanoidDescriptionFromUserIdAsync` and `Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)` work on the server; the result has a `Humanoid` and a `HumanoidRootPart`; the placement maths (`standHeight` = `HipHeight` plus half the root part height, then `PivotTo` the `NpcSpot`) puts the feet on the lawn. *If it differs:* adjust the placement code in `9-Characters.lua`; the warnings name the failing call.

**V6. Signs and board.** *Look for:* name signs readable from the street (not mirrored or back-to-front), a 30-character name fits, signs are blank when you are far away (by design: `MaxDistance` 140), the board above the town square is readable from the square and from far (900), glows at night, and its number counts up; the district signpost reads correctly from both sides. *I assumed:* the `SurfaceGui` `Face`, `CanvasSize`, `SizingMode = FixedSize` and `MaxDistance` (set inside `pcall`) behave as documented. *If it differs:* `Util.signText`, the sign parts in `6-HouseBuilder.lua`, `14-FollowerBoard.lua`.

**V7. Streaming.** *Look for:* with the Workspace settings above, houses appear whole (never half-built), what the player needs at spawn is present (square, welcome sign, board), far houses unload as you walk away, and with `ShowStats = true` the stats box says "Houses loaded: x of y" with x much smaller than y when y is large (try `FakeFollowers = 600`). *I assumed:* `ModelStreamingMode = Atomic` (set on houses, districts and NPC models) works with `ModelStreamingBehavior = Improved`; `CollectionService:GetTagged` on a client returns only instances that are streamed in (the client uses it for idle animations, the home glow and the stats). *If it differs:* consider `Persistent` for the few things that must always exist (welcome sign, board, spawn) and re-read the streaming documentation.

**V15. Spawn and first impression.** *Look for:* a new player spawns in the town square looking at the green welcome sign (spawn at (0, 0.5, 12), sign at z = -12), no hole where the Baseplate was removed, no forcefield flash, a sensible camera. *If it differs:* `5-CityLayout.lua` (`CitySpawn`).

**V5. Idle animation, and what far-away characters look like.** *Look for:* within 160 studs of the camera (96 on a phone) characters play a relaxed idle. Then walk away past that distance and look at them. *My expectation, unconfirmed:* an R15 rig with no animation playing stands in its default pose with arms stretched out (a T-pose), and a character that was never started stays that way, so every character between the animation distance and the streaming radius would look like that. Also check that `rbxassetid://507766388` loads (otherwise Output says `A character's idle animation could not be loaded`). *If T-pose:* options, best first: (1) when a character is out of range do not `Stop` the track but `AdjustSpeed(0)` (frozen idle pose; start every track once when a character streams in); (2) raise `CharacterAnimationDistance` towards the streaming radius; (3) play the animation on the server (replicates to everyone, but costs server work per NPC). The code is `setupCharacters` in `12-CityClient.lua` (`start`, `stop`); update test section 21 (`idle`) to match.

**V8. A follower who plays starts at their own house.** *Look for:* a player whose Roblox name equals a follower's `roblox_username` starts on the sidewalk in front of their house, looking at it, also after resetting; the house has a glowing outline and a welcome message appears. *How:* in a normal Play test you are the logged-in Studio user, so set a demo row's `roblox_username` to your own Roblox name; in a Local Server test with several clients, as far as I know the players are called `Player1`, `Player2` and so on. *I assumed:* `player:RequestStreamAroundAsync(position, 4)` followed by `character:PivotTo(target)` lands the player correctly with streaming on. *If it differs:* `10-PlayerHomes.lua` (`teleportHome`).

**V9. Day and night.** *Look for:* sun and moon move; the lengths match `DayMinutes` and `NightMinutes`; the night is blue enough to see; windows and lamps glow at night and not by day; no visible hitch at dusk or dawn with `FakeFollowers = 600`; the clock (`Lighting.ClockTime`, updated four times a second) looks smooth for a client. *If it differs:* `STEP` in `13-DayNight.lua`, and `HouseBuilder.setNight` (it restyles every window and lamp at once; batch it if it hitches).

**V10. Music.** *Look for:* put a free sound's Asset ID (Studio Toolbox > Audio, or the Creator Store) as text in `MusicId`; music fades in, a MUSIC button switches it off and on; an unusable ID prints `The music N could not be loaded`. *I assumed:* a client-created `Sound` loads when the experience may use that audio, and `ContentProvider:PreloadAsync`'s status callback reports failures. *If it differs:* `setupMusic` in `12-CityClient.lua`, `15-ClientSettings.lua`.

**V14. Several players at once.** *Look for:* Test > Clients and Servers (Local Server, two or more clients): everyone sees the same city; toasts reach everyone; each player sees only their own house highlight; adding a follower updates every client; the click limit works (one card per 0.25 s per player).

**V17. Published game and server restarts.** *Look for:* after File > Publish to Roblox, running servers keep the old version until restarted (Creator Hub > Creations > the experience > Server Management, "Restart only servers with outdated versions"); Allow HTTP Requests also applies to the published experience; the live server's log (the in-game Developer Console, F9, for the experience owner) shows the same lines as Studio.

**V18. A real Supabase project.** *Look for:* the four SQL files run in a fresh free project exactly as `START-HERE.md` says, with no errors and `Security is on. Admin accounts registered: 1`; `{url}/rest/v1/public_followers` is readable with the publishable key; a hidden row is not; a write with the publishable key alone is refused; the Security Advisor shows nothing unexpected; the website's sign-in, add, bulk add, edit, hide and delete work. *My basis:* the database suite ran on a stand-in Postgres 16 with fake roles and a fake `auth` schema, in two variants of default grants. Real Supabase can differ (API gateway, key types, dashboard defaults).

**V19. The website on real hosting.** *Look for:* deploy to Netlify or GitHub Pages; jsDelivr serves supabase-js; sign-in works on desktop and on a phone; layout at 360 px width.

**V20. Date text.** *Look for:* the click card shows the join date correctly for real `created_at` strings (Postgres sends shapes like `2026-12-02T10:11:12.123456+00:00`). *If it differs:* `Util.formatDate` in `3-Util.lua` (it assumes the ISO shape and UTC).

**V21. Output text.** *Look for:* every message quoted in `docs/testing-and-troubleshooting-guide.md` matches what Studio prints. Fix whichever side is wrong.

**V4. Avatar load behaviour under real conditions (needs real data).** *Look for:* the cache works (a repeated name is cheap), failed avatars retry after 60, 300, 1800 and 7200 seconds, and "too many requests" pauses all workers for 60 seconds. Real rate limits only show with many distinct real names, which the demo data cannot provide; do not use real people's accounts without their agreement.

**V11. Phone user interface (real phone).** *Look for:* tapping a house or a character shows the card, readable and clear of Roblox's own buttons; the MUSIC button, toasts and the stats box do not collide with the thumbsticks or the top bar; text sizes are readable; the phone check (`TouchEnabled` and not `KeyboardEnabled`) is true on phones and tablets.

**V12. Phone frame rate and memory (the brief's "500+ houses on mobile").** *Look for:* `FakeFollowers = 600`, then `1200`, on a mid-range phone with `ShowStats = true`: green is 45 FPS or more, gold 30 to 44, red below 30. Write down the device, FPS and memory. *If low,* one change at a time: `StreamingTargetRadius` 300, `CharacterAnimationDistance` 100, `ShowCharacters = false`; then fewer parts per house (about 51 now; measure with `tools/lua/audit.lua`).

**V13. Server cost.** *Look for:* time to build 120 and 600 houses at startup (server frame time and memory in Studio's Developer Console and MicroProfiler), and client join time. The first poll builds houses in batches of `BuildsPerStep` (4) per frame. *If it is slow:* lower `BuildsPerStep` or build in the background longer.

**Done means:** items V16, V1, V2, V3, V6, V7, V15 pass in a real Studio run, the others have a recorded result, every fix is in the `.lua` files **and** the simulator/tests were updated to match reality, `python3 tools/check.py --build` is green, `START-HERE.md` and the guide say what is now true.

---

## 10. Test suites

All three suites run offline and none touches a real Supabase project or Roblox. Full instructions: `tools/README.md`.

| Part | Command | Needs | Expected today |
|---|---|---|---|
| Roblox game (16 Luau scripts, in a simulator) | `python3 tools/check.py` (add `--build` to rebuild and verify the `.rbxmx`; add a section name to run one section) | Python 3 and a **Lua 5.3** interpreter (`texlua` from TeX Live, `lua5.3`, `lua53` or `lua`; override with `LUA=/path`) | `1405 checks passed, 0 failed`, `ALL GOOD` (about 10 seconds) |
| Database (SQL files 01 to 05 and the security rules) | `bash tools/db-tests/run.sh` | `psql` and a throwaway Postgres 14 or newer you may create databases on (the header of `run.sh` has a Docker example). **Never point it at the real Supabase project.** | `PASS count: 83` and `no failures`, twice (once per default-grant variant), plus `rows: N, distinct plots: N` with equal numbers (20 simultaneous inserts) |
| Admin website (real Chromium, fake supabase-js) | `node tools/web-tests/ui-test.js` | Node, `npm install playwright && npx playwright install chromium` | `RESULT: 84 passed, 0 failed` |

The Roblox suite's 26 sections (names you can pass to `check.py`):

| Name | What it proves |
|---|---|
| `layout` | spiral maths against an independent walk |
| `config` | config problems are explained, secret keys are refused |
| `main` | first sync, quiet polling, placement |
| `changes` | new, hidden, deleted, renamed, restyled followers; listeners |
| `noversion` | works without `04-city-version.sql` |
| `errors` | web requests off, rate limits, bad key, server errors, junk, back-off |
| `grow` | the city grows by whole rings; ground pieces stay under 2048 studs |
| `junk` | wrong-looking rows are skipped, not trusted |
| `big` | 1001 followers: two pages, many houses |
| `night` | windows and lamps follow `Lighting.ClockTime` |
| `geometry` | every style stays inside its lot; signs face the street |
| `headers` | if Roblox drops the `apikey` header, the key goes into the web address |
| `samepoll` | several changes inside one polling window |
| `fuzz` | 60 rounds of random changes: the city always matches the table |
| `avatars`, `avatars2` | real and plain characters, caching, placement, concurrency, nearest first, rate limits, odd answers, updates |
| `interact` | the info card, messages, the click limit |
| `homes` | a follower who plays starts at their own house |
| `districts` | beach at 100, hill at 500, park at 1000; moving and closing |
| `client` | the player's screen script: welcome message, glowing house |
| `idle` | idle animation only for characters near the camera |
| `daynight` | the clock maths, the glow, bad settings |
| `board` | the big board and the welcome messages |
| `music` | sound numbers, client settings, fading, the MUSIC button |
| `perf` | shadows, characters, phones, the stats box, the stress test |
| `privacy` | no Roblox names or ids anywhere other players (or the page) can see |

What the database suite covers: three actors (`anon` = the game or any visitor, a signed-in stranger who is not the admin, and the admin) against the tables and views (`suite.sql`, `suite04.sql`); hidden rows never reach `anon`; column grants as the catalog sees them; the friendly errors of `02-security.sql` with 0 or 2 logins; re-running every file; plot number rules (lowest free, hidden keeps, delete frees); 20 simultaneous inserts. It runs twice: once with Supabase's old default grants and once with the new default.

What the website suite covers (`ui-test.js`, in a real Chromium with `mock-supabase.js` standing in for supabase-js): the setup screens (placeholder, secret key, bad URL); the main admin flow (sign-in, wrong password, a login that is not the admin, add, duplicates, bulk add, edit, hide and show, delete, error messages, the live counter and milestone bar); text from the database is never treated as HTML; more than 1000 followers (every page is read); the phone layout.

**What the suites cannot tell you:** real Roblox behaviour, frame rate, memory, network cost, streaming, how a SurfaceGui, Sound, Lighting or animation looks or sounds, real Supabase behaviour. That is section 9.

**Rule for you:** when Studio disagrees with the simulator, fix the code **and** `tools/lua/shim.lua` so the suite learns the truth, then add a test for it.

---

## 11. Decisions not to undo

Undo one of these only on purpose, with the owner's agreement, and update every place listed in `docs/DATA-CONTRACT.md` section 6.

1. **Only the publishable key in the game and the website; secret keys are refused in code.** It is a rule from the brief. Row Level Security is the real protection.
2. **The game reads through a view with column grants; hidden rows never reach it.** Hide must really remove someone.
3. **Only Instagram names are displayed.** The Roblox username and id are used only on the server (avatar, finding a joining player's house). The click card payload is exactly `{name, joined, plot, style, mine}`.
4. **Plot numbers come from a database trigger with an advisory lock.** Race-free; a hidden follower keeps their plot; deleting frees it.
5. **The game pulls (polls); nothing is pushed.** `HttpService` cannot keep a connection open. The tiny fingerprint request keeps polling cheap.
6. **Never trust the internet.** Every row is re-validated in the game with the database's own patterns; one empty answer never wipes the city (it must come twice).
7. **Everything is made from Parts in code; one file to insert.** No models to maintain; the owner never opens Studio to add a follower.
8. **A square spiral of rings, whole-ring growth, plot 1 beside the square (Old Town).** Plot math is tested against an independent walk.
9. **Characters are anchored; the idle animation runs only on each client and only near the camera.** Protects phones and servers.
10. **Atomic models and Improved streaming.** The performance plan for 500+ houses.
11. **`Config` is the only script the owner edits; messages are plain English with the exact thing to click.** The owner is a beginner.
12. **The scripts stay in the Lua 5.3-compatible subset** (no `+=`, `continue`, if-expressions, string interpolation, type annotations) because the tests compile them with Lua 5.3. Revisit only together with backlog item P1-3.
13. **The SQL files stay re-runnable and numbered; no migration framework.** The owner pastes them into the SQL Editor.
14. **The website builds DOM with `textContent` only.** No `innerHTML`; names cannot inject markup.

---

## 12. Known limits, risks and open questions

### Before the game is public

**R1. Roblox's rules about showing Instagram names. UNRESOLVED.** The game shows `@name` on a sign for every follower, in the click card and in welcome messages. What I found (I could not read Roblox's pages directly, so the quotes below come from my web-fetch tool; verify them at the source):

* Roblox Community Standards, Security section, "Directing Users Off-Platform": "You may not link to, share, or display URLs of any external websites or services" (the exception is Roblox's Social Links feature, which has an age requirement), and "Any other efforts to direct users off of Roblox to an external website or service are prohibited."
* Same page, "Sharing Personal Information": users may be prohibited from sharing or requesting personal information depending on their age; the list includes "Internet Identifiers such as usernames and handles not linked to Roblox".
* A Roblox DevForum thread, "Can I put my Instagram in my game?": experienced developers (no Roblox staff reply) say an Instagram tag may count as a "partial link" and risk "moderation action against the experience or your account"; Instagram is not among the platforms Roblox's Social Links feature lists.

I found no Roblox statement that clearly allows or forbids a plain, unlinked follower name on a sign. I changed nothing. Options for the owner (put them to the owner, do not decide for them): (a) ask Roblox Support and wait for an answer before going public; (b) keep the experience Private or friends-only meanwhile; (c) change what is displayed to something that is not an off-platform handle, for example the follower's Roblox username (a handle linked to Roblox) or a nickname the follower picks, which changes the data model, the website and the game; (d) `SignPrefix = ""` removes the `@` but not the handle, so it is not a fix by itself. Also consider that followers are often minors and have not agreed to appear in a game; the brief's answer is the Hide and Delete buttons.

**R2. Text filtering is not implemented.** Roblox's text-filtering documentation lists "a game that connects to an external web server to fetch content that is displayed in-game" as a case that needs filtering, says developers are responsible for filtering displayed text they do not have explicit control over, and, for text visible to all users such as a sign, points to `TextService:FilterStringAsync(text, userId)` and then `GetNonChatStringForBroadcastAsync()`. The game does not call `TextService` anywhere: names go from Supabase straight onto signs, cards and messages. The database pattern (`^[a-z0-9._]{1,30}$`) limits what can be stored but not whether a name is rude or contains a phone number. *Suggested design, not built:* a server module `NameFilter` that filters each display name once (cache by name; `pcall`; retry with back-off; a small number of requests in flight), shows a neutral placeholder (for example "Plot 17") until the filtered text arrives or if filtering fails, and feeds the filtered text to the sign, the card and the welcome message. Open question: which `fromUserId` to pass for text that no player typed in the game (the experience owner's user id is the natural candidate: `game.CreatorId` when `game.CreatorType` is a user; a group-owned experience needs another answer). Read the current documentation before coding and add a fake `TextService` to `shim.lua` for tests.

### Other risks

* **R3. Roblox usernames and ids are readable through the public view.** The game needs them, so anyone with the project URL and the publishable key (both are inside the game and the website) can read them over the REST API (hidden people excluded). They are never displayed. Options in `docs/DATA-CONTRACT.md` section 4.
* **R4. supabase-js is loaded from jsDelivr (`@supabase/supabase-js@2.120.0`).** Pinned to an exact version with a Subresource Integrity hash (originally unpinned `@2`; pinned in `index.html`). Keep the hash updated whenever upgrading versions, or vendor the file locally.
* **R5. The `Config` placeholders return each time the `.rbxmx` is inserted again,** so the owner must paste the two Supabase values after every update. Backlog P1-5.
* **R6. Polling scale.** Every live server asks for the tiny version row every 30 to 60 seconds and downloads the list only after a change (roughly 150 KB per 1000 followers per server per change). Check Supabase's current free-tier limits and whether free projects are paused after inactivity; I did not verify either.
* **R7. Far-away characters may stand in a T-pose** (V5).
* **R8. Duplicated constants** (milestones, house styles, name patterns, secret-key detection): see `docs/DATA-CONTRACT.md` section 5. They must be edited together.
* **R9. The fingerprint covers specific columns.** Add new displayed columns to `04-city-version.sql`.
* **R10. Hide is not erase.** Hidden rows stay in the database (visible to the admin). Use Delete if someone wants their data removed.
* **R11. One admin login only.** `02-security.sql` registers the single login that exists when it runs. `START-HERE.md` and `docs/testing-and-troubleshooting-guide.md` now instruct the owner to switch off public sign-ups in Supabase Auth (`Allow new users to sign up` off) so extra accounts cannot register (P1-7).
* **R12. No version control.** The zip files are the only history. Backlog P1-1.
* **R13. Simulator fidelity.** The tests can pass while Roblox behaves differently. Treat section 9 as the truth source once you have Studio.
* **R14. The Lua 5.3 subset makes the code slightly verbose.** Fine for now (decision 12).
* **R15. Roblox APIs change.** The avatar calls and streaming properties are current in the documentation I read; re-run V3, V7 and V16 after big Studio updates.
* **R16. Unverified in the real world:** everything in section 9.

---

## 13. Backlog

**P0, first**

* **P0-1** Do the first real run (section 9, session 1), then session 2; fix what differs; keep all three suites green and the simulator honest.
* **P0-2** Settle R1 and R2 with the owner. Do not make the experience public before R1 has an answer. If the owner goes ahead with names, implement R2 (`NameFilter`), test it in Studio, then update the guide.
* **P0-3** Measure a real phone (V12, V13); tune; write the numbers into `START-HERE.md`.
* **P0-4** If V5 shows a T-pose, apply the freeze-the-pose fix.

**P1, engineering hygiene**

* **P1-1** ~~Put the project in git (the owner has none) with a `.gitignore` (one is included) and a short `README`. Never commit real keys.~~ Done (`README.md`, `.gitignore`, `.gitattributes`, `vercel.json`, `tools/build/vercel_site.mjs` added and pushed to GitHub without real keys).
* **P1-2** Adopt Rojo or a similar sync tool so scripts live as files and flow into Studio; the `.rbxmx` builder then becomes optional.
* **P1-3** Run the logic tests under real Luau as well (for example the `luau` command-line tool or Lune), then drop the Lua 5.3 subset rule if you want modern syntax. Needs network installs.
* **P1-4** ~~Pin supabase-js to an exact version with an integrity hash~~ Done (`2.120.0` + SHA-384 SRI in `2-admin-website/index.html`); optionally vendor it locally into `2-admin-website/` if offline/zero-CDN hosting is desired.
* **P1-5** Stop the Config reset: put the two Supabase values in their own `Keys` ModuleScript that updates never overwrite (or have `make_rbxmx.py` leave it out).
* **P1-6** Run the database suite in CI with a Postgres service, and add a run against Supabase's local stack (`supabase start`) to replace the fake `auth` schema.
* **P1-7** ~~Tell the owner to switch off public sign-ups in Supabase Auth; document it in `START-HERE.md`.~~ Documented in `START-HERE.md` and `docs/testing-and-troubleshooting-guide.md` (owner toggles it in Supabase Dashboard).
* **P1-8** ~~Keep the duplicated constants in one JSON file and generate `app.js` and Lua constants from it, or add a test that compares them.~~ Added `tools/check_consistency.py` (run automatically by `tools/check.py`) to verify constants and regexes across SQL, JS, and Lua.
* **P1-9** ~~Add a test that every Output message quoted in the guide exists in the scripts.~~ Added to `tools/check_consistency.py` (`127 checks passed, 0 failed` total across P1-8 & P1-9).

**P2, ideas (ask the owner before building any; each adds data or work)**

* A "newest followers" strip on the board; fireworks at milestones; seasonal decorations; a second city district style; a visitor counter. None is in the brief.

---

## 14. Deliverables: what was output

**Files in this folder**

| Path | What it is | For |
|---|---|---|
| `START-HERE.md` | One-page owner guide: folder table, update steps, 10-minute test, phone test, common problems, built-in rules, what could not be checked | The owner |
| `HANDOFF.md` (this file), `AGENTS.md`, `.agents/rules/*.md`, `docs/*` | Hand-off, always-on rules for Antigravity, rules triggered by file type or task, ready kickoff prompt, original brief, data contract, game reference, the troubleshooting guide as Markdown | You |
| `1-database/01-tables.sql` to `05-luxury-styles.sql` | Table, trigger, admin list, security rules, public views, demo data, fingerprint view, and luxury styles upgrade migration (1–9) | Supabase SQL Editor |
| `2-admin-website/` | `index.html`, `app.js`, `config.js`, `style.css` | Netlify or GitHub Pages |
| `3-roblox-game/FollowerCity-Phase4.rbxmx` | The whole game as one file (generated) | Studio, Insert from File |
| `3-roblox-game/scripts/*.lua` | The same code as plain text, numbered 1 to 16 (source of truth) | You |
| `previews/town-square-day.png`, `town-square-night.png` | Pictures of the town square drawn by my own test renderer, **not by Roblox** | Orientation only |
| `tools/` | Test suites, preview renderers, `.rbxmx` builder and verifier | You |

**Delivered to the owner earlier in the conversation:** `follower-city-phase1.zip`, `-phase2.zip`, `-phase3.zip`, `-phase4.zip` (game only), `follower-city-final.zip` (everything, with `START-HERE.md`), two preview PNGs, and a Claude Docs guide, "Follower City: testing checklist and troubleshooting guide" (https://claude.ai/artifact/UmMrqiNh3WoNbNhYsD2t5v, in the owner's Claude account). `docs/testing-and-troubleshooting-guide.md` is a Markdown export of that guide; from now on this copy is the one to maintain.

**What the running system outputs**

* Supabase holds the list; the website shows the list, a live counter and the next milestone.
* The game builds, per visible follower: a house (one of nine styles: 6 standard + 3 luxury upgrades) with a name sign, a character, a click card; per milestone: a district; always: the town square with a welcome sign, signpost and follower board, a day and night cycle, optional music.
* Output window lines are plain-English status and warnings (the guide lists them).

---

## 15. Rebuild and release process

1. Edit the `.lua` files in `3-roblox-game/scripts/` (stay in the Lua 5.3 subset; section 16).
2. `python3 tools/check.py` (syntax check plus 26 test sections). Add or change tests with every behaviour change.
3. Added or renamed a module? Update `tools/build/make_rbxmx.py` (the module list), `tools/build/verify_rbxmx.py` (expected files and the item count, now 17), `1-Main.lua` (require and start order), and the tests.
4. `python3 tools/check.py --build` rebuilds `3-roblox-game/FollowerCity-Phase4.rbxmx` and verifies that every script inside equals its `.lua` file. The output is deterministic, so unchanged code gives an identical file.
5. Update `START-HERE.md`, `docs/testing-and-troubleshooting-guide.md` and, when numbers change, the test counts (they appear in `tools/README.md`, this file, `AGENTS.md`, `docs/KICKOFF-PROMPT.md`).
6. Database change: add a new numbered, re-runnable SQL file (for example `05-...sql`), extend `tools/db-tests/`, and tell the owner exactly which file to paste into the SQL Editor.
7. Zip for the owner (top folder, no `tools/render/*.json|png`, no `tools/web-tests/shots/`).
8. What the owner then does (plain English; this is what `START-HERE.md` section A says): delete the old `Main`, Insert from File the new `.rbxmx`, paste the two Supabase values into `Config` again, check Allow HTTP Requests, Play and run the 10-minute test, File > Publish to Roblox, then restart the running servers (Creator Hub > Creations > the experience > Server Management).

---

## 16. Conventions

**Luau and Lua**

* The Lua 5.3 subset (decision 12). Tabs for indentation. Everything `local`; modules return one table; no globals.
* Every file starts with a comment block: project line, `TYPE`, `NAME`, `PARENT`, a plain-English description, "You never need to edit this one" (except `Config`).
* Wrap every Roblox call that can fail or yield on the network in `pcall`. Never wait inside a `FollowerSync` listener; start your own `task.spawn`.
* Output goes through `Util.log` and `Util.warn` only. A message says what happened and exactly what the owner should click or change.
* A new setting goes into `Config` with a comment, and the code clamps it with `Util.number(value, default, min, max)`.
* Randomness that affects looks must be deterministic (`Util.rand(seed, ...)`).
* Never show or send anything other than the Instagram name, the join date, the plot number and the style name to a player. Run `check.py privacy` after changes near anything replicated.

**SQL:** re-runnable (`if not exists`, `create or replace`, `drop policy if exists`); explained in plain-English comments; ends with a `select` that prints a success sentence; `notify pgrst, 'reload schema'`.

**JavaScript (website):** one IIFE, no build step, DOM through `el()` with `textContent`, errors through `friendlyError`.

**Docs for the owner:** plain English, exact click paths, nothing assumed, no jargon without a short explanation. Do not put real keys anywhere.

---

## 17. Sources

Roblox

* Instance streaming: https://create.roblox.com/docs/workspace/streaming
* Players class (avatar and name lookups): https://create.roblox.com/docs/reference/engine/classes/Players
* Player class (`RequestStreamAroundAsync`): https://create.roblox.com/docs/reference/engine/classes/Player
* Sound class: https://create.roblox.com/docs/reference/engine/classes/Sound
* Workspace class: https://create.roblox.com/docs/reference/engine/classes/Workspace
* Server Management and restarts: https://devforum.roblox.com/t/revamped-server-restarts-and-server-management/4537709 and https://devforum.roblox.com/t/introducing-server-management/3941907
* Studio MCP server: https://create.roblox.com/docs/studio/mcp
* Text filtering: https://create.roblox.com/docs/ui/text-filtering
* Community Standards: https://about.roblox.com/community-standards
* DevForum thread on Instagram handles: https://devforum.roblox.com/t/can-i-put-my-instagram-in-my-game/1966957

Antigravity

* Rules and `AGENTS.md`: https://antigravity.google/docs/rules.md
* Gemini 4 Neon in Antigravity: https://antigravity.google/blog/gemini-4-neon-in-google-antigravity/
