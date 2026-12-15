# Follower City

A private admin website + Supabase database + Roblox game where each Instagram follower gets their own house, name sign, and character in a growing 3D city.

Start with **[START-HERE.md](START-HERE.md)** for the full beginner setup and testing guide.

## What is in this repository

| Folder / file | Purpose |
|---|---|
| `1-database/` | Five numbered, re-runnable SQL files (`01` to `05`, including `05-luxury-styles.sql` to unlock luxury upgrade styles 7–9 on existing databases) for Supabase SQL Editor. |
| `2-admin-website/` | Static admin website (`index.html`, `app.js`, `style.css`, `config.js`) plus the public 3D web city (`city.html`, `city.js`). |
| `3-roblox-game/FollowerCity-Phase4.rbxmx` | Ready-to-insert Roblox Studio game file (generated from `3-roblox-game/scripts/*.lua`). |
| `docs/` | Data contract, game reference, troubleshooting guide, original brief. |
| `tools/` | Offline test suites (Lua simulator, DB/RLS suite, Playwright website suite, cross-file consistency check) and `.rbxmx` / Vercel builders. |

## Deploying on Vercel (Live 3D City + Admin Dashboard)

This repository includes `vercel.json` and `tools/build/vercel_site.mjs` so you never have to commit real keys to GitHub:

1. Import this repository in Vercel (**Add New > Project**).
2. Add two **Environment Variables** in Vercel:
   - `SUPABASE_URL` — your Supabase project URL (`https://...supabase.co`)
   - `SUPABASE_PUBLISHABLE_KEY` — your publishable key (`sb_publishable_...`, **never** a secret or `service_role` key)
3. Click **Deploy** (Vercel serves the **Live 3D City** at `/` and `/city`, and your private **Admin Dashboard** at `/admin`).
4. Attach your custom domain under **Project Settings > Domains**.

## Running Offline Checks

```bash
python3 tools/check.py --build          # Lua 5.3 syntax + 1,405 simulator checks + 127 consistency checks + .rbxmx build/verify
node tools/web-tests/ui-test.js         # 84 Playwright browser checks (requires Playwright + Chromium)
bash tools/db-tests/run.sh              # 83 Postgres/RLS checks x2 variants (throwaway Postgres only)
```

> **Note before going public on Roblox:** Keep your Roblox experience **Private** until `R1` (showing Instagram handles on signs) and `R2` (`TextService` filtering) in [START-HERE.md](START-HERE.md) / [HANDOFF.md](HANDOFF.md) are resolved.
