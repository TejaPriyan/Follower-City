# Follower City: instructions for the coding agent

You are taking over a finished, simulator-tested project. **Read `HANDOFF.md` before you change anything** (it is long; the contents list at its top tells you where to look). Open this folder itself as the workspace root so these rules load.

## What this is

A private admin website plus a Roblox game. The owner types a new Instagram follower's name into the website; the follower is stored in Supabase (Postgres); every Roblox game server polls Supabase every 30 to 60 seconds and builds that follower's house (name sign, character, click card) on the next free plot of a 3D city, with milestone districts, day and night, music slot and a follower board. Phases 0 to 4 of the original brief (`docs/original-spec.txt`) are built. **Nothing has been run in real Roblox Studio, real Supabase or on a phone yet**; only offline tests have run. Your first job is `HANDOFF.md` section 9.

## The owner

A complete beginner who runs an Instagram account. Plain English. Exact click paths ("Studio > View > Output"). Complete files, never fragments. After every change tell them exactly how to test it. At most 3 short questions, only when truly blocked; otherwise choose a sensible default and say which. Their messages are short, often capitals, sometimes typos; read them generously. For new features work in small steps and wait for "next".

## Non-negotiable rules

1. **Only the Supabase publishable key** (starts `sb_publishable_`) goes into the game or the website. Never a secret or `service_role` key. Both programs refuse one. **Never ask the owner for secrets and never write real URLs or keys into any file in this folder.**
2. **Only Instagram names are shown to players.** The click card is exactly `{name, joined, plot, style, mine}`. Roblox usernames and ids stay on the server. Run `python3 tools/check.py privacy` after touching anything replicated.
3. **Hide must really remove a person** (the view filters `hidden = false`). Delete frees the plot; Hide keeps it.
4. **Be honest about what is verified.** Do not say something works until you have seen it work in Studio, in a browser or in a test. Say what you could not check.
5. **Keep the scripts in the Lua 5.3 subset** (no `+=`, no `continue`, no if-expressions, no string interpolation, no type annotations): the tests compile them with Lua 5.3.
6. **Do not make the experience public until the two open Roblox-rule questions are answered** (`HANDOFF.md` section 12, R1 off-platform Instagram handles, R2 text filtering). Do not decide R1 for the owner.
7. Leave the project working at the end of every session: all three test suites green, `.rbxmx` rebuilt, docs updated.

## Commands (run from this folder)

| What | Command | Expected today |
|---|---|---|
| Roblox game logic (simulator) | `python3 tools/check.py` | `1405 checks passed, 0 failed`, `Consistency summary: 127 checks passed, 0 failed`, and `ALL GOOD` |
| Same, plus rebuild and verify the `.rbxmx` | `python3 tools/check.py --build` | `ALL GOOD`, 17 items verified |
| One test section | `python3 tools/check.py perf` | section names in `tools/README.md` |
| Database and security rules | `bash tools/db-tests/run.sh` (needs a throwaway Postgres; never the real project) | `PASS count: 83` and `no failures`, twice |
| Admin website | `node tools/web-tests/ui-test.js` (needs Playwright and Chromium) | `RESULT: 84 passed, 0 failed` |

A Lua 5.3 interpreter is needed (`texlua`, `lua5.3`, `lua53` or `lua`; override with `LUA=/path`).

## Layout

* `1-database/` five numbered, re-runnable SQL files (`01-tables.sql` to `05-luxury-styles.sql`; the owner pastes them into Supabase's SQL Editor).
* `2-admin-website/` `index.html`, `app.js`, `config.js`, `style.css` (no build step).
* `3-roblox-game/scripts/` numbered `.lua` files: **the source of truth**. `3-roblox-game/FollowerCity-Phase4.rbxmx` is generated from them; never edit it by hand.
* `tools/` test suites (`lua/` simulator and tests, `db-tests/`, `web-tests/`), preview renderers (`render/`), `.rbxmx` builder and verifier (`build/`).
* `docs/` kickoff prompt, original brief, data contract, game reference, troubleshooting guide.
* `START-HERE.md` is the owner's one-page guide. `HANDOFF.md` is yours.

## When you change X, also change Y

* **Any `.lua` script:** run `python3 tools/check.py --build`. The `.rbxmx` must be rebuilt and verified.
* **New or renamed module:** `tools/build/make_rbxmx.py` (module list), `tools/build/verify_rbxmx.py` (expected files, item count 17), `1-Main.lua` (require and start order; listeners must start before `FollowerSync.start()`), tests.
* **Anything the owner reads (Output messages, steps):** `START-HERE.md`, `docs/testing-and-troubleshooting-guide.md`, and the test that expects the text.
* **New displayed column or a changed column:** `01-tables.sql` or a new `05-...sql`, `02-security.sql` (grants and view), `04-city-version.sql` (fingerprint), `4-SupabaseClient.lua` (`COLUMNS`), `7-FollowerSync.lua` (`cleanRow` and change detection), DB tests, Lua tests.
* **Milestones (100/500/1000), house styles (1 to 9), name patterns:** they exist in several places; see `docs/DATA-CONTRACT.md` section 5 and change all of them.
* **Test counts change:** update them in `tools/README.md`, `HANDOFF.md`, this file and `docs/KICKOFF-PROMPT.md`.
* **Studio disagrees with the simulator:** fix the code **and** `tools/lua/shim.lua`, then add a test.

## Where to look

* Start: `HANDOFF.md` (status, section 9 first-run list, section 12 risks, section 13 backlog).
* Roblox Studio has a built-in MCP server and Roblox's docs list Antigravity as a quick-connect client; see `HANDOFF.md` section 9 ("How to do the first run"). Use it on a **copy** of the place, never the real one.
* Code details: `docs/GAME-REFERENCE.md`. Database and web calls: `docs/DATA-CONTRACT.md`.
* Extra rules load by file type from `.agents/rules/` (Luau, SQL and website) and when the owner reports a problem (`triage-owner-reports.md`).
