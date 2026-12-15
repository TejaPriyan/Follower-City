select id as admin_id from auth.users limit 1 \gset
select gen_random_uuid() as nobody_id \gset

-- ===== anon (the Roblox game / any visitor) =====
select t.val('anon: view shows 12 visible',        'anon', null, 'select count(*)::text from public.public_followers', '12');
select t.val('anon: base table hides hidden row',  'anon', null, 'select count(*)::text from public.followers', '12');
select t.val('anon: no hidden=true rows',          'anon', null, 'select count(*)::text from public.followers where hidden', '0');
select t.val('anon: cannot insert',  'anon', null, $$insert into public.followers(display_name) values ('anon_try')$$, '~permission denied');
select t.val('anon: cannot update',  'anon', null, $$update public.followers set display_name='x'$$, '~permission denied');
select t.val('anon: cannot delete',  'anon', null, $$delete from public.followers$$, '~permission denied');
select t.val('anon: cannot read admins', 'anon', null, 'select count(*)::text from public.admins', '~permission denied');
select t.val('anon: cannot call is_admin', 'anon', null, 'select public.is_admin()::text', '~permission denied');
select t.val('anon: view columns only', 'anon', null, $$select string_agg(column_name, ',' order by ordinal_position) from information_schema.columns where table_name='public_followers'$$, 'id,display_name,roblox_username,roblox_user_id,house_style,plot_number,created_at');

-- ===== signed-in but NOT the admin (e.g. someone who got a login) =====
select t.val('stranger: sees 12 visible only', 'authenticated', :'nobody_id', 'select count(*)::text from public.followers', '12');
select t.val('stranger: cannot insert', 'authenticated', :'nobody_id', $$insert into public.followers(display_name) values ('stranger')$$, '~row-level security');
select t.val('stranger: update touches 0 rows', 'authenticated', :'nobody_id', $$with u as (update public.followers set display_name='hacked' returning 1) select count(*)::text from u$$, '0');
select t.val('stranger: delete touches 0 rows', 'authenticated', :'nobody_id', $$with d as (delete from public.followers returning 1) select count(*)::text from d$$, '0');
select t.val('stranger: cannot add self to admins', 'authenticated', :'nobody_id', format($$insert into public.admins values (%L)$$, :'nobody_id'), '~permission denied');
select t.val('stranger: sees no admin row', 'authenticated', :'nobody_id', 'select count(*)::text from public.admins', '0');

-- ===== the admin =====
select t.val('admin: sees all 13 incl. hidden', 'authenticated', :'admin_id', 'select count(*)::text from public.followers', '13');
select t.val('admin: view still hides hidden', 'authenticated', :'admin_id', 'select count(*)::text from public.public_followers', '12');
select t.val('admin: sees own admin row', 'authenticated', :'admin_id', 'select count(*)::text from public.admins', '1');
select t.val('admin: is_admin true', 'authenticated', :'admin_id', 'select public.is_admin()::text', 'true');
select t.val('admin: insert gets next plot (14)', 'authenticated', :'admin_id', $$with i as (insert into public.followers(display_name) values ('new_one') returning plot_number) select plot_number::text from i$$, '14');
select t.val('admin: bulk insert plots in order', 'authenticated', :'admin_id', $$with i as (insert into public.followers(display_name, house_style) values ('multi_a',1),('multi_b',2),('multi_c',3) returning display_name, plot_number) select string_agg(display_name||':'||plot_number, ',' order by plot_number) from i$$, 'multi_a:15,multi_b:16,multi_c:17');
select t.val('admin: cannot choose plot_number', 'authenticated', :'admin_id', $$insert into public.followers(display_name, plot_number) values ('sneaky', 99)$$, '~permission denied');
select t.val('admin: cannot choose id', 'authenticated', :'admin_id', $$insert into public.followers(id, display_name) values (999, 'sneaky2')$$, '~non-DEFAULT value');
select t.val('admin: cannot change plot_number', 'authenticated', :'admin_id', $$update public.followers set plot_number = 500 where display_name='new_one'$$, '~permission denied');
select t.val('admin: can rename', 'authenticated', :'admin_id', $$with u as (update public.followers set display_name='renamed_one' where display_name='new_one' returning display_name) select display_name from u$$, 'renamed_one');
select t.val('admin: duplicate name rejected', 'authenticated', :'admin_id', $$insert into public.followers(display_name) values ('demo_kai')$$, '~duplicate key');
select t.val('admin: real name with space rejected', 'authenticated', :'admin_id', $$insert into public.followers(display_name) values ('John Smith')$$, '~followers_display_name_format');
select t.val('admin: uppercase rejected', 'authenticated', :'admin_id', $$insert into public.followers(display_name) values ('UPPER')$$, '~followers_display_name_format');
select t.val('admin: 31 chars rejected', 'authenticated', :'admin_id', $$insert into public.followers(display_name) values (repeat('a',31))$$, '~followers_display_name_format');
select t.val('admin: styles 1..9 accepted', 'authenticated', :'admin_id', $$with i as (insert into public.followers(display_name, house_style) values ('style_1',1),('style_2',2),('style_3',3),('style_4',4),('style_5',5),('style_6',6),('style_7',7),('style_8',8),('style_9',9) returning house_style) select string_agg(house_style::text, ',' order by house_style) from i$$, '1,2,3,4,5,6,7,8,9');
select t.val('admin: style 0 rejected', 'authenticated', :'admin_id', $$insert into public.followers(display_name, house_style) values ('style_zero', 0)$$, '~followers_house_style_range');
select t.val('admin: style 10 rejected', 'authenticated', :'admin_id', $$insert into public.followers(display_name, house_style) values ('style_ten', 10)$$, '~followers_house_style_range');
select t.val('admin: short roblox name rejected', 'authenticated', :'admin_id', $$insert into public.followers(display_name, roblox_username) values ('rb_short','ab')$$, '~followers_roblox_username_format');
select t.val('admin: roblox name with space rejected', 'authenticated', :'admin_id', $$insert into public.followers(display_name, roblox_username) values ('rb_space','bad name')$$, '~followers_roblox_username_format');
select t.val('admin: delete frees plot 2', 'authenticated', :'admin_id', $$with d as (delete from public.followers where display_name='demo_leo' returning 1) select count(*)::text from d$$, '1');
select t.val('admin: next add reuses plot 2', 'authenticated', :'admin_id', $$with i as (insert into public.followers(display_name) values ('refill_two') returning plot_number) select plot_number::text from i$$, '2');
select t.val('admin: hide one', 'authenticated', :'admin_id', $$with u as (update public.followers set hidden = true where display_name='demo_maya' returning 1) select count(*)::text from u$$, '1');
select t.val('anon: hidden person gone from view', 'anon', null, $$select count(*)::text from public.public_followers where display_name='demo_maya'$$, '0');
select t.val('admin: still sees hidden person', 'authenticated', :'admin_id', $$select count(*)::text from public.followers where display_name='demo_maya'$$, '1');
select t.val('admin: show again', 'authenticated', :'admin_id', $$with u as (update public.followers set hidden = false where display_name='demo_maya' returning 1) select count(*)::text from u$$, '1');

-- ===== grants as the catalog sees them =====
select t.val('catalog: anon cannot insert', 'postgres', null, $$select has_table_privilege('anon','public.followers','insert')::text$$, 'false');
select t.val('catalog: anon cannot touch admins', 'postgres', null, $$select has_table_privilege('anon','public.admins','select')::text$$, 'false');
select t.val('catalog: view is security_invoker', 'postgres', null, $$select (reloptions::text like '%security_invoker=on%')::text from pg_class where relname='public_followers'$$, 'true');
select t.val('catalog: RLS on followers+admins', 'postgres', null, $$select count(*)::text from pg_class where relname in ('followers','admins') and relrowsecurity$$, '2');
