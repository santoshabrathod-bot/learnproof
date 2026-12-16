-- Scanned file reading: gate, logging, text for correction.
\set ON_ERROR_STOP 1
insert into auth.users (email, raw_user_meta_data) values
  ('sr_own@test', '{"role":"educator","full_name":"SR Owner"}'),
  ('sr_own2@test', '{"role":"educator","full_name":"SR Other"}');
select id as own from auth.users where email = 'sr_own@test' \gset
select id as own2 from auth.users where email = 'sr_own2@test' \gset
set role authenticated;
select set_config('request.jwt.claim.sub', :'own', false);
select create_institution('SR Centre', 'Pune') as inst \gset
select set_config('request.jwt.claim.sub', :'own2', false);
select create_institution('SR Other Centre', 'Pune') as inst2 \gset
select set_config('request.jwt.claim.sub', :'own', false);
select material_add(:'inst', 7, null, 'Scanned chapter', '') as m1 \gset
select attachment_register('material', :'m1', 'scan.pdf', 'application/pdf', 5000)->>'id' as f1 \gset
select t.fails(format($$select attachment_ai_read(%L)$$, :'f1'), 'a scan is not sent while the centre AI switch is off');
select set_institution_ai(:'inst', true);
select t.ok((attachment_ai_read(:'f1')->>'mime') = 'application/pdf', 'with the switch on the owner may send it');
select attachment_set_text(:'f1', 'A closed circuit lets the current flow. An open circuit has a gap.');
select t.ok(attachment_text_get(:'f1') like 'A closed circuit%', 'the owner can read the text back to correct it');
select t.ok((attachments_list('material', array[:'m1'::uuid])->0->>'text_chars')::int > 20, 'the list says the file has text');
select set_config('request.jwt.claim.sub', :'own2', false);
select t.fails(format($$select attachment_ai_read(%L)$$, :'f1'), 'another centre cannot send it');
select t.ok(attachment_text_get(:'f1') is null, 'another centre cannot read its text');
reset role;
select t.ok(exists (select 1 from audit_events where action = 'ai.file_sent' and detail->>'institution_id' = :'inst'), 'the send was logged');
