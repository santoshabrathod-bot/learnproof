-- P0-04: privileged database function security remediation.
--
-- Thirteen functions from Phase A run with owner rights (security definer)
-- but could be called by anyone holding the public "anon" key, because
-- Supabase grants EXECUTE to anon by default. One of them, consent_state,
-- has no caller check at all, so anyone who knew a student id could read
-- that student's consent answers.
--
-- This migration changes privileges only. No function body, table, policy
-- or trigger is changed.
--
-- After it:
--   * anon (signed-out visitors) can call none of the 13.
--   * authenticated (signed-in users) keeps EXECUTE only where the app or a
--     row-level security policy needs it; each of those functions already
--     checks who is calling, or only answers about the caller themselves.
--   * consent_state, can_see_batch and the three trigger functions become
--     internal only. Owner-rights functions that call them (for example
--     ai_allowed_for_assessment) are unaffected, and Postgres does not check
--     EXECUTE when a trigger fires.
--   * service_role keeps its grants (server-side only, never in the browser).
--
-- Rollback: supabase/rollbacks/20261217000052_lock_privileged_functions.down.sql

-- 1. Nobody outside the server can call any of the 13 by default.
revoke execute on function public.consent_state(uuid, text) from public, anon, authenticated;
revoke execute on function public.ai_allowed_for_assessment(uuid) from public, anon;
revoke execute on function public.assign_batch_teacher(uuid, uuid) from public, anon;
revoke execute on function public.unassign_batch_teacher(uuid, uuid) from public, anon;
revoke execute on function public.batch_institution(uuid) from public, anon;
revoke execute on function public.can_see_batch(uuid) from public, anon, authenticated;
revoke execute on function public.teaches_batch(uuid) from public, anon;
revoke execute on function public.institution_activity(uuid, integer) from public, anon;
revoke execute on function public.set_consent(uuid, text, text, text) from public, anon;
revoke execute on function public.update_institution_profile(uuid, text, text, text, text, text) from public, anon;
revoke execute on function public.on_batch_created() from public, anon, authenticated;
revoke execute on function public.on_enrollment_started() from public, anon, authenticated;
revoke execute on function public.on_member_joined() from public, anon, authenticated;

-- 2. Signed-in users keep only what the app or an access policy needs.
-- Called from the app (each checks the caller inside):
grant execute on function public.ai_allowed_for_assessment(uuid) to authenticated;          -- actions/feedback.ts
grant execute on function public.assign_batch_teacher(uuid, uuid) to authenticated;         -- actions/centre.ts (owner only)
grant execute on function public.unassign_batch_teacher(uuid, uuid) to authenticated;       -- actions/centre.ts (owner only)
grant execute on function public.update_institution_profile(uuid, text, text, text, text, text) to authenticated; -- actions/centre.ts (owner only)
grant execute on function public.institution_activity(uuid, integer) to authenticated;      -- app/c/page.tsx (owner only)
grant execute on function public.set_consent(uuid, text, text, text) to authenticated;      -- actions/family.ts (attested parent of the child only)
-- Used inside row-level security policies, which run with the caller's rights:
grant execute on function public.teaches_batch(uuid) to authenticated;     -- batches_select, enrollments_select, enrollments_update_batch
grant execute on function public.batch_institution(uuid) to authenticated; -- batch_teachers_select

-- 3. Server-side role keeps access to everything (unchanged behaviour).
grant execute on function public.consent_state(uuid, text) to service_role;
grant execute on function public.ai_allowed_for_assessment(uuid) to service_role;
grant execute on function public.assign_batch_teacher(uuid, uuid) to service_role;
grant execute on function public.unassign_batch_teacher(uuid, uuid) to service_role;
grant execute on function public.batch_institution(uuid) to service_role;
grant execute on function public.can_see_batch(uuid) to service_role;
grant execute on function public.teaches_batch(uuid) to service_role;
grant execute on function public.institution_activity(uuid, integer) to service_role;
grant execute on function public.set_consent(uuid, text, text, text) to service_role;
grant execute on function public.update_institution_profile(uuid, text, text, text, text, text) to service_role;
