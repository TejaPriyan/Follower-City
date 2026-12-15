-- ============================================================
-- Follower City - file 4 (OPTIONAL, but recommended once the game is running)
--
-- What it does: gives the Roblox game a tiny "has anything changed?" check.
-- Instead of downloading your whole follower list every 45 seconds, the game
-- downloads one short line (a fingerprint). It only downloads the full list
-- when the fingerprint is different. That keeps your Supabase usage very low,
-- even with thousands of followers and many game servers.
--
-- You can skip this file. The game works without it (it just downloads more).
-- Run it AFTER files 1 and 2. Safe to run again.
--
-- Privacy: it is built on the public_followers view from file 2, so it can
-- never include hidden followers, and it only shows a count and a fingerprint,
-- never a name.
-- ============================================================

create or replace view public.public_city_version
with (security_invoker = on) as
  select
    count(*)::integer                           as total,
    coalesce(max(plot_number), 0)::integer      as max_plot,
    md5(coalesce(string_agg(
      id::text
        || '|' || display_name
        || '|' || coalesce(roblox_username, '')
        || '|' || coalesce(roblox_user_id::text, '')
        || '|' || house_style::text
        || '|' || plot_number::text
        || '|' || coalesce(extract(epoch from created_at)::text, ''),
      ',' order by id
    ), ''))                                     as version
  from public.public_followers;

-- Same rule as everything else: the game (anon) may only read.
revoke all on public.public_city_version from anon, authenticated;
grant select on public.public_city_version to anon, authenticated;

-- Tell Supabase's API to pick up the new view right away.
notify pgrst, 'reload schema';

select 'City version check is ready. Followers visible to the game right now: ' || count(*)::text as result
from public.public_followers;
