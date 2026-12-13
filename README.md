# LearnProof

Measure. Diagnose. Improve. Prove. A student performance intelligence platform for CBSE Classes 5 to 12. It measures what a student has learned elsewhere; it does not teach.

Phase 1 (foundation) is implemented: auth with four roles, parent-child linking with recorded consent, tuition-centre registration and enrolment with parent-approved sharing, CBSE curriculum (Classes 5-8 chapter lists), topic registration and role dashboards. Assessments, AI and missions come in later phases.

## Run it

```bash
cp .env.example .env.local   # fill in Supabase URL and publishable key
npm install
npm run dev
```

## Checks

| Command | What it covers |
| --- | --- |
| `npm run typecheck` / `npm run lint` | TypeScript and ESLint |
| `npm test` | Unit tests (validation) |
| `npm run test:db` | Applies every migration to a fresh Postgres and runs the RLS tests in `supabase/tests` (needs `PGHOST`, `PGUSER`) |
| `npm run test:e2e` | Playwright on mobile, tablet and desktop. Set `PW_CHROME_PATH` to use an installed Chrome |
| `E2E_AUTH=1 npm run test:e2e` | Adds the signed-in journey. Needs the dev Supabase project and `scripts/dev-test-users.sql`; clean up with `scripts/dev-test-cleanup.sql` |

## Database

Migrations are in `supabase/migrations`. The curriculum seed is generated from `supabase/seed/curriculum/*.csv` with `npm run seed:build`; CI fails if they drift apart. Change the curriculum by editing the CSV and adding a new migration, never the generated file.

All writes that span tables go through `security definer` functions that check the caller. Row-level security is on for every table.

## Not done yet

See the Phase 1 report in the project thread: Classes 9 to 12 chapters, email delivery settings, DigiLocker-grade parent verification, account export and deletion, and the legal review of the consent notice.
