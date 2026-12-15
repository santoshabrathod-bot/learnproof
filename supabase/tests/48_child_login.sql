\set ON_ERROR_STOP 1
create schema if not exists t;
create or replace function t.ok(cond boolean, msg text) returns void language plpgsql as $$
begin if cond is not true then raise exception 'FAIL: %', msg; end if; raise notice 'ok: %', msg; end $$;
create or replace function t.fails(stmt text, msg text) returns void language plpgsql as $$
begin begin execute stmt; exception when others then raise notice 'ok: % (%)', msg, sqlerrm; return; end;
  raise exception 'FAIL: expected an error: %', msg; end $$;
grant usage on schema t to authenticated;
grant execute on all functions in schema t to authenticated;

insert into auth.users (email, raw_user_meta_data) values
  ('cp1@test', '{"role":"parent","full_name":"Parent One","adult_attested":"true"}'),
  ('cp2@test', '{"role":"parent","full_name":"Parent Two","adult_attested":"true"}');
select id as cp1 from auth.users where email = 'cp1@test' \gset
select id as cp2 from auth.users where email = 'cp2@test' \gset
select current_policy_version() as pv \gset

set role authenticated;
select set_config('request.jwt.claim.sub', :'cp1', false);
select create_child('Tiny Kid', 6::smallint, null, 'mother', :'pv') as kid \gset
select set_config('request.jwt.claim.sub', :'cp2', false);
select create_child('Other Kid', 6::smallint, null, 'father', :'pv') as kid2 \gset

-- Parent One checks a username for their own child.
select set_config('request.jwt.claim.sub', :'cp1', false);
select t.ok(child_login_precheck(:'kid', ' Tiny.Kid_1 ') = 'tiny.kid_1', 'precheck normalises the username');
select t.fails(format($$select child_login_precheck(%L, 'ab')$$, :'kid'), 'too short is rejected');
select t.fails(format($$select child_login_precheck(%L, '1abc')$$, :'kid'), 'must start with a letter');
select t.fails(format($$select child_login_precheck(%L, 'tinykid')$$, :'kid2'), 'cannot check for another parent''s child');

-- Simulate the server creating the auth user and marking it, as the service role.
reset role;
insert into auth.users (email, raw_user_meta_data) values ('tinykid@child.test', '{"role":"student","full_name":"Tiny Kid"}');
select id as kidlogin from auth.users where email = 'tinykid@child.test' \gset
update profiles set username = 'tinykid', created_by_parent = :'cp1' where id = :'kidlogin';
set role authenticated;

-- Another parent cannot attach it, nor attach it to their own child.
select set_config('request.jwt.claim.sub', :'cp2', false);
select t.fails(format($$select attach_child_login(%L, %L)$$, :'kid2', :'kidlogin'), 'other parent cannot attach someone else''s login');
-- Parent One attaches.
select set_config('request.jwt.claim.sub', :'cp1', false);
select attach_child_login(:'kid', :'kidlogin');
select t.ok((select profile_id from students where id = :'kid') = :'kidlogin', 'login is attached to the child');
select t.fails(format($$select attach_child_login(%L, %L)$$, :'kid', :'kidlogin'), 'cannot attach twice');
select t.fails(format($$select child_login_precheck(%L, 'other')$$, :'kid'), 'child with a login cannot get another');
select t.fails($$select child_login_precheck((select id from students where full_name='Other Kid'), 'tinykid')$$, 'cannot probe usernames through another parent''s child');

-- The child sees their own record.
select set_config('request.jwt.claim.sub', :'kidlogin', false);
select t.ok((select count(*) from students) = 1, 'the child sees only their own record');
reset role;
select t.ok((select count(*) from audit_events where action = 'student.login_created_by_parent') = 1, 'audit event is written');
