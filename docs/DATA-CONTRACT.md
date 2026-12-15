# Data contract: database, security rules, web calls

This is everything the three parts (database, admin website, Roblox game) agree on. If you change one thing here, change every place listed under "Also change" in section 6. Source of truth: the five files in `1-database/`.

## 1. Tables, views and functions

### `public.followers` (`01-tables.sql`)

| Column | Type | Rule |
|---|---|---|
| `id` | bigint, identity, primary key | |
| `display_name` | text, not null | The Instagram name. Must match `^[a-z0-9._]{1,30}$` (lowercase only). Unique. |
| `roblox_username` | text, null | Optional. Must match `^[A-Za-z0-9_]{3,20}$`. |
| `roblox_user_id` | bigint, null | Optional. Must be greater than 0. Lets the game skip the name lookup. |
| `house_style` | integer, not null, default 1 | 1 to 9 (1 to 6 standard, 7 to 9 luxury upgrade tiers). |
| `plot_number` | integer, not null | Greater than 0, unique. Set by the trigger; clients can never set it. |
| `hidden` | boolean, not null, default false | true = removed from the city. |
| `created_at` | timestamptz, not null, default now() | |

**Trigger `followers_assign_plot_number`** (BEFORE INSERT, function `public.assign_plot_number()`): takes `pg_advisory_xact_lock(724001)` so two simultaneous inserts queue up, then gives the new row the lowest free plot number between 1 and max+1. Consequences that the game and website rely on:

* Plot 1 is next to the town square, so early followers live in "Old Town".
* A hidden row **keeps** its plot, so un-hiding brings the person back to the same house.
* Deleting a row **frees** its plot; the next new follower takes it.
* The check `20 parallel inserts give 20 distinct plots` is in the database suite.

### `public.admins` (`02-security.sql`)

`user_id uuid primary key references auth.users(id) on delete cascade`. Row Level Security on; `authenticated` may select only its own row. `02-security.sql` registers the one existing auth user as the admin. It stops with a friendly error if there are 0 logins ("create your admin user first") or more than 1 ("delete the extra ones").

`public.is_admin()`: stable SQL function, `set search_path = ''`, execute granted to `authenticated` only (revoked from `public` and `anon`). All write policies use it.

### Grants and policies on `followers`

| Role | May do | Details |
|---|---|---|
| `anon` (the game, anyone with the publishable key) | `SELECT` only | Column grant on `id, display_name, roblox_username, roblox_user_id, house_style, plot_number, hidden, created_at`. Policy "Visitors can read visible followers": rows with `hidden = false` only. |
| `authenticated` and not admin | `SELECT` | Policy: `hidden = false or is_admin()`, so a stranger with a login sees only visible rows. Cannot write (policies require `is_admin()`). |
| `authenticated` and admin (the owner) | `SELECT` all rows, `DELETE`, `INSERT` and `UPDATE` | INSERT/UPDATE column grants: `display_name, roblox_username, roblox_user_id, house_style, hidden` only. `id`, `plot_number`, `created_at` are never writable from a client. |

### Views (both `security_invoker = on`; `SELECT` granted to `anon` and `authenticated`)

* **`public.public_followers`**: `id, display_name, roblox_username, roblox_user_id, house_style, plot_number, created_at` from `followers` where `hidden = false`. This is what the game downloads.
* **`public.public_city_version`** (`04-city-version.sql`, optional but recommended): one row with `total` (integer), `max_plot` (integer) and `version` (text). `version` is an md5 fingerprint: `md5(string_agg(id|display_name|roblox_username|roblox_user_id|house_style|plot_number|extract(epoch from created_at), ',' order by id))` over `public_followers`. The game asks for this tiny row first and downloads the full list only when `version` differs from the last one it saw. **If you add a column that the game shows or reacts to, add it to this fingerprint**, or the game will not notice edits to that column.

Every SQL file ends with `notify pgrst, 'reload schema'` so Supabase's REST layer sees the change at once. All five files are safe to run again (`if not exists`, `create or replace`, `drop policy if exists`, `drop constraint if exists`).

### Luxury styles migration (`05-luxury-styles.sql`)

Upgrade migration for existing databases created when `house_style` only allowed 1 to 6: drops `followers_house_style_range` if it exists and re-adds `check (house_style between 1 and 9)`. Fresh installs get `1 to 9` directly from `01-tables.sql`, and running `05-luxury-styles.sql` again is harmless.

### Test data (`03-test-data.sql`)

13 fake followers named `demo_*` (one hidden). Two of them use the official Roblox accounts `Roblox` and `builderman` so avatars can be tested. Easy to remove: `delete from public.followers where display_name like 'demo\_%';`

## 2. What the Roblox game sends (`3-roblox-game/scripts/4-SupabaseClient.lua`)

Only `GET`, only with the publishable key.

```
GET {SupabaseUrl}/rest/v1/public_city_version?select=total,max_plot,version
GET {SupabaseUrl}/rest/v1/public_followers?select=id,display_name,roblox_username,roblox_user_id,house_style,plot_number,created_at&plot_number=gt.{N}&order=plot_number.asc&limit=1000
```

* The second call is repeated with `N` = the last `plot_number` of the previous page until a page has fewer than 1000 rows (keyset paging; `PAGE_SIZE` 1000, `MAX_PAGES` 50). It is made only when the version changed (or when the version view is missing, in which case the game falls back to downloading every time).
* Headers: `Accept: application/json` and `apikey: <key>`. `Authorization: Bearer <key>` is added **only** for old-style keys that start with `eyJ`. If Roblox ever refuses to pass the `apikey` header, the client switches (once, for the rest of the server's life) to `&apikey=<key>` in the URL.
* The client refuses to run with a key that starts with `sb_secret_` or whose JWT payload says `service_role` (`Client.checkConfig()` returns false plus an all-caps "STOP" message). `SupabaseUrl` must match `^https://[%w%-%.]+$` after trimming spaces, trailing slashes and a trailing `/rest/v1`.
* Error classes (each has a plain-English message): `http_off` (Allow HTTP Requests is off), `network`, `auth` (401/403), `missing` (404, SQL not run), `rate` (429), `server` (5xx), `other`.
* Polling and back-off live in `7-FollowerSync.lua`: interval = clamp(`SyncIntervalSeconds`, 30, 60) plus jitter; after failures wait `min(interval * 2^min(failures,3), 300)` seconds; a `Retry-After` header is honoured (up to 600 s).
* Safety net: an empty answer must arrive **twice in a row** before the game removes all houses. Every row is re-validated in `cleanRow` with the same patterns as the database; bad or duplicate rows are skipped with a warning.

## 3. What the admin website sends (`2-admin-website/app.js`, supabase-js 2)

| Action | Call |
|---|---|
| Sign in / out | `db.auth.signInWithPassword({email, password})`, `db.auth.signOut()` |
| Am I the admin? | `db.from("admins").select("user_id").maybeSingle()` (if no row: sign out and show "this login is not the admin") |
| Load everything | `db.from("followers").select("*").order("plot_number").range(from, from + 999)` in pages of 1000 |
| Add one | `insert({display_name, roblox_username or null, house_style}).select()` |
| Bulk add | `insert(chunk).select()` in chunks of 100 |
| Edit | `update(patch).eq("id", id).select().maybeSingle()` |
| Hide / Show | `update({hidden: !hidden}).eq("id", id)` |
| Delete | `delete().eq("id", id).select()` |

The page refuses to start with a placeholder or secret key and shows a "Setup needed" message instead (`isSecretKey`, `showSetup`).

## 4. Privacy facts (read before changing anything that is shown)

* Only the Instagram name (`display_name`), the join date, the plot number and the house style name are ever shown or sent to a player's screen. The click card payload is exactly `{name, joined, plot, style, mine}`.
* `roblox_username` and `roblox_user_id` are used **only on the server** (to load the avatar and to find which house belongs to a joining player). They are not displayed anywhere. **But** the `public_followers` view must contain them for the game to work, so anyone who has the publishable key and the project URL can read them over the REST API (hidden people excluded). The URL and key sit inside the game and the website, so treat those two columns as "readable by anyone determined". Options if that matters: store a salted hash of the username instead and let the owner tell the game another way, or move the avatar lookup into a Supabase Edge Function that the game calls with only the plot number. Not done; decide with the owner.
* Hide must remove a person from everything the game can read. It does (the view filters `hidden = false`), and the game removes the house, sign and character within one poll.
* The test section `privacy` in `tools/lua/tests.lua` checks that no Roblox name, id or other private data appears in the replicated tree, the remote events or the settings folder.

## 5. Constants that exist in more than one place

| Constant | Where |
|---|---|
| Instagram-name pattern `^[a-z0-9._]{1,30}$` | `01-tables.sql` (check), `app.js` (`IG_RE`), `7-FollowerSync.lua` (`cleanRow`), `14-FollowerBoard.lua` (`MAX_NAME` 30) |
| Roblox-name pattern `^[A-Za-z0-9_]{3,20}$` | `01-tables.sql`, `app.js` (`ROBLOX_RE`), `7-FollowerSync.lua` |
| House styles 1 to 9 and their names (1 Cozy cottage, 2 Modern box, 3 Townhouse, 4 Farmhouse, 5 Tall tower, 6 Seaside villa, 7 Luxury villa, 8 Glass penthouse, 9 Royal palace) | `01-tables.sql` & `05-luxury-styles.sql` (check 1..9), `app.js` (`HOUSE_STYLES`), `city.js` (`STYLE_NAMES`), `6-HouseBuilder.lua` (`STYLE_COUNT`, `STYLE_NAMES`) |
| Milestones 100 / 500 / 1000 | `2-Config.lua` (`BeachAt`, `HillAt`, `ParkAt`), `app.js` (`MILESTONES`) |
| Fingerprint columns | `04-city-version.sql`, and what `public_followers` exposes |
| Secret-key detection | `4-SupabaseClient.lua` (`looksLikeSecretKey`), `app.js` (`isSecretKey`) |

## 6. Also change (checklists)

* **New column the game must show or react to:** `01-tables.sql` (new migration file, keep the old ones re-runnable), `02-security.sql` (column grants for `anon` and `authenticated`, view columns), `04-city-version.sql` (fingerprint), `SupabaseClient.lua` (`COLUMNS`), `FollowerSync.lua` (`cleanRow` and the "changed?" comparison), `tools/db-tests/*.sql`, `tools/lua/tests.lua` (fake database rows), then rebuild the `.rbxmx`.
* **New house style:** `01-tables.sql` check (plus a numbered migration file like `05-luxury-styles.sql` for existing databases), `app.js` `HOUSE_STYLES`, `city.js` `STYLE_NAMES`, `6-HouseBuilder.lua` (builder, `STYLE_COUNT`, `STYLE_NAMES`), tests (`tools/lua/tests.lua`, section `geometry`; `tools/db-tests/suite.sql`; `tools/web-tests/`), the guide.
* **Different milestones:** `2-Config.lua` and `app.js` `MILESTONES` and the text in `11-Districts.lua` / `14-FollowerBoard.lua` if names change.
