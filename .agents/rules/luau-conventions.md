---
trigger: glob
globs: "**/*.lua"
description: "Conventions for the Follower City Roblox scripts (Lua 5.3 subset, pcall, listeners, messages, privacy)."
---

# Luau scripts: conventions

These files are in `3-roblox-game/scripts/` (and the simulator in `tools/lua/`). The numbered `.lua` files are the source of truth; the `.rbxmx` is generated from them.

## Syntax: Lua 5.3 subset
The tests compile every script with Lua 5.3. Do not use `+=` and friends, `continue`, `if ... then ... else` expressions, backtick string interpolation, type annotations, or `--!strict` (it would make Studio's analyzer complain about the untyped code). Write `x = x + 1`; to skip an item in a loop use a nested `if` (not `continue`, and not `goto`, which Luau does not have). Everything else (Roblox APIs, `task.*`, `string.format`, `math.clamp`) is fine.

## Style
* Tabs for indentation. Everything `local`; modules return one table; no globals.
* Each file starts with a comment block: project line, `TYPE`, `NAME`, `PARENT`, a plain-English description, "You never need to edit this one" (only `Config` is edited by the owner). The owner sometimes reads these.
* Comments explain *why*, in plain English.

## Safety
* Wrap every Roblox call that can fail or yield on the network in `pcall` (avatar lookups, `RequestAsync`, `PreloadAsync`, newer properties such as `SurfaceGui.MaxDistance`).
* Never wait (`task.wait`) inside a `FollowerSync` listener; start your own `task.spawn` for slow work. Listener errors are caught and printed as warnings.
* Never trust data from the internet: validate rows with the same patterns as the database (`cleanRow` in `7-FollowerSync.lua`).
* A new setting goes into `2-Config.lua` with a comment, and the code clamps it with `Util.number(value, default, min, max)`.
* Randomness that affects looks is deterministic: `Util.rand(seed, salt, count)`.

## Output messages
* Use `Util.log` and `Util.warn` only. A message says what happened and exactly what the owner should click or change ("Studio > File > Experience Settings > Security > turn on Allow HTTP Requests > Save").
* If you change a message, update `START-HERE.md`, `docs/testing-and-troubleshooting-guide.md` and the test that expects it.

## Privacy
Players may only ever be shown or sent: the Instagram name (with `Config.SignPrefix`), the join date, the plot number and the house style name. Roblox usernames and ids must never appear in an Attribute, a RemoteEvent payload, the settings folder or an instance name. Run `python3 tools/check.py privacy`.

## After every change
`python3 tools/check.py --build` (syntax, 26 test sections, rebuild and verify the `.rbxmx`). Add or adjust a test with every behaviour change. If Studio ever disagrees with the simulator, fix `tools/lua/shim.lua` too.
