-- Text from files, AI draft gate, draft review.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('md_own@test', '{"role":"educator","full_name":"MD Owner"}'),
  ('md_own2@test', '{"role":"educator","full_name":"MD Other Owner"}'),
  ('md_t1@test', '{"role":"educator","full_name":"MD Teacher"}');
select id as own from auth.users where email = 'md_own@test' \gset
select id as own2 from auth.users where email = 'md_own2@test' \gset
select id as t1 from auth.users where email = 'md_t1@test' \gset
set role authenticated;
select set_config('request.jwt.claim.sub', :'own', false);
select create_institution('MD Centre', 'Pune') as inst \gset
select create_institution_invite(:'inst', 'teacher') as tc1 \gset
select set_config('request.jwt.claim.sub', :'own2', false);
select create_institution('MD Other', 'Pune') as inst2 \gset
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated; select redeem_teacher_invite(:'tc1'); reset role;

set role authenticated;
select set_config('request.jwt.claim.sub', :'t1', false);
select material_add(:'inst', 7, null, 'Electric circuits', '') as m1 \gset
select attachment_register('material', :'m1', 'notes.pdf', 'application/pdf', 1000)->>'id' as f1 \gset
select attachment_set_text(:'f1', 'A closed circuit lets current flow from the cell through the bulb and back. An open circuit has a gap, so the bulb stays off. Metals are conductors.');
select material_submit(:'m1');
select t.fails(format($$select material_for_ai(%L)$$, :'m1'), 'unapproved material is never sent to the AI');
select set_config('request.jwt.claim.sub', :'own', false);
select material_decide(:'m1', true);
select t.fails(format($$select material_for_ai(%L)$$, :'m1'), 'approved material is still not sent while the centre AI switch is off');
select set_institution_ai(:'inst', true);
select t.ok((material_for_ai(:'m1')->>'text') like '%closed circuit%', 'with the switch on, the file text is available for AI');
select set_config('request.jwt.claim.sub', :'own2', false);
select t.fails(format($$select material_for_ai(%L)$$, :'m1'), 'another centre cannot get it');
select t.fails(format($$select attachment_set_text(%L, 'x')$$, :'f1'), 'another centre cannot set file text');
select set_config('request.jwt.claim.sub', :'t1', false);
select material_draft_add(:'m1', 'mythbuster', 'foundation', 'A wire myth', '{"play":{}}'::jsonb, '{"steps":[]}'::jsonb, 'test') as d1 \gset
select t.ok(jsonb_array_length(material_drafts_for(array[:'m1'::uuid])) = 1, 'the teacher sees their draft');
select t.ok((material_drafts_for(array[:'m1'::uuid])->0->>'parameter') = 'P2', 'it is tied to the skill the format trains');
select t.fails(format($$select material_draft_decide(%L, true, null)$$, :'d1'), 'a teacher cannot approve');
select set_config('request.jwt.claim.sub', :'own', false);
select material_draft_decide(:'d1', true, 'Looks right');
select t.ok((material_drafts_for(array[:'m1'::uuid])->0->>'status') = 'approved', 'the owner approves it');
select set_config('request.jwt.claim.sub', :'own2', false);
select t.ok(jsonb_array_length(material_drafts_for(array[:'m1'::uuid])) = 0, 'another centre sees no drafts');
select t.fails(format($$select material_draft_add(%L, 'mythbuster', 'foundation', 'Sneaky', '{}'::jsonb, '{}'::jsonb, null)$$, :'m1'), 'another centre cannot add a draft');
select t.fails($$select * from public.material_drafts$$, 'drafts are not directly readable');
reset role;
