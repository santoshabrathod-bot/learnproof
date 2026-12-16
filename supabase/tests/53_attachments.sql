-- File attachments: who may attach, who may open, limits.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('at_own@test', '{"role":"educator","full_name":"AT Owner"}'),
  ('at_own2@test', '{"role":"educator","full_name":"AT Other Owner"}'),
  ('at_t1@test', '{"role":"educator","full_name":"AT Teacher One"}'),
  ('at_t2@test', '{"role":"educator","full_name":"AT Teacher Two"}'),
  ('at_adm@test', '{"role":"educator","full_name":"AT Admin"}');
select id as own from auth.users where email = 'at_own@test' \gset
select id as own2 from auth.users where email = 'at_own2@test' \gset
select id as t1 from auth.users where email = 'at_t1@test' \gset
select id as t2 from auth.users where email = 'at_t2@test' \gset
select id as adm from auth.users where email = 'at_adm@test' \gset
select set_config('request.jwt.claim.role', 'service_role', false);
update profiles set role = 'admin' where id = :'adm';
select set_config('request.jwt.claim.role', '', false);

set role authenticated;
select set_config('request.jwt.claim.sub', :'own', false);
select create_institution('AT Centre', 'Pune') as inst \gset
insert into batches (institution_id, name, class_level) values (:'inst', 'AT A', 7);
select id as ba from batches where name = 'AT A' \gset
select create_institution_invite(:'inst', 'teacher') as tc1 \gset
select create_institution_invite(:'inst', 'teacher') as tc2 \gset
select set_config('request.jwt.claim.sub', :'own2', false);
select create_institution('AT Other Centre', 'Pune') as inst2 \gset
reset role;
select set_config('request.jwt.claim.sub', :'t1', false);
set role authenticated; select redeem_teacher_invite(:'tc1'); reset role;
select set_config('request.jwt.claim.sub', :'t2', false);
set role authenticated; select redeem_teacher_invite(:'tc2'); reset role;
select set_config('request.jwt.claim.sub', :'own', false);
set role authenticated; select assign_batch_teacher(:'ba', :'t1'); reset role;

set role authenticated;
-- ===== material files =====
select set_config('request.jwt.claim.sub', :'t1', false);
select material_add(:'inst', 7, null, 'Electric circuits notes', 'A cell, a bulb and a switch joined by wires make a simple circuit. The circuit must be closed.') as m1 \gset
select attachment_register('material', :'m1', 'Syllabus 2026.pdf', 'application/pdf', 200000)->>'id' as f1 \gset
select attachment_register('material', :'m1', 'Past paper.png', 'image/png', 5000)->>'path' as p2 \gset
select t.ok(jsonb_array_length(attachments_list('material', array[:'m1'::uuid])) = 2, 'the author sees both files on the draft');
select t.ok(attachment_path_readable(:'p2'), 'the author can open the file');
select t.ok(attachment_path_uploadable(:'p2'), 'the uploader may upload to the registered path');
select t.ok(not attachment_path_uploadable('somewhere/else/file.pdf'), 'no upload to an unregistered path');
select t.fails(format($$select attachment_register('material', %L, 'virus.exe', 'application/x-msdownload', 100)$$, :'m1'), 'a file type that is not allowed is refused');
select t.fails(format($$select attachment_register('material', %L, 'big.pdf', 'application/pdf', 20000000)$$, :'m1'), 'a file over 10 MB is refused');
select set_config('request.jwt.claim.sub', :'t2', false);
select t.ok(jsonb_array_length(attachments_list('material', array[:'m1'::uuid])) = 0, 'another teacher does not see files on an unapproved draft');
select t.ok(not attachment_path_readable(:'p2'), 'another teacher cannot open them');
select t.fails(format($$select attachment_register('material', %L, 'x.pdf', 'application/pdf', 100)$$, :'m1'), 'another teacher cannot attach to it');
select set_config('request.jwt.claim.sub', :'own2', false);
select t.ok(not attachment_path_readable(:'p2'), 'another centre cannot open them');
select t.fails(format($$select attachment_remove(%L)$$, :'f1'), 'another centre cannot remove them');
select set_config('request.jwt.claim.sub', :'own', false);
select t.ok(jsonb_array_length(attachments_list('material', array[:'m1'::uuid])) = 2, 'the owner sees them');
select set_config('request.jwt.claim.sub', :'t1', false);
select material_submit(:'m1');
select set_config('request.jwt.claim.sub', :'t2', false);
select t.ok(not attachment_path_readable(:'p2'), 'still closed while waiting for review');
select set_config('request.jwt.claim.sub', :'own', false);
select material_decide(:'m1', true);
select set_config('request.jwt.claim.sub', :'t2', false);
select t.ok(jsonb_array_length(attachments_list('material', array[:'m1'::uuid])) = 2, 'after approval the centre teachers can open the files');
select t.fails(format($$select attachment_remove(%L)$$, :'f1'), 'a teacher who did not upload cannot remove it');
select set_config('request.jwt.claim.sub', :'t1', false);
select t.fails(format($$select attachment_register('material', %L, 'late.pdf', 'application/pdf', 100)$$, :'m1'), 'the author cannot add files after approval');
select set_config('request.jwt.claim.sub', :'own', false);
select attachment_register('material', :'m1', 'Owner file.pdf', 'application/pdf', 1000);
select t.ok(attachment_remove(:'f1') is not null, 'the owner can remove a file');
select t.ok(jsonb_array_length(attachments_list('material', array[:'m1'::uuid])) = 2, 'one removed, one added');

-- ===== LearnProof team files =====
select set_config('request.jwt.claim.sub', :'adm', false);
select material_add(null, 7, null, 'Team notes', 'Official LearnProof notes on electric circuits for Class 7, written by the team.') as pm \gset
select attachment_register('material', :'pm', 'Team syllabus.pdf', 'application/pdf', 5000)->>'path' as pp \gset
select set_config('request.jwt.claim.sub', :'own', false);
select t.ok(not attachment_path_readable(:'pp'), 'team file stays closed until approved');
select set_config('request.jwt.claim.sub', :'t1', false);
select t.fails(format($$select attachment_register('material', %L, 'x.pdf', 'application/pdf', 100)$$, :'pm'), 'a centre cannot attach to team material');
select set_config('request.jwt.claim.sub', :'adm', false);
select material_submit(:'pm');
select set_config('request.jwt.claim.sub', :'own', false);
select t.fails(format($$select material_decide(%L, true)$$, :'pm'), 'a centre owner cannot approve team material');

-- ===== paper files =====
select set_config('request.jwt.claim.sub', :'t1', false);
select paper_create(:'inst', :'ba', 'AT paper', 7, '[{"prompt":"Define a closed circuit.","marks":2}]'::jsonb) as pa \gset
select attachment_register('paper', :'pa', 'Question paper.pdf', 'application/pdf', 90000)->>'path' as pf \gset
select t.ok(attachment_path_readable(:'pf'), 'the batch teacher opens the paper file');
select set_config('request.jwt.claim.sub', :'t2', false);
select t.ok(not attachment_path_readable(:'pf'), 'a teacher of another batch cannot');
select t.fails(format($$select attachment_register('paper', %L, 'x.pdf', 'application/pdf', 100)$$, :'pa'), 'nor attach to it');
select set_config('request.jwt.claim.sub', :'own', false);
select t.ok(attachment_path_readable(:'pf'), 'the owner opens it');
select set_config('request.jwt.claim.sub', :'own2', false);
select t.ok(not attachment_path_readable(:'pf'), 'another centre cannot');
select t.fails($$select * from public.attachments$$, 'file records are not directly readable');
reset role;
