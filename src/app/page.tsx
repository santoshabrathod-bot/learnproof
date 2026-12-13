import { ButtonLink } from "@/components/ui";
import { getProfile } from "@/lib/auth";
import { ROLE_HOME } from "@/lib/roles";

const steps = [
  [
    "Measure",
    "Short, standardised checks on topics a student has already learned at school or tuition.",
  ],
  [
    "Diagnose",
    "Six competency dimensions and the likely reasons behind each mistake, with the evidence shown.",
  ],
  [
    "Improve",
    "Targeted practice missions that sharpen the weak skill. No lessons, no videos.",
  ],
  [
    "Prove",
    "Fresh, comparable questions later show whether the gap really closed.",
  ],
];

export default async function Home() {
  const profile = await getProfile();
  return (
    <div className="flex min-h-screen flex-col">
      <header className="mx-auto flex w-full max-w-5xl items-center justify-between px-4 py-4">
        <span className="text-lg font-bold tracking-tight text-accent">
          LearnProof
        </span>
        <nav aria-label="Account" className="flex gap-2">
          {profile ? (
            <ButtonLink href={ROLE_HOME[profile.role]}>
              Open my dashboard
            </ButtonLink>
          ) : (
            <>
              <ButtonLink href="/login" variant="secondary">
                Sign in
              </ButtonLink>
              <ButtonLink href="/signup">Get started</ButtonLink>
            </>
          )}
        </nav>
      </header>
      <main id="main" className="mx-auto w-full max-w-5xl flex-1 px-4 py-10">
        <p className="text-sm font-semibold uppercase tracking-widest text-accent">
          Student performance intelligence
        </p>
        <h1 className="mt-2 max-w-3xl text-4xl font-bold tracking-tight sm:text-5xl">
          Measure. Diagnose. Improve. Prove.
        </h1>
        <p className="mt-4 max-w-2xl text-lg text-muted">
          LearnProof works alongside your child&apos;s school and tuition. It
          does not teach chapters. It measures what has really been learned,
          finds out why gaps exist, and checks that practice actually works.
        </p>
        <div className="mt-6 flex flex-wrap gap-3">
          <ButtonLink href="/signup?role=parent">I am a parent</ButtonLink>
          <ButtonLink href="/signup?role=student" variant="secondary">
            I am a student
          </ButtonLink>
          <ButtonLink href="/signup?role=educator" variant="secondary">
            I run a tuition centre
          </ButtonLink>
        </div>
        <ol className="mt-12 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          {steps.map(([title, text], i) => (
            <li
              key={title}
              className="rounded-xl border border-line bg-white p-5"
            >
              <span className="text-xs font-semibold text-accent">
                Step {i + 1}
              </span>
              <h2 className="mt-1 text-lg font-semibold">{title}</h2>
              <p className="mt-1 text-sm text-muted">{text}</p>
            </li>
          ))}
        </ol>
        <p className="mt-10 max-w-2xl rounded-xl bg-accent-soft p-4 text-sm text-indigo-900">
          Early access: sign-up, family linking, tuition-centre enrolment and
          topic registration are live. Assessments and improvement missions are
          being built and are not available yet.
        </p>
      </main>
    </div>
  );
}
