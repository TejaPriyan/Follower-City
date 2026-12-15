-- ============================================================
-- Follower City - file 3 of 3: fake followers for testing
-- Run this once to see the admin website and (later) the game with something in it.
-- Every fake name starts with "demo_" so they are easy to remove.
--
-- "Roblox" and "builderman" are official Roblox accounts. They are only here
-- so you can test avatars in Phase 3. Nobody else's account is used.
-- ============================================================

insert into public.followers (display_name, roblox_username, house_style, hidden) values
  ('demo_maya',         null,         1, false),
  ('demo_leo',          null,         2, false),
  ('demo_priya',        null,         3, false),
  ('demo_sam',          null,         4, false),
  ('demo_nora',         null,         5, false),
  ('demo_kai',          null,         6, false),
  ('demo_zoe',          null,         1, false),
  ('demo_arjun',        null,         2, false),
  ('demo_lina',         null,         3, false),
  ('demo_omar',         null,         4, false),
  ('demo_roblox_test',  'Roblox',     5, false),
  ('demo_builder_test', 'builderman', 6, false),
  ('demo_hidden_one',   null,         1, true)
on conflict do nothing;

select 'Fake followers in the table: ' || count(*)::text as result
from public.followers
where display_name like 'demo\_%';

-- ------------------------------------------------------------
-- When you are done testing, remove every fake follower:
-- select the next line, or paste it into a new query, and run it.
--
-- delete from public.followers where display_name like 'demo\_%';
-- ------------------------------------------------------------
