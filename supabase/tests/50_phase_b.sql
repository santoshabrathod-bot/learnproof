-- Phase B: points, levels, streak, gifts, rematch.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('rb_p@test', '{"role":"parent","full_name":"RB Parent","adult_attested":"true"}'),
  ('rb_q@test', '{"role":"parent","full_name":"RB Other","adult_attested":"true"}');
select id as bp from auth.users where email = 'rb_p@test' \gset
select id as bq from auth.users where email = 'rb_q@test' \gset
select current_policy_version() as pv \gset
select content_id as sn from content_versions where fingerprint = 'seed-sniper-1' \gset
select set_config('request.jwt.claim.role', '', false);
select set_config('request.jwt.claim.sub', :'bp', false);
set role authenticated;
select public.create_child('RB Kid', 7::smallint, null, 'mother', :'pv') as kid \gset
select t.ok((public.rw_summary(:'kid')->>'xp')::int = 0 and (public.rw_summary(:'kid')->>'level')::int = 1 and (public.rw_summary(:'kid')->>'streak')::int = 0, 'a new child starts at 0 points, level 1, no streak');
select set_config('request.jwt.claim.sub', :'bq', false);
select t.fails(format($$select public.rw_summary(%L)$$, :'kid'), 'another family cannot read points');
select t.fails(format($$select public.rw_gift_add(%L, 'x', 2)$$, :'kid'), 'another parent cannot add a gift');
select set_config('request.jwt.claim.sub', :'bp', false);

-- Finished workouts worked out on the server: 90% = 10 + 9*2 = 28 points each.
reset role;
insert into public.workout_assignments (student_id, content_id, content_version) select :'kid', :'sn', 1;
insert into public.workout_attempts (assignment_id, student_id, content_id, content_version, status, started_at, completed_at, summary)
select (select id from public.workout_assignments where student_id = :'kid' limit 1), :'kid', :'sn', 1, 'completed', now() - interval '3 hours', now() - interval '3 hours', '{"percent": 90}'
from generate_series(1, 7);
set role authenticated;
select set_config('request.jwt.claim.sub', :'bp', false);
select t.ok((public.rw_summary(:'kid')->>'xp')::int = 5 * 28, 'only five finishes a day earn points (140)');
select t.ok((public.rw_summary(:'kid')->>'level')::int = 3 and (public.rw_summary(:'kid')->>'next_level_xp')::int = 220, '140 points is level 3, next at 220');
select t.ok((public.rw_summary(:'kid')->>'streak')::int = 1, 'one day of practice is a streak of 1');

-- Forgiving streak: a day missed does not break it, two do.
reset role;
insert into public.workout_attempts (assignment_id, student_id, content_id, content_version, status, started_at, completed_at, summary)
select (select id from public.workout_assignments where student_id = :'kid' limit 1), :'kid', :'sn', 1, 'completed', now() - (d || ' days')::interval, now() - (d || ' days')::interval, '{"percent": 50}'
from unnest(array[2, 4]) d;
set role authenticated;
select set_config('request.jwt.claim.sub', :'bp', false);
select t.ok((public.rw_summary(:'kid')->>'streak')::int = 3, 'practice today, 2 and 4 days ago: one missed day each time keeps the streak (3)');
reset role;
insert into public.workout_attempts (assignment_id, student_id, content_id, content_version, status, started_at, completed_at, summary)
select (select id from public.workout_assignments where student_id = :'kid' limit 1), :'kid', :'sn', 1, 'completed', now() - interval '8 days', now() - interval '8 days', '{"percent": 50}';
set role authenticated;
select set_config('request.jwt.claim.sub', :'bp', false);
select t.ok((public.rw_summary(:'kid')->>'streak')::int = 3, 'a gap of three or more days ends the streak');

-- Rematch: latest score and the earlier one within 48 hours.
select t.ok((select (x->>'active')::boolean from jsonb_array_elements(public.rw_ghosts(:'kid')) x where x->>'content_id' = :'sn'), 'a rematch is open after a recent finish');
select t.ok((select (x->>'percent')::numeric = 90 from jsonb_array_elements(public.rw_ghosts(:'kid')) x where x->>'content_id' = :'sn'), 'the rematch shows the earlier score');

-- Gifts.
select public.rw_gift_add(:'kid', 'Ice cream trip', 4) as g1 \gset
select public.rw_gift_add(:'kid', 'Book of choice', 3) as g2 \gset
select t.fails(format($$select public.rw_gift_add(%L, 'Too early', 1)$$, :'kid'), 'a gift must unlock at level 2 or more');
select t.ok(jsonb_array_length(public.rw_gifts(:'kid')) = 2 and (public.rw_gifts(:'kid')->0->>'title') = 'Book of choice', 'a parent sees gift titles');
select t.fails(format($$select public.rw_gift_claim(%L)$$, :'g2'), 'a parent cannot open the gift for the child');
-- Child account.
reset role;
update public.students set profile_id = :'bq' where id = :'kid' and profile_id is null;
set role authenticated;
select set_config('request.jwt.claim.sub', :'bq', false);
select t.ok((select bool_and(x->'title' = 'null'::jsonb) from jsonb_array_elements(public.rw_gifts(:'kid')) x), 'the child cannot see waiting gift titles');
select t.fails(format($$select public.rw_gift_claim(%L)$$, :'g1'), 'level 4 gift stays shut at level 3');
select t.ok(public.rw_gift_claim(:'g2') = 'Book of choice', 'the level 3 gift opens and shows its title');
select t.ok((select (x->>'claimed')::boolean and x->>'title' = 'Book of choice' from jsonb_array_elements(public.rw_gifts(:'kid')) x where (x->>'unlock_level')::int = 3), 'opened gift keeps its title');
select t.fails(format($$select public.rw_gift_add(%L, 'x', 2)$$, :'kid'), 'the child cannot add gifts');
select t.fails($$select * from public.parent_gifts$$, 'gifts are not directly readable');
select set_config('request.jwt.claim.sub', :'bp', false);
select t.fails(format($$select public.rw_gift_remove(%L)$$, :'g2'), 'an opened gift cannot be removed');
select public.rw_gift_remove(:'g1');
select t.ok(jsonb_array_length(public.rw_gifts(:'kid')) = 1, 'a removed gift disappears');
