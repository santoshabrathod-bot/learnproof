-- LearnProof Phase 1 · 0004 configuration and plans.
-- Weights, thresholds, lengths, intervals and prices are data, edited in admin.

create table public.app_config (
  id uuid primary key default gen_random_uuid(),
  key text not null check (key ~ '^[a-z_.]+$'),
  version integer not null check (version > 0),
  value jsonb not null,
  effective_from timestamptz not null default now(),
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (key, version)
);
create trigger app_config_append_only before update or delete on public.app_config for each row execute function public.reject_mutation();

create view public.app_config_current with (security_invoker = true) as
  select distinct on (key) key, version, value, effective_from
  from public.app_config
  where effective_from <= now()
  order by key, version desc;

create table public.plans (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[a-z_]+$'),
  name text not null,
  audience text not null check (audience in ('individual', 'family', 'institution')),
  price_inr_monthly numeric(10, 2) check (price_inr_monthly is null or price_inr_monthly >= 0),
  price_is_test boolean not null default true,
  entitlements jsonb not null default '{}'::jsonb,
  is_active boolean not null default true,
  sort_order smallint not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger plans_updated before update on public.plans for each row execute function public.set_updated_at();

insert into public.app_config (key, version, value) values
  ('scoring.dimension_weights', 1, '{"concept_clarity":20,"recall":10,"comprehension":15,"reasoning":20,"application":20,"independent_execution":15}'),
  ('scoring.bands', 1, '[{"min":0,"max":24,"label":"Foundational gap"},{"min":25,"max":39,"label":"Emerging"},{"min":40,"max":54,"label":"Developing"},{"min":55,"max":69,"label":"Functional understanding"},{"min":70,"max":84,"label":"Strong competency"},{"min":85,"max":100,"label":"Advanced competency"}]'),
  ('assessment.length', 1, '{"min_items":8,"max_items":15}'),
  ('retention.intervals_days', 1, '[3,7,30]'),
  ('consent.policy_version', 1, '"2026-12-v1"');

insert into public.plans (code, name, audience, price_inr_monthly, entitlements, sort_order) values
  ('free', 'Free', 'individual', 0, '{"students":1,"diagnostics_per_month":2}', 0),
  ('individual', 'Individual', 'individual', 99, '{"students":1,"diagnostics_per_month":10}', 1),
  ('plus', 'Plus', 'individual', 199, '{"students":1,"diagnostics_per_month":30}', 2),
  ('family', 'Family', 'family', 299, '{"students":3,"diagnostics_per_month":30}', 3),
  ('tuition_centre', 'Tuition Centre', 'institution', 1499, '{"students":50,"teachers":5,"diagnostics_per_month":500}', 4);
