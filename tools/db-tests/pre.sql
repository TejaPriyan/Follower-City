-- Fake the bits of Supabase that the project SQL relies on.
do $$ begin
  begin create role anon nologin; exception when duplicate_object then null; end;
  begin create role authenticated nologin; exception when duplicate_object then null; end;
  begin create role service_role nologin bypassrls; exception when duplicate_object then null; end;
end $$;

create schema auth;
create table auth.users (id uuid primary key default gen_random_uuid(), email text unique);
create function auth.uid() returns uuid language sql stable as
$$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;

grant usage on schema public to anon, authenticated, service_role;
grant usage on schema auth   to anon, authenticated, service_role;
grant execute on function auth.uid() to anon, authenticated, service_role;

-- OLD Supabase behaviour: every new table/function in public is auto-granted to the API roles.
\if :old
alter default privileges for role postgres in schema public grant all on tables    to anon, authenticated, service_role;
alter default privileges for role postgres in schema public grant all on sequences to anon, authenticated, service_role;
alter default privileges for role postgres in schema public grant execute on functions to anon, authenticated, service_role;
\endif

-- test helpers
create schema t;
create function t.val(label text, role_name text, uid uuid, q text, expected text) returns void
language plpgsql as $$
declare got text;
begin
  begin
    execute format('set local role %I', role_name);
    perform set_config('request.jwt.claim.sub', coalesce(uid::text, ''), true);
    execute q into got;
  exception when others then
    got := 'ERR: ' || sqlerrm;
  end;
  reset role;
  if got = expected or (expected like '~%' and got ~ substr(expected, 2)) then
    raise notice 'PASS  % [%]', label, got;
  else
    raise notice 'FAIL  % -> got [%] expected [%]', label, got, expected;
  end if;
end $$;
