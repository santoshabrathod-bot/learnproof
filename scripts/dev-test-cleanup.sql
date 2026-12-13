-- DEV ONLY. Removes the end-to-end test users and everything they created.
select set_config('learnproof.erasure', 'on', true);
delete from public.institutions where created_by in (select id from auth.users where email like 'e2e-%@learnproof.test');
delete from public.students where created_by in (select id from auth.users where email like 'e2e-%@learnproof.test')
   or profile_id in (select id from auth.users where email like 'e2e-%@learnproof.test');
delete from public.audit_events where actor_id in (select id from auth.users where email like 'e2e-%@learnproof.test');
delete from public.topics where created_by in (select id from auth.users where email like 'e2e-%@learnproof.test');
delete from auth.users where email like 'e2e-%@learnproof.test';
