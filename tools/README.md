# tools/ - offline checks for the whole project

Three independent test suites, one for each part of the project. None of them touches a real Supabase project or Roblox.

| Part | Command | Expected result today |
|---|---|---|
| Roblox game (16 Luau scripts) | `python3 tools/check.py` | `1405 checks passed, 0 failed` and `Consistency summary: 127 checks passed, 0 failed` |
| Database (SQL files 01 to 05, security rules) | `bash tools/db-tests/run.sh` (needs a throwaway Postgres, see the top of that file) | `PASS count: 83` and `no failures`, twice, then `ALL GOOD` |
| Admin website (browser test with a pretend supabase-js) | `node tools/web-tests/ui-test.js` (needs `npm install playwright && npx playwright install chromium`) | `RESULT: 84 passed, 0 failed` |

The rest of this page is about the Roblox game suite. Nothing in it runs inside Roblox. It lets you change the Luau scripts and find mistakes in seconds, without opening Studio. It is an aid, not a replacement for Studio: see "What the simulator cannot tell you" below.

### Database and website suites in two lines each

* `db-tests/`: `pre.sql` fakes the parts of Supabase the SQL relies on (roles `anon`, `authenticated`, `service_role`, an `auth.users` table, `auth.uid()`), `run.sh` installs the SQL files into two throwaway databases (one with Supabase's old default grants, one with the new default), runs each file twice to prove they are re-runnable, then `suite.sql` and `suite04.sql` act as the game (`anon`), a stranger with a login, and the admin, and assert what each may do (including house styles 1 to 9; `1-database/05-luxury-styles.sql` is the re-runnable upgrade migration for existing databases). It finishes with 20 simultaneous inserts to prove plot numbers stay unique. **Never point it at the real Supabase project.**
* `web-tests/`: `ui-test.js` starts a tiny web server for `2-admin-website/`, opens it in Chromium with `mock-supabase.js` standing in for supabase-js (it re-implements the table rules), and checks sign-in, add, bulk add, edit, hide/show, delete, error messages, the live counter and the phone layout. Screenshots go to `web-tests/shots/`.

## One command (Roblox game)

```
python3 tools/check.py              # syntax check + all 26 test sections (about 10 seconds)
python3 tools/check.py perf         # one section only
python3 tools/check.py --build      # also rebuild and verify 3-roblox-game/FollowerCity-Phase4.rbxmx
```

Expected result today: `1405 checks passed, 0 failed` and `ALL GOOD`.

It needs a **Lua 5.3** interpreter. `check.py` looks for `texlua` (included in TeX Live), `lua5.3`, `lua53` and `lua`, in that order. To force one: `LUA=/path/to/lua python3 tools/check.py`. The suite was written and run with `texlua` (LuaTeX 1.17, Lua 5.3). Lua 5.4 has not been tried.

Everything finds its files relative to its own folder, so it works from any current directory.

## What is in here

| Path | What it does |
|---|---|
| `check.py` | The one-command runner described above (also runs `check_consistency.py`). |
| `check_consistency.py` | Verifies shared constants/regexes across SQL, JS, and Lua, plus Output messages listed in `docs/testing-and-troubleshooting-guide.md`. |
| `lua/shim.lua` | A small pretend Roblox written in plain Lua 5.3: Instances (Part, Model, Folder, SurfaceGui, Sound, ...), properties, attributes, tags, signals, `task.wait` on a virtual clock, `HttpService`, `Players`, `Lighting`, `CollectionService`, `ContentProvider`, `Humanoid`/animation stubs, `Vector3`, `CFrame`, `Color3`, `UDim2`, `Enum`. Time is virtual, so a 12-minute day runs instantly with `Shim.advance(seconds)`. |
| `lua/tests.lua` | 1,405 checks in 26 sections, driven through the shim and a fake Supabase server. Section names are listed in `check.py`. |
| `lua/syntax.lua` | Compiles all 16 scripts (`loadfile`), so a typo is found at once. |
| `lua/audit.lua` | Part-count audit: parts per house, parts per folder, size of the city. |
| `lua/show_output.lua` | Prints what the Output window would show for a small city. Optional argument `music` or `fake`. |
| `lua/dump_houses.lua`, `dump_districts.lua`, `dump_plaza.lua` | Build the city in the shim and write the parts as JSON into `tools/render/`. |
| `render/render.js`, `districts.js`, `plaza.js` | A tiny software renderer (Node + Playwright/Chromium) that draws the JSON as PNG contact sheets: the six house styles (day and night), the three districts, the town square with the follower board. |
| `build/make_rbxmx.py` | Packs the 16 scripts into `3-roblox-game/FollowerCity-Phase4.rbxmx`, the one file the owner inserts into Studio. Output is deterministic. |
| `build/verify_rbxmx.py` | Re-reads that file and checks it is well-formed XML, has the right 17 items and that every script's text equals the numbered file in `3-roblox-game/scripts/`. |

### Pictures (optional)

```
npm install playwright && npx playwright install chromium     # once
texlua tools/lua/dump_plaza.lua && node tools/render/plaza.js mid-day,small-night
texlua tools/lua/dump_districts.lua && node tools/render/districts.js Beach,Hill,Park day,night
texlua tools/lua/dump_houses.lua 1 && node tools/render/render.js 1,2,3,4,5,6
```

The PNG and JSON files land in `tools/render/` and are git-ignored. These pictures come from my own renderer: flat shading, no Roblox textures or lighting. Use them to see layout mistakes (a sign facing the wrong way, a house outside its lot), not to judge looks.

## How the tests work

`tests.lua` calls `Shim.newGame()`, `Shim.buildMain(scriptsFolder)` (which turns the numbered files into a `Main` Script with module children, the same tree the .rbxmx creates), then drives the game: it adds rows to a fake database (`newDb`, `addRow`), advances virtual time, and inspects the resulting Instances, the HTTP log (`Shim.httpLog`), the Output (`Shim.printed`, `Shim.hasOutput(pattern, "P"|"W")`) and remote-event traffic (`Shim.remoteLog`).

To add a test: copy a small section, give it a name, wrap it in `if should("yourname") then ... end` and add the name to `SECTIONS` in `check.py`. Use `check(description, condition, extraInfoOnFailure)`.

### The Lua 5.3 rule

The scripts must stay inside the syntax that Lua 5.3 can compile, because the tests compile them with Lua 5.3: no `+=`, no `continue`, no `if ... then ... else` expressions, no backtick string interpolation, no type annotations. Everything else in the scripts is ordinary Luau-compatible Lua. If you move to a Luau-based toolchain (see the Luau note in `HANDOFF.md`), this restriction can go.

## What the simulator cannot tell you

* It is my reading of the Roblox docs, not Roblox. Where Roblox behaves differently, the tests can still pass. Every behaviour that depends on a real Roblox service is listed in `HANDOFF.md`, section 9 ("Not yet verified in Roblox Studio").
* It cannot measure frame rate, memory, network cost or how streaming really loads and unloads parts.
* It cannot show how a SurfaceGui, Sound, Lighting or animation really looks or sounds.
* HTTP is a fake Supabase, so real Supabase behaviour (headers, paging, rate limits) is only as good as the fake.
