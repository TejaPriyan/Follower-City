-- ============================================================
-- Follower City - file 2 of 3: who is allowed to do what
--
-- BEFORE you run this, create your admin login:
--   Supabase > Authentication > Users > Add user > Create new user
--   (tick "Auto Confirm User"). It must be the ONLY user in the list.
--
-- Safe to run again.
-- ============================================================

-- ---------- 1. The admin list ----------
-- A tiny table that holds the one account allowed to change followers.
create table if not exists public.admins (
  user_id uuid primary key references auth.users (id) on delete cascade
);

alter table public.admins enable row level security;

revoke all on public.admins from anon, authenticated;
grant select on public.admins to authenticated;

drop policy if exists "Admins can see their own row" on public.admins;
create policy "Admins can see their own row"
  on public.admins for select to authenticated
  using (user_id = (select auth.uid()));

-- Register your login as the admin (only if nobody is registered yet).
do $$
declare
  user_count integer;
begin
  if exists (select 1 from public.admins) then
    return;
  end if;

  select count(*) into user_count from auth.users;

  if user_count = 0 then
    raise exception 'No login found. Create your admin user first (Authentication > Users > Add user > Create new user), then run this file again.';
  elsif user_count > 1 then
    raise exception 'Found % logins but expected only yours. Delete the extra ones under Authentication > Users, then run this file again.', user_count;
  end if;

  insert into public.admins (user_id) select id from auth.users;
end
$$;

-- Helper used by the rules below: "is the person asking the admin?"
create or replace function public.is_admin()
returns boolean
language sql
stable
set search_path = ''
as $$
  select exists (
    select 1 from public.admins a where a.user_id = (select auth.uid())
  );
$$;

revoke execute on function public.is_admin() from public, anon;
grant  execute on function public.is_admin() to authenticated;

-- ---------- 2. Lock down the followers table ----------
alter table public.followers enable row level security;

-- Start from zero, then hand out exactly what is needed.
revoke all on public.followers from anon, authenticated;

-- The game and website visitors (anon) may only read.
grant select (id, display_name, roblox_username, roblox_user_id,
              house_style, plot_number, hidden, created_at)
  on public.followers to anon;

-- Your login (authenticated) may read, add, edit and delete.
-- plot_number, id and created_at can never be changed from the website.
grant select, delete on public.followers to authenticated;
grant insert (display_name, roblox_username, roblox_user_id, house_style, hidden)
  on public.followers to authenticated;
grant update (display_name, roblox_username, roblox_user_id, house_style, hidden)
  on public.followers to authenticated;

-- ---------- 3. The rules (Row Level Security policies) ----------
-- Visitors and the game: visible followers only.
drop policy if exists "Visitors can read visible followers" on public.followers;
create policy "Visitors can read visible followers"
  on public.followers for select to anon
  using (hidden = false);

-- Signed-in users: visible followers, and the admin also sees hidden ones.
drop policy if exists "Signed-in users can read followers" on public.followers;
create policy "Signed-in users can read followers"
  on public.followers for select to authenticated
  using (hidden = false or (select public.is_admin()));

drop policy if exists "Admin can add followers" on public.followers;
create policy "Admin can add followers"
  on public.followers for insert to authenticated
  with check ((select public.is_admin()));

drop policy if exists "Admin can edit followers" on public.followers;
create policy "Admin can edit followers"
  on public.followers for update to authenticated
  using ((select public.is_admin()))
  with check ((select public.is_admin()));

drop policy if exists "Admin can delete followers" on public.followers;
create policy "Admin can delete followers"
  on public.followers for delete to authenticated
  using ((select public.is_admin()));

-- ---------- 4. The public view the Roblox game reads ----------
-- Only visible followers, only the columns the game needs.
create or replace view public.public_followers
with (security_invoker = on) as
  select id, display_name, roblox_username, roblox_user_id,
         house_style, plot_number, created_at
  from public.followers
  where hidden = false;

revoke all on public.public_followers from anon, authenticated;
grant select on public.public_followers to anon, authenticated;

-- Tell Supabase's API to pick up the new rules right away.
notify pgrst, 'reload schema';

select 'Security is on. Admin accounts registered: ' || count(*)::text as result
from public.admins;
