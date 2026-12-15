-- Content Studio M2: reviewers, routes, versions, review workflow and access.
\set ON_ERROR_STOP 1
select set_config('request.jwt.claim.role', '', false);
insert into auth.users (email, raw_user_meta_data) values
  ('cs_admin@test', '{"role":"educator","full_name":"Studio Admin"}'),
  ('cs_int@test', '{"role":"educator","full_name":"Internal Reviewer"}'),
  ('cs_ext@test', '{"role":"educator","full_name":"External Expert"}'),
  ('cs_ext2@test', '{"role":"educator","full_name":"Other Expert"}'),
  ('cs_parent@test', '{"role":"parent","full_name":"Studio Parent","adult_attested":"true"}');
select id as adm from auth.users where email = 'cs_admin@test' \gset
select id as int1 from auth.users where email = 'cs_int@test' \gset
select id as ext1 from auth.users where email = 'cs_ext@test' \gset
select id as ext2 from auth.users where email = 'cs_ext2@test' \gset
select id as par from auth.users where email = 'cs_parent@test' \gset
select set_config('request.jwt.claim.role', 'service_role', false);
update profiles set role = 'admin' where id = :'adm';
select set_config('request.jwt.claim.role', '', false);
select id as topic from topics where title = 'Multiplying two fractions' and is_custom = false \gset
select id as topic2 from topics where title = 'Equivalent fractions' limit 1 \gset

select t.ok((select count(*) = 6 from workout_templates) and
            (select array_agg(code order by parameter_code) = array['brain_dump','mythbuster','domino_chain','mission_simulator','sniper_mode','unscaffold_ladder'] from workout_templates),
            'six templates, one per parameter in order');

-- Only an admin sets reviewers.
select set_config('request.jwt.claim.sub', :'par', false);
set role authenticated;
select t.fails(format($$select public.admin_set_reviewer(%L, 'internal', true)$$, :'par'), 'a parent cannot appoint a reviewer');
select t.ok((select count(*) = 0 from workout_templates), 'parents cannot read templates');
reset role;
select set_config('request.jwt.claim.sub', :'adm', false);
set role authenticated;
select public.admin_set_reviewer(:'int1', 'internal', true);
select public.admin_set_reviewer(:'ext1', 'external', true);
select public.admin_set_reviewer(:'ext2', 'external', true);
select t.fails($$select public.admin_set_reviewer(gen_random_uuid(), 'internal', true)$$, 'unknown account is rejected');

-- Routes: settings and the rule that a score-feeding item never goes real-time.
select t.fails($$select public.content_route_policy_set('content.route_feeds_score', 'realtime')$$, 'score-feeding content cannot be set to real-time by policy');
select public.content_route_policy_set('content.route_default', 'admin');
select public.content_create('sniper_mode', :'topic', null, 'foundation', 'Milk, eggs and a jug',
  '{"parameter":"P5","prompt":"Sample","expected_answer":"1/2 cup"}',
  '{"steps":[{"id":"a","marks":2},{"id":"b","marks":1}],"hint_ladder":["Read the question again"]}') as c1 \gset
select t.ok((select status = 'draft' and approval_route = 'admin' and parameter_code = 'P5' and current_version = 1 from content_items where id = :'c1'), 'created as a draft on the admin route with the template''s parameter');
select t.fails(format($$select public.content_create('nope', %L, null, 'foundation', 'Unknown template', '{}', '{"steps":[{"marks":1}]}')$$, :'topic'), 'unknown template is rejected');
select public.content_create('unscaffold_ladder', :'topic', null, 'mastery', 'Form B item', '{"parameter":"P6","expected_answer":"2/5"}',
  '{"steps":[{"id":"a","marks":3}]}', true) as c2 \gset
select t.fails(format($$select public.content_set_route(%L, 'realtime')$$, :'c2'), 'score-feeding item cannot use real-time');
select public.content_set_route(:'c1', 'external');
select public.content_set_route(:'c1', 'admin');

-- Review on the admin route: needs checks to pass.
select public.content_submit(:'c1');
select t.fails(format($$select public.content_decide(%L, 1, 'reject')$$, :'c1'), 'a rejection needs a reason');
select t.ok((public.content_decide(:'c1', 1, 'approve', 'Looks right')->>'passed')::boolean, 'approval runs the deterministic checks');
select t.ok((select status = 'approved' and approved_version = 1 from content_items where id = :'c1'), 'approved version recorded');
select t.ok((select count(*) = 1 from content_decisions where content_id = :'c1' and decision = 'approve' and decided_by = :'adm' and route = 'admin'), 'decision stored with who and route');
select t.fails(format($$select public.content_decide(%L, 1, 'approve')$$, :'c1'), 'cannot decide twice');

-- A duplicate is caught by the check.
select public.content_create('sniper_mode', :'topic', null, 'foundation', 'Milk, eggs and a jug copy',
  '{"parameter":"P5","prompt":"Sample","expected_answer":"1/2 cup"}', '{"steps":[{"id":"a","marks":3}]}') as c3 \gset
select public.content_submit(:'c3');
select t.fails(format($$select public.content_decide(%L, 1, 'approve')$$, :'c3'), 'a duplicate cannot be approved');
reset role;
select t.ok(not (public.content_check(:'c3', 1)->>'not_duplicate')::boolean, 'duplicate flagged');
set role authenticated;
select public.content_decide(:'c3', 1, 'reject', 'Duplicate of an approved item');
select t.ok((select status = 'rejected' from content_items where id = :'c3'), 'rejected with a reason');

-- A new version keeps the approved one in force until it is approved itself.
select public.content_add_version(:'c1', '{"parameter":"P5","prompt":"Sample v2","expected_answer":"1/2 cup"}', '{"steps":[{"id":"a","marks":3}]}') as v2 \gset
select t.ok(:'v2' = 2 and (select status = 'approved' and approved_version = 1 and current_version = 2 from content_items where id = :'c1'), 'a new version leaves the approved one live');
select t.ok((select count(*) = 2 from content_versions where content_id = :'c1'), 'version history kept');
select t.fails(format($$update content_versions set body = '{}' where content_id = %L$$, :'c1'), 'versions cannot be edited');

-- External route: only the assigned external reviewer decides.
select public.content_set_route(:'c2', 'external');
select public.content_submit(:'c2');
select t.fails(format($$select public.content_assign_reviewer(%L, %L)$$, :'c2', :'int1'), 'an internal reviewer cannot be assigned as external');
select public.content_assign_reviewer(:'c2', :'ext1');
select t.fails(format($$select public.content_decide(%L, 1, 'approve')$$, :'c2'), 'even an admin cannot decide an external item');
reset role;

select set_config('request.jwt.claim.sub', :'ext2', false);
set role authenticated;
select t.ok((select count(*) = 0 from content_items), 'an unassigned expert sees nothing');
select t.fails(format($$select public.content_decide(%L, 1, 'approve')$$, :'c2'), 'an unassigned expert cannot decide');
reset role;
select set_config('request.jwt.claim.sub', :'ext1', false);
set role authenticated;
select t.ok((select count(*) = 1 and min(id::text) = :'c2' from content_items), 'the assigned expert sees only that item');
select t.ok((select count(*) = 1 from content_versions) and (select count(*) = 0 from content_decisions), 'expert sees its version, not other decisions');
select public.content_decide(:'c2', 1, 'approve', 'Checked the maths');
select t.ok((select count(*) = 0 from content_items), 'access ends once the expert has decided');
select t.fails(format($$select public.content_create('sniper_mode', %L, null, 'foundation', 'No rights', '{}', '{"steps":[{"marks":1}]}')$$, :'topic'), 'an external expert cannot create content');
reset role;

select set_config('request.jwt.claim.sub', :'adm', false);
set role authenticated;
select t.ok((select status = 'approved' and approved_version = 1 from content_items where id = :'c2') and (select count(*) = 1 from content_decisions where content_id = :'c2' and route = 'external' and decided_by = :'ext1'), 'external approval recorded with the expert and route');
reset role;

-- Internal reviewer can create and approve on the admin route.
select set_config('request.jwt.claim.sub', :'int1', false);
set role authenticated;
select public.content_create('mythbuster', :'topic', null, 'foundation', 'Product is bigger', '{"parameter":"P2","expected_answer":"1/8"}', '{"steps":[{"id":"a","marks":2}]}') as c4 \gset
select public.content_submit(:'c4');
select (public.content_decide(:'c4', 1, 'approve')->>'passed')::boolean as ok4 \gset
select t.ok(:'ok4'::boolean, 'internal reviewer approves on the admin route');
select t.fails($$select public.content_route_policy_set('content.route_default', 'external')$$, 'a reviewer cannot change route policy');
reset role;

-- Real-time route is never approved through review.
select set_config('request.jwt.claim.sub', :'adm', false);
set role authenticated;
select public.content_route_policy_set('content.route_default', 'realtime');
select public.content_create('domino_chain', :'topic2', null, 'challenge', 'Live practice item', '{"parameter":"P3","expected_answer":"a,b,c"}', '{"steps":[{"id":"a","marks":1}]}') as c5 \gset
select t.ok((select approval_route = 'realtime' from content_items where id = :'c5'), 'default route policy applies to new items');
select t.fails(format($$select public.content_submit(%L)$$, :'c5'), 'real-time items are not submitted for review');
select public.content_route_policy_set('content.route_default', 'admin');
reset role;

-- Families see none of it.
select set_config('request.jwt.claim.sub', :'par', false);
set role authenticated;
select t.ok((select count(*) = 0 from content_items) and (select count(*) = 0 from content_versions) and (select count(*) = 0 from content_rubrics)
        and (select count(*) = 0 from content_decisions) and (select count(*) = 0 from content_reviewers), 'parents cannot read any studio table');
reset role;
select t.ok((select count(*) >= 5 from audit_events where action like 'content.%'), 'studio actions are in the audit log');
