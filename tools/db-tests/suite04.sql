select id as admin_id from auth.users limit 1 \gset
select gen_random_uuid() as nobody_id \gset

-- baseline: what the game should see right now
select count(*)::text as vis from public.public_followers \gset
select max(plot_number)::text as maxplot from public.public_followers \gset
select plot_number::text as secondplot from public.public_followers order by plot_number desc offset 1 limit 1 \gset
select version as v0 from public.public_city_version \gset

-- ===== who can read it, and what is in it =====
select t.val('v: anon can read it (1 row)', 'anon', null, 'select count(*)::text from public.public_city_version', '1');
select t.val('v: anon total = visible followers', 'anon', null, 'select total::text from public.public_city_version', :'vis');
select t.val('v: anon max_plot = highest visible plot', 'anon', null, 'select max_plot::text from public.public_city_version', :'maxplot');
select t.val('v: version is 32 hex characters', 'anon', null, $$select (version ~ '^[0-9a-f]{32}$')::text from public.public_city_version$$, 'true');
select t.val('v: columns are only total,max_plot,version', 'anon', null, $$select string_agg(column_name, ',' order by ordinal_position) from information_schema.columns where table_name='public_city_version'$$, 'total,max_plot,version');
select t.val('v: a stranger sees the same version as anon', 'authenticated', :'nobody_id', 'select version from public.public_city_version', :'v0');
select t.val('v: even the admin sees visible followers only', 'authenticated', :'admin_id', 'select total::text from public.public_city_version', :'vis');
select t.val('v: anon cannot write through the view', 'anon', null, $$insert into public.public_city_version(total) values (1)$$, '~(permission denied|cannot insert)');
select t.val('v: anon has select only', 'postgres', null, $$select (has_table_privilege('anon','public.public_city_version','select') and not has_table_privilege('anon','public.public_city_version','insert') and not has_table_privilege('anon','public.public_city_version','update') and not has_table_privilege('anon','public.public_city_version','delete'))::text$$, 'true');
select t.val('v: view is security_invoker', 'postgres', null, $$select (reloptions::text like '%security_invoker=on%')::text from pg_class where relname='public_city_version'$$, 'true');

-- ===== every kind of change must change the fingerprint, and undoing it must restore it =====
select t.val('v: rename someone', 'authenticated', :'admin_id', $$with u as (update public.followers set display_name='vtest_renamed' where display_name='demo_kai' returning 1) select count(*)::text from u$$, '1');
select t.val('v: rename changes the version', 'anon', null, format($$select (version <> %L)::text from public.public_city_version$$, :'v0'), 'true');
select t.val('v: rename back', 'authenticated', :'admin_id', $$with u as (update public.followers set display_name='demo_kai' where display_name='vtest_renamed' returning 1) select count(*)::text from u$$, '1');
select t.val('v: version restored after undo (rename)', 'anon', null, 'select version from public.public_city_version', :'v0');

select t.val('v: change a house style', 'authenticated', :'admin_id', $$with u as (update public.followers set house_style = 1 + (house_style % 6) where display_name='demo_zoe' returning 1) select count(*)::text from u$$, '1');
select t.val('v: style change changes the version', 'anon', null, format($$select (version <> %L)::text from public.public_city_version$$, :'v0'), 'true');
select t.val('v: change style back', 'authenticated', :'admin_id', $$with u as (update public.followers set house_style = case when house_style = 1 then 6 else house_style - 1 end where display_name='demo_zoe' returning 1) select count(*)::text from u$$, '1');
select t.val('v: version restored after undo (style)', 'anon', null, 'select version from public.public_city_version', :'v0');

select t.val('v: set a Roblox name', 'authenticated', :'admin_id', $$with u as (update public.followers set roblox_username='Roblox' where display_name='demo_sam' returning 1) select count(*)::text from u$$, '1');
select t.val('v: Roblox name changes the version', 'anon', null, format($$select (version <> %L)::text from public.public_city_version$$, :'v0'), 'true');
select t.val('v: clear the Roblox name', 'authenticated', :'admin_id', $$with u as (update public.followers set roblox_username=null where display_name='demo_sam' returning 1) select count(*)::text from u$$, '1');
select t.val('v: version restored after undo (Roblox name)', 'anon', null, 'select version from public.public_city_version', :'v0');

-- hiding the follower on the highest plot: total drops by one, max_plot drops to the next plot
select t.val('v: hide the follower on the highest plot', 'authenticated', :'admin_id', format($$with u as (update public.followers set hidden = true where plot_number = %s returning 1) select count(*)::text from u$$, :'maxplot'), '1');
select t.val('v: hidden follower leaves the count', 'anon', null, format($$select (total = %s - 1)::text from public.public_city_version$$, :'vis'), 'true');
select t.val('v: max_plot drops to the next visible plot', 'anon', null, 'select max_plot::text from public.public_city_version', :'secondplot');
select t.val('v: hiding changes the version', 'anon', null, format($$select (version <> %L)::text from public.public_city_version$$, :'v0'), 'true');
select t.val('v: show them again', 'authenticated', :'admin_id', format($$with u as (update public.followers set hidden = false where plot_number = %s returning 1) select count(*)::text from u$$, :'maxplot'), '1');
select t.val('v: version restored after undo (hide)', 'anon', null, 'select version from public.public_city_version', :'v0');

-- editing someone who is already hidden must not disturb the game
select t.val('v: edit an already-hidden follower', 'authenticated', :'admin_id', $$with u as (update public.followers set display_name='demo_hidden_two', house_style = 2 where display_name='demo_hidden_one' returning 1) select count(*)::text from u$$, '1');
select t.val('v: hidden edits do not change the version', 'anon', null, 'select version from public.public_city_version', :'v0');
select t.val('v: put the hidden follower back', 'authenticated', :'admin_id', $$with u as (update public.followers set display_name='demo_hidden_one', house_style = 1 where display_name='demo_hidden_two' returning 1) select count(*)::text from u$$, '1');

-- adding and deleting
select t.val('v: add a follower', 'authenticated', :'admin_id', $$with i as (insert into public.followers(display_name) values ('vtest_added') returning 1) select count(*)::text from i$$, '1');
select t.val('v: total goes up by one', 'anon', null, format($$select (total = %s + 1)::text from public.public_city_version$$, :'vis'), 'true');
select t.val('v: adding changes the version', 'anon', null, format($$select (version <> %L)::text from public.public_city_version$$, :'v0'), 'true');
select t.val('v: delete them again', 'authenticated', :'admin_id', $$with d as (delete from public.followers where display_name='vtest_added' returning 1) select count(*)::text from d$$, '1');
select t.val('v: version restored after undo (add)', 'anon', null, 'select version from public.public_city_version', :'v0');

-- two different cities must never share a fingerprint, and the same city always does
select t.val('v: reading it twice gives the same answer', 'anon', null, 'select (select version from public.public_city_version) = (select version from public.public_city_version) ', 'true');

-- an empty city is fine
begin;
delete from public.followers;
select t.val('v: empty city: total 0, max_plot 0, version = md5 of nothing', 'anon', null, $$select total::text || ',' || max_plot::text || ',' || (version = md5(''))::text from public.public_city_version$$, '0,0,true');
rollback;
select t.val('v: rollback kept the data', 'anon', null, 'select total::text from public.public_city_version', :'vis');
