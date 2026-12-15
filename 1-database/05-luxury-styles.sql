-- ============================================================
-- Follower City - file 5 (upgrade migration: luxury house styles 7 to 9)
--
-- What it does: unlocks house styles 7, 8 and 9 on an existing database
-- so you can award luxury upgrade houses (Luxury villa, Glass penthouse,
-- Royal palace) from the admin website.
--
-- Paste this whole file into Supabase > SQL Editor > New query > Run.
-- Run it AFTER file 1. It is safe to run again; it will not delete your followers.
-- ============================================================

alter table public.followers
  drop constraint if exists followers_house_style_range;

alter table public.followers
  add constraint followers_house_style_range
    check (house_style between 1 and 9);

-- Tell Supabase's API to pick up the updated rule right away.
notify pgrst, 'reload schema';

select 'Luxury house styles (1 to 9) are ready. Followers in the city right now: ' || count(*)::text as result
from public.followers;
