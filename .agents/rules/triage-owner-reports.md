---
trigger: model_decision
description: "Use when the owner reports an error, an Output-window message, something that looks wrong in Roblox Studio or in the game, or says something does not work."
---

# Triage: the owner reports a problem

The owner is a beginner. Answer in plain English with exact click paths. Ask at most 3 short questions.

## Step 1: get the one useful fact
Ask for the **first orange line** in Studio's Output window (View > Output) and, if it is about a house, the plot or name involved. If the website is the problem, ask for the exact words on the screen. Do not ask for keys.

## Step 2: map it to the usual cause

| What the owner sees | Usual cause and fix |
|---|---|
| Empty city, no houses | First orange line says why: the two Supabase values in `Main > Config`, **Allow HTTP Requests** off (File > Experience Settings > Security), or the SQL files not run. |
| Houses in Studio but not in the published game | File > Publish to Roblox, then restart servers (Creator Hub > Creations > the experience > Server Management, "Restart only servers with outdated versions"). |
| A new follower is missing after two minutes | Look for `Synced with Supabase ... added 1`. Is the website row "In the city" (not hidden)? Is `04-city-version.sql` run? Restart servers. Set `Config.Debug = true` to see each poll. |
| A hidden follower still has a house | Wait a minute; if it stays, restart servers. |
| Name signs are blank | Signs draw only within 140 studs. Walk closer. |
| Characters stand stiff or look plain | Stiff: far away (160 studs, 96 on phones), or the T-pose question in `HANDOFF.md` section 9, V5. Plain: no or wrong Roblox username; fix it on the website. |
| No music | Output says `The music N could not be loaded`: pick another sound (some are not allowed in every experience). |
| Website says "Setup needed" | `config.js` still has the placeholders or a wrong key; put the project URL and the publishable key in and publish the website again. |
| `STOP: the key in Config is a SECRET key` | They pasted the wrong key. Tell them to use the publishable key (starts `sb_publishable_`) and to create a new secret key in Supabase if the old one was shared. |

## Step 3: if it is not in the table
1. Reproduce it in the simulator or a test first (`python3 tools/check.py`), or in Studio with the MCP server (`HANDOFF.md` section 9).
2. Fix the `.lua` / SQL / website file, add a test, run the suites (`AGENTS.md` lists the commands), rebuild with `python3 tools/check.py --build`.
3. Update `START-HERE.md` and `docs/testing-and-troubleshooting-guide.md` if the owner's steps or messages changed.
4. Tell the owner what changed and **exactly how to test it**. Say what you could not verify.
