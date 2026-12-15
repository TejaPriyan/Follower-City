---
trigger: glob
globs: "**/*.sql, 2-admin-website/**"
description: "Rules for the Supabase SQL files and the admin website (security invariants, re-runnable SQL, mirrored constants)."
---

# Database and admin website: rules

## Security invariants (never weaken)
* `anon` (the game, or anyone with the publishable key) may only `SELECT`, only rows with `hidden = false`, only the granted columns. Never grant `anon` any write.
* Only the admin (`public.is_admin()`) may insert, update or delete. Clients can never set `id`, `plot_number` or `created_at`.
* Views use `security_invoker = on`. Functions that are `security definer` (avoid them) must set `search_path = ''`.
* The service/secret key never appears anywhere. The page and the game refuse such a key; keep those checks.
* Hide means `hidden = true` and must keep the row out of `public_followers` and `public_city_version`.

## SQL files (`1-database/`)
* Numbered, plain-English comments, safe to run again: `if not exists`, `create or replace`, `drop policy if exists`.
* Each ends with `notify pgrst, 'reload schema'` and a `select` that prints a success sentence.
* A new change is a new numbered file (`05-...sql`), not an edit of an old one the owner already ran, unless the old file stays re-runnable.
* If you add or change a column the game displays or reacts to: update the column grants and `public_followers` in `02-security.sql`, the fingerprint in `04-city-version.sql`, `COLUMNS` in `4-SupabaseClient.lua`, `cleanRow` and change detection in `7-FollowerSync.lua`, and the tests.
* Test with `bash tools/db-tests/run.sh` against a **throwaway** Postgres (never the real project). Expected: `PASS count: 81`, `no failures`, twice. Extend `tools/db-tests/suite.sql` or `suite04.sql` with every new rule.

## Admin website (`2-admin-website/`)
* No build step; four files; supabase-js comes from jsDelivr pinned to an exact version with a Subresource Integrity hash (`2.120.0`).
* Build DOM through `el()` with `textContent`. Never `innerHTML` with data.
* Constants mirrored elsewhere: `HOUSE_STYLES` (1 to 6), `MILESTONES` (100/500/1000), `IG_RE` (`^[a-z0-9._]{1,30}$`), `ROBLOX_RE` (`^[A-Za-z0-9_]{3,20}$`). Change them in every place listed in `docs/DATA-CONTRACT.md` section 5.
* Errors go through `friendlyError` / `friendlyAuthError` in plain English with what to do next.
* `config.js` keeps its placeholders in this repo. Never commit real values.
* Test with `node tools/web-tests/ui-test.js` (Playwright and Chromium). Expected: `RESULT: 73 passed, 0 failed`. Add checks for every new behaviour (the pretend supabase-js is `tools/web-tests/mock-supabase.js`; keep its rules in step with the SQL).

## Owner-facing text
Plain English, exact click paths, nothing assumed. Update `START-HERE.md` and `docs/testing-and-troubleshooting-guide.md` when steps change.
