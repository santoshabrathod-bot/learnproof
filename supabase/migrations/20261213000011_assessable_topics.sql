-- LearnProof Phase 2 · 0011 which topics can be assessed right now.
-- The question bank is closed to users, so the app asks this function instead.
create or replace function public.assessable_topics(p_topics uuid[]) returns uuid[]
language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(t.topic_id), '{}'::uuid[])
  from (
    select q.topic_id
    from public.questions q
    where q.topic_id = any (p_topics)
      and (q.status = 'approved'
           or (q.status = 'draft'
               and coalesce((public.config_value('assessment.allow_unreviewed_questions'))::boolean, false)))
    group by q.topic_id
    having count(*) >= ((public.config_value('assessment.length'))->>'min_items')::int
  ) t
$$;
revoke execute on function public.assessable_topics(uuid[]) from public, anon, authenticated;
grant execute on function public.assessable_topics(uuid[]) to authenticated;
