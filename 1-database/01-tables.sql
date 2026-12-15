-- ============================================================
-- Follower City - file 1 of 3: the table
-- Paste this whole file into Supabase > SQL Editor > New query > Run.
-- It is safe to run again; it will not delete your followers.
-- ============================================================

create table if not exists public.followers (
  id              bigint generated always as identity primary key,
  display_name    text        not null,                -- the Instagram name shown on the sign
  roblox_username text,                                -- optional
  roblox_user_id  bigint,                              -- optional, skips the username lookup
  house_style     integer     not null default 1,      -- 1 to 9
  plot_number     integer     not null,                -- filled in automatically below
  hidden          boolean     not null default false,  -- true = removed from the city
  created_at      timestamptz not null default now(),

  -- Instagram names are lowercase letters, numbers, dots and underscores, up to 30.
  -- Enforcing that here also means real names (with spaces) can never be saved by accident.
  constraint followers_display_name_format
    check (display_name ~ '^[a-z0-9._]{1,30}$'),
  constraint followers_roblox_username_format
    check (roblox_username is null or roblox_username ~ '^[A-Za-z0-9_]{3,20}$'),
  constraint followers_roblox_user_id_positive
    check (roblox_user_id is null or roblox_user_id > 0),
  constraint followers_house_style_range
    check (house_style between 1 and 9),
  constraint followers_plot_number_positive
    check (plot_number > 0),

  constraint followers_display_name_key unique (display_name),
  constraint followers_plot_number_key  unique (plot_number)
);

-- Automatic plot numbers: every new follower gets the lowest free plot.
-- Plot 1 is the center of town, so early followers end up in Old Town.
create or replace function public.assign_plot_number()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Take turns: if two followers are added at the same moment, they queue up here.
  perform pg_advisory_xact_lock(724001);

  select s.n
    into new.plot_number
    from generate_series(
           1,
           coalesce((select max(f.plot_number) from public.followers f), 0) + 1
         ) as s(n)
   where not exists (select 1 from public.followers f where f.plot_number = s.n)
   order by s.n
   limit 1;

  return new;
end;
$$;

drop trigger if exists followers_assign_plot_number on public.followers;
create trigger followers_assign_plot_number
  before insert on public.followers
  for each row
  execute function public.assign_plot_number();

-- Tell Supabase's API to pick up the new table right away.
notify pgrst, 'reload schema';

select 'Table ready. Followers in it right now: ' || count(*)::text as result
from public.followers;
