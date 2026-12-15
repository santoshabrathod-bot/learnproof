-- Internal helpers: not callable by signed-in users. Approval runs them inside content_decide.
revoke execute on function public.content_check(uuid, integer), public.content_fingerprint(jsonb) from public, anon, authenticated;
