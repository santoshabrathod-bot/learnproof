-- DEV ONLY. Creates confirmed users for the authenticated end-to-end tests.
-- Run against learnproof-dev, never against a production project.
-- Password for all: LearnProof-Test-1!   Addresses use the reserved .test domain.
do $$
declare
  u record;
begin
  for u in select * from (values
    ('e2e-parent@learnproof.test',       '{"role":"parent","full_name":"E2E Parent","adult_attested":"true"}'::jsonb),
    ('e2e-other-parent@learnproof.test', '{"role":"parent","full_name":"E2E Other Parent","adult_attested":"true"}'::jsonb),
    ('e2e-student@learnproof.test',      '{"role":"student","full_name":"E2E Meera"}'::jsonb),
    ('e2e-owner@learnproof.test',        '{"role":"educator","full_name":"E2E Centre Owner"}'::jsonb),
    ('e2e-teacher@learnproof.test',      '{"role":"educator","full_name":"E2E Teacher"}'::jsonb)
  ) as t(email, meta)
  loop
    if not exists (select 1 from auth.users where email = u.email) then
      insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
        raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
        confirmation_token, recovery_token, email_change_token_new, email_change)
      values ('00000000-0000-0000-0000-000000000000', gen_random_uuid(), 'authenticated', 'authenticated', u.email,
        extensions.crypt('LearnProof-Test-1!', extensions.gen_salt('bf')), now(),
        '{"provider":"email","providers":["email"]}', u.meta, now(), now(), '', '', '', '');
    end if;
  end loop;
  insert into auth.identities (id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at)
  select gen_random_uuid(), id, id::text, 'email', jsonb_build_object('sub', id::text, 'email', email, 'email_verified', true), now(), now(), now()
  from auth.users where email like 'e2e-%@learnproof.test'
    and not exists (select 1 from auth.identities i where i.user_id = auth.users.id);
end $$;
