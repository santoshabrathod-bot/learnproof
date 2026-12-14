-- Cognitive framework Phase 2 tests.
\set ON_ERROR_STOP 1
select t.ok((select count(*) = 8 from public.question_archetypes), 'archetypes seeded');
select t.ok((select bool_and(abs(public.vector_total(default_vector) - 1) < 0.0001) from public.question_archetypes), 'archetype vectors total 1');
select t.ok((select count(*) = 24 from public.questions where archetype_code = 'legacy_single_dimension'), 'prototype questions backfilled');
select t.ok((select count(*) = (select count(*) from public.questions where archetype_code is not null) from public.question_weight_vectors_current), 'every question has a vector');
select t.ok((select count(*) = (select count(*) from public.questions where archetype_code is not null) from public.question_weight_vectors_current where abs(w1 + w2 + w3 + w4 + w5 + w6 - 1) < 0.0001), 'vectors total 1');
select t.ok((select bool_and(v.w3 = 1) from public.questions q join public.question_weight_vectors_current v on v.question_id = q.id where q.dimension = 'reasoning' and q.archetype_code = 'legacy_single_dimension'), 'reasoning maps to P3');
select t.ok((select bool_and(v.w6 = 1) from public.questions q join public.question_weight_vectors_current v on v.question_id = q.id where q.dimension = 'independent_execution' and q.archetype_code = 'legacy_single_dimension'), 'independent maps to P6');
select t.ok((select bool_and(v.w5 = 1) from public.questions q join public.question_weight_vectors_current v on v.question_id = q.id where q.dimension = 'comprehension' and q.archetype_code = 'legacy_single_dimension'), 'comprehension maps to P5');

-- A vector that does not total 1 is refused.
do $$ declare qid uuid; begin
  select id into qid from public.questions limit 1;
  begin
    insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6) values (qid, 2, 0.5, 0.2, 0, 0, 0, 0);
    raise exception 'bad vector accepted';
  exception when check_violation then null; end;
  insert into public.question_weight_vectors (question_id, version, w1, w2, w3, w4, w5, w6) values (qid, 2, 0.5, 0.5, 0, 0, 0, 0);
  begin update public.question_weight_vectors set w1 = 1 where question_id = qid and version = 2; raise exception 'update allowed';
  exception when others then if sqlerrm = 'update allowed' then raise; end if; end;
end $$;
select t.ok(exists (select 1 from public.question_weight_vectors_current where version = 2 and w1 = 0.5), 'newest version is in force');

-- Scaffold pair columns must go together.
do $$ declare qid uuid; begin
  select id into qid from public.questions limit 1;
  begin update public.questions set scaffold_role = 'scaffolded' where id = qid; raise exception 'half pair accepted';
  exception when check_violation then null; end;
end $$;

-- Gaps are reported for unfinished questions.
select t.ok((select 'rubric' = any(public.question_framework_gaps(id)) and 'expert_review' = any(public.question_framework_gaps(id))
             and 'learning_outcome' = any(public.question_framework_gaps(id)) from public.questions limit 1), 'gaps listed for prototype questions');

-- Users cannot read the bank metadata.
insert into auth.users (email, raw_user_meta_data) values ('fw@test', '{"role":"parent","full_name":"FW Parent","adult_attested":"true"}');
select id as fw from auth.users where email = 'fw@test' \gset
select set_config('request.jwt.claim.sub', :'fw', false);
set role authenticated;
select t.ok((select count(*) = 0 from public.question_weight_vectors), 'parent cannot read vectors');
select t.ok((select count(*) = 0 from public.scoring_rubrics), 'parent cannot read rubrics');
select t.ok((select count(*) = 0 from public.assessment_review_status), 'parent cannot read review status');
reset role;
