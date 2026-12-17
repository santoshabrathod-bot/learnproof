-- ROLLBACK for 20261217000052_lock_privileged_functions.sql
-- Puts back exactly the EXECUTE grants that existed before P0-04
-- (as read from learnproof-dev on 17 Dec 2026). Run only if the lock-down
-- breaks a real workflow; it re-opens the anon access that P0-04 closed,
-- including the consent_state leak. Kept outside supabase/migrations so it is
-- never applied automatically.

-- Functions that were callable by anon and authenticated (PUBLIC already revoked):
grant execute on function public.consent_state(uuid, text) to anon, authenticated;
grant execute on function public.ai_allowed_for_assessment(uuid) to anon, authenticated;
grant execute on function public.institution_activity(uuid, integer) to anon, authenticated;

-- Functions that were callable by PUBLIC, anon and authenticated:
grant execute on function public.assign_batch_teacher(uuid, uuid) to public, anon, authenticated;
grant execute on function public.unassign_batch_teacher(uuid, uuid) to public, anon, authenticated;
grant execute on function public.batch_institution(uuid) to public, anon, authenticated;
grant execute on function public.can_see_batch(uuid) to public, anon, authenticated;
grant execute on function public.teaches_batch(uuid) to public, anon, authenticated;
grant execute on function public.set_consent(uuid, text, text, text) to public, anon, authenticated;
grant execute on function public.update_institution_profile(uuid, text, text, text, text, text) to public, anon, authenticated;
grant execute on function public.on_batch_created() to public, anon, authenticated;
grant execute on function public.on_enrollment_started() to public, anon, authenticated;
grant execute on function public.on_member_joined() to public, anon, authenticated;
