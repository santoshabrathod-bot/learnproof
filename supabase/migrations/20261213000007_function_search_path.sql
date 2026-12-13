-- Pin search_path on trigger functions (Supabase security advisor 0011).
alter function public.set_updated_at() set search_path = '';
alter function public.reject_mutation() set search_path = '';
alter function public.protect_profile_role() set search_path = '';
alter function public.guard_enrollment_update() set search_path = '';
