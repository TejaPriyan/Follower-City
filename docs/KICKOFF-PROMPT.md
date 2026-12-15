# Kickoff prompt for Antigravity

Open the folder `follower-city-handoff` as the Antigravity workspace root (so `AGENTS.md` and `.agents/rules/` load), then paste everything inside the box below as your first message.

---

```text
You are taking over "Follower City", a finished project that has only been tested in a simulator, never in real Roblox Studio. The previous assistant (Claude) wrote it for me. I am a complete beginner: explain every step simply, give exact click paths, never give me fragments of code, and ask me at most 3 short questions.

Read, in this order: AGENTS.md (already loaded), HANDOFF.md (all of it), docs/original-spec.txt. Open docs/GAME-REFERENCE.md and docs/DATA-CONTRACT.md when you touch code.

Do this now:

1. Run the three test suites from the project folder and tell me the results in plain English. Expected: `python3 tools/check.py` gives "1405 checks passed, 0 failed"; `bash tools/db-tests/run.sh` (a throwaway Postgres only, never my real Supabase) gives "PASS count: 83" twice (and `1-database/05-luxury-styles.sql` upgrades older 1–6 style databases to styles 1–9); `node tools/web-tests/ui-test.js` gives "84 passed, 0 failed". If a tool is missing, say which one and run what you can.

2. Plan the first real run in Roblox Studio from HANDOFF.md section 9 ("Not yet verified in Roblox Studio"). Roblox Studio has a built-in MCP server and Roblox's documentation lists Antigravity as a quick-connect client (https://create.roblox.com/docs/studio/mcp). Check whether you can use it. If yes, tell me the 3 or 4 clicks I must do in Studio (work on a COPY of my place, never the real one), then run items V16, V1, V2, V3, V6, V7 and V15 yourself, using Play, the Output window and screenshots, and tell me what you saw. If you cannot use it, give me the 10-minute test from START-HERE.md and ask me to paste the Output window text back to you.

3. Fix whatever differs from what the code assumes: change the .lua files in 3-roblox-game/scripts (stay in the Lua 5.3 subset), update tools/lua/shim.lua and the tests so they match reality, run `python3 tools/check.py --build`, and update START-HERE.md and docs/testing-and-troubleshooting-guide.md. Keep a log in docs/FIRST-RUN-LOG.md (one line per item: result, date, notes).

4. Before I ever make the game public, explain HANDOFF.md section 12 items R1 (Roblox may not allow showing Instagram names) and R2 (Roblox text filtering is not implemented) in plain English and ask me what I want to do. Do not change what the game displays until I decide. Until then remind me to keep the experience Private.

Rules: never ask me for a secret key, and never write my real Supabase URL or keys into any file in the project (I only ever paste the project URL and the publishable key into Main > Config and config.js myself). Say honestly what you could not check. Leave the project working and the tests green at the end of every session.

Start with step 1 now, and tell me what you found.
```

---

Notes for the owner

* Do the Studio steps on a copy of the place. Roblox warns that clients connected to Studio's MCP server can read and modify your open places, so only connect clients you trust.
* You never need to paste a secret key anywhere. If anyone or anything asks you for one, say no. The only two values you ever paste are your Supabase project URL and the publishable key (it starts with `sb_publishable_`).
