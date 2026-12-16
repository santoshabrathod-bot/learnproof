"use client";

import { startTransition, useActionState, useMemo, useState } from "react";
import Link from "next/link";
import { signIn, signUp } from "@/app/actions/auth";
import {
  addChild,
  claimStudentRecord,
  createChildLogin,
  createClaimCode,
  createOwnStudentRecord,
  createParentLinkCode,
  redeemParentLink,
  shareWithCentre,
} from "@/app/actions/family";
import {
  createBatch,
  createCentre,
  createInvite,
  joinCentre,
  updateCentreProfile,
} from "@/app/actions/centre";
import { registerTopic } from "@/app/actions/topics";
import { initialState, type ActionState } from "@/app/actions/types";
import { Button, Field, Notice, inputClass } from "@/components/ui";
import { ConsentNotice } from "@/components/consent";
import { LEARNING_SOURCES } from "@/lib/roles";

type Action = (state: ActionState, formData: FormData) => Promise<ActionState>;

function Result({ state }: { state: ActionState }) {
  if (state.error) return <Notice tone="error">{state.error}</Notice>;
  if (state.ok && state.message)
    return <Notice tone="success">{state.message}</Notice>;
  return null;
}

function CodeBox({ code }: { code?: string }) {
  if (!code) return null;
  return (
    <p
      className="mt-2 rounded-lg bg-accent-soft px-4 py-3 text-center font-mono text-2xl font-bold tracking-[0.3em] text-accent"
      aria-label={`Code ${code.split("").join(" ")}`}
    >
      {code}
    </p>
  );
}

const err = (s: ActionState, k: string) => s.fieldErrors?.[k];

export function SignUpForm({ initialRole }: { initialRole: string }) {
  const [state, action, pending] = useActionState(signUp, initialState);
  const [role, setRole] = useState(
    ["student", "parent", "educator"].includes(initialRole)
      ? initialRole
      : "parent",
  );
  const [ownEmail, setOwnEmail] = useState(false);
  if (state.ok) return <Notice tone="success">{state.message}</Notice>;
  const hideFields = role === "student" && !ownEmail;
  return (
    <form action={action} className="space-y-4" noValidate>
      <fieldset>
        <legend className="mb-1 text-sm font-medium">I am a</legend>
        <div className="grid gap-2 sm:grid-cols-3">
          {[
            ["parent", "Parent or guardian"],
            ["student", "Student"],
            ["educator", "Tuition centre or teacher"],
          ].map(([value, label]) => (
            <label
              key={value}
              className={`flex min-h-11 cursor-pointer items-center gap-2 rounded-lg border px-3 py-2 text-sm ${role === value ? "border-accent bg-accent-soft" : "border-line bg-white"}`}
            >
              <input
                type="radio"
                name="role"
                value={value}
                checked={role === value}
                onChange={() => setRole(value)}
              />
              {label}
            </label>
          ))}
        </div>
      </fieldset>
      {hideFields ? (
        <div className="space-y-3 rounded-lg bg-accent-soft p-4 text-sm">
          <p className="font-semibold">No email needed for students.</p>
          <p>Students need a parent or guardian to link the account and give consent. Ask them to sign in, open your page and choose a username and password for you. Then sign in here with that username.</p>
          <Link href="/login" className="inline-flex min-h-11 items-center font-semibold text-accent underline">Student sign in</Link>
          <p className="text-muted">
            Have your own email?{" "}
            <button type="button" onClick={() => setOwnEmail(true)} className="min-h-11 font-medium text-accent underline">Sign up with it</button>
          </p>
        </div>
      ) : null}
      <div className={hideFields ? "hidden" : "space-y-4"}>
      <Field label="Full name" name="fullName" error={err(state, "fullName")}>
        <input
          id="fullName"
          name="fullName"
          autoComplete="name"
          required
          className={inputClass}
          aria-invalid={Boolean(err(state, "fullName"))}
        />
      </Field>
      <Field label="Email" name="email" error={err(state, "email")}>
        <input
          id="email"
          name="email"
          type="email"
          autoComplete="email"
          required
          className={inputClass}
          aria-invalid={Boolean(err(state, "email"))}
        />
      </Field>
      <Field
        label="Password"
        name="password"
        hint="At least 10 characters."
        error={err(state, "password")}
      >
        <input
          id="password"
          name="password"
          type="password"
          autoComplete="new-password"
          required
          className={inputClass}
          aria-invalid={Boolean(err(state, "password"))}
        />
      </Field>
      {role === "parent" ? (
        <div>
          <label className="flex items-start gap-2 text-sm">
            <input type="checkbox" name="adultAttested" className="mt-1" />I
            confirm I am 18 or older and the parent or lawful guardian of the
            child I will add.
          </label>
          {err(state, "adultAttested") ? (
            <p className="mt-1 text-xs text-red-700">
              {err(state, "adultAttested")}
            </p>
          ) : null}
        </div>
      ) : null}
      {role === "student" && ownEmail ? (
        <p className="text-sm text-muted">
          Students need a parent or guardian to link the account and give
          consent before topics can be registered.
        </p>
      ) : null}
      <Result state={state} />
      <Button type="submit" disabled={pending} className="w-full">
        {pending ? "Creating account…" : "Create account"}
      </Button>
      </div>
    </form>
  );
}

export function LoginForm() {
  const [state, action, pending] = useActionState(signIn, initialState);
  return (
    <form action={action} className="space-y-4" noValidate>
      <Field label="Email or username" name="email" error={err(state, "email")}>
        <input
          id="email"
          name="email"
          type="text"
          autoComplete="username"
          autoCapitalize="none"
          required
          className={inputClass}
        />
      </Field>
      <Field label="Password" name="password" error={err(state, "password")}>
        <input
          id="password"
          name="password"
          type="password"
          autoComplete="current-password"
          required
          className={inputClass}
        />
      </Field>
      <Result state={state} />
      <Button type="submit" disabled={pending} className="w-full">
        {pending ? "Signing in…" : "Sign in"}
      </Button>
    </form>
  );
}

export function AddChildForm({ policyVersion }: { policyVersion: string }) {
  const [state, action, pending] = useActionState(addChild, initialState);
  return (
    <form action={action} className="space-y-4" noValidate>
      <input type="hidden" name="policyVersion" value={policyVersion} />
      <Field
        label="Child's name"
        name="fullName"
        error={err(state, "fullName")}
      >
        <input id="fullName" name="fullName" required className={inputClass} />
      </Field>
      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Class" name="classLevel" error={err(state, "classLevel")}>
          <select
            id="classLevel"
            name="classLevel"
            required
            defaultValue=""
            className={inputClass}
          >
            <option value="" disabled>
              Choose class
            </option>
            {[5, 6, 7, 8, 9, 10, 11, 12].map((c) => (
              <option key={c} value={c}>
                Class {c}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Your relationship" name="relationship">
          <select
            id="relationship"
            name="relationship"
            defaultValue="parent"
            className={inputClass}
          >
            <option value="mother">Mother</option>
            <option value="father">Father</option>
            <option value="guardian">Guardian</option>
            <option value="parent">Parent</option>
          </select>
        </Field>
      </div>
      <Field
        label="Date of birth (optional)"
        name="dateOfBirth"
        error={err(state, "dateOfBirth")}
      >
        <input
          id="dateOfBirth"
          name="dateOfBirth"
          type="date"
          className={inputClass}
        />
      </Field>
      <ConsentNotice policyVersion={policyVersion} />
      <div>
        <label className="flex items-start gap-2 text-sm">
          <input type="checkbox" name="consent" className="mt-1" />I have read
          the notice and give consent for my child&apos;s data to be processed
          as described.
        </label>
        {err(state, "consent") ? (
          <p className="mt-1 text-xs text-red-700">{err(state, "consent")}</p>
        ) : null}
      </div>
      <Result state={state} />
      <Button type="submit" disabled={pending}>
        {pending ? "Saving…" : "Add child and give consent"}
      </Button>
    </form>
  );
}

export function CodeForm({
  action,
  label,
  button,
  hint,
}: {
  action: Action;
  label: string;
  button: string;
  hint?: string;
}) {
  const [state, run, pending] = useActionState(action, initialState);
  return (
    <form action={run} className="space-y-3" noValidate>
      <Field label={label} name="code" hint={hint} error={err(state, "code")}>
        <input
          id="code"
          name="code"
          autoComplete="off"
          autoCapitalize="characters"
          maxLength={8}
          className={`${inputClass} font-mono uppercase tracking-widest`}
        />
      </Field>
      <Result state={state} />
      <Button type="submit" disabled={pending}>
        {pending ? "Checking…" : button}
      </Button>
    </form>
  );
}

export const ClaimForm = () => (
  <CodeForm
    action={claimStudentRecord}
    label="Code from your parent"
    button="Link my account"
    hint="Your parent creates this code on their dashboard."
  />
);
export const JoinCentreForm = () => (
  <CodeForm
    action={joinCentre}
    label="Invite code from your centre owner"
    button="Join centre"
  />
);

export function OwnStudentForm() {
  const [state, action, pending] = useActionState(
    createOwnStudentRecord,
    initialState,
  );
  return (
    <form action={action} className="space-y-3" noValidate>
      <Field
        label="Your class"
        name="classLevel"
        error={err(state, "classLevel")}
      >
        <select
          id="classLevel"
          name="classLevel"
          defaultValue=""
          className={inputClass}
        >
          <option value="" disabled>
            Choose class
          </option>
          {[5, 6, 7, 8, 9, 10, 11, 12].map((c) => (
            <option key={c} value={c}>
              Class {c}
            </option>
          ))}
        </select>
      </Field>
      <Result state={state} />
      <Button type="submit" disabled={pending}>
        {pending ? "Saving…" : "Create my student profile"}
      </Button>
    </form>
  );
}

export function GenerateCode({
  action,
  studentId,
  button,
}: {
  action: Action;
  studentId?: string;
  button: string;
}) {
  const [state, run, pending] = useActionState(action, initialState);
  return (
    <form action={run}>
      {studentId ? (
        <input type="hidden" name="studentId" value={studentId} />
      ) : null}
      <Button type="submit" variant="secondary" disabled={pending}>
        {pending ? "Creating…" : button}
      </Button>
      <div className="mt-2">
        <Result state={state} />
        <CodeBox code={state.code} />
      </div>
    </form>
  );
}

export function ChildLoginForm({ studentId }: { studentId: string }) {
  const [state, action, pending] = useActionState(createChildLogin, initialState);
  if (state.ok) return <Notice tone="success">{state.message}</Notice>;
  return (
    <form action={action} className="space-y-3" noValidate>
      <input type="hidden" name="studentId" value={studentId} />
      <Field label="Username for your child" name="username" error={err(state, "username")}>
        <input id="username" name="username" autoCapitalize="none" autoComplete="off" required className={inputClass} />
      </Field>
      <Field label="Password (at least 8 characters)" name="password" error={err(state, "password")}>
        <input id="childPassword" name="password" type="text" autoComplete="off" required className={inputClass} />
      </Field>
      <p className="text-xs text-muted">Your child signs in on the normal sign-in page with this username and password. Pick something easy to remember and write it down.</p>
      <Result state={state} />
      <Button type="submit" disabled={pending}>{pending ? "Creating…" : "Create login for my child"}</Button>
    </form>
  );
}

export const ClaimCodeButton = ({ studentId }: { studentId: string }) => (
  <GenerateCode
    action={createClaimCode}
    studentId={studentId}
    button="Create a login code for my child"
  />
);

export function ParentLinkCodeButton() {
  const [state, run, pending] = useActionState(
    async () => createParentLinkCode(),
    initialState,
  );
  return (
    <form action={run}>
      <Button type="submit" variant="secondary" disabled={pending}>
        {pending ? "Creating…" : "Create a code for my parent"}
      </Button>
      <div className="mt-2">
        <Result state={state} />
        <CodeBox code={state.code} />
      </div>
    </form>
  );
}

export function LinkParentForm({ policyVersion }: { policyVersion: string }) {
  const [state, action, pending] = useActionState(
    redeemParentLink,
    initialState,
  );
  return (
    <form action={action} className="space-y-3" noValidate>
      <input type="hidden" name="policyVersion" value={policyVersion} />
      <Field
        label="Code from your child"
        name="code"
        error={err(state, "code")}
      >
        <input
          id="code"
          name="code"
          autoComplete="off"
          maxLength={8}
          className={`${inputClass} font-mono uppercase tracking-widest`}
        />
      </Field>
      <Field label="Your relationship" name="relationship">
        <select
          id="relationship"
          name="relationship"
          defaultValue="parent"
          className={inputClass}
        >
          <option value="mother">Mother</option>
          <option value="father">Father</option>
          <option value="guardian">Guardian</option>
          <option value="parent">Parent</option>
        </select>
      </Field>
      <ConsentNotice policyVersion={policyVersion} />
      <label className="flex items-start gap-2 text-sm">
        <input type="checkbox" name="consent" className="mt-1" />I have read the
        notice and give consent.
      </label>
      <Result state={state} />
      <Button type="submit" disabled={pending}>
        {pending ? "Linking…" : "Link my child and give consent"}
      </Button>
    </form>
  );
}

export function ShareForm({
  studentId,
  policyVersion,
}: {
  studentId: string;
  policyVersion: string;
}) {
  const [state, action, pending] = useActionState(
    shareWithCentre,
    initialState,
  );
  return (
    <form action={action} className="space-y-3" noValidate>
      <input type="hidden" name="studentId" value={studentId} />
      <input type="hidden" name="policyVersion" value={policyVersion} />
      <Field
        label="Code from the tuition centre"
        name="code"
        error={err(state, "code")}
      >
        <input
          id={`code-${studentId}`}
          name="code"
          autoComplete="off"
          maxLength={8}
          className={`${inputClass} font-mono uppercase tracking-widest`}
        />
      </Field>
      <label className="flex items-start gap-2 text-sm">
        <input type="checkbox" name="consent" className="mt-1" />I agree to
        share this child&apos;s assessment results with this centre. I can stop
        sharing at any time.
      </label>
      <Result state={state} />
      <Button type="submit" variant="secondary" disabled={pending}>
        {pending ? "Sharing…" : "Share results with centre"}
      </Button>
    </form>
  );
}

export function CreateCentreForm() {
  const [state, action, pending] = useActionState(createCentre, initialState);
  return (
    <form action={action} className="space-y-3" noValidate>
      <Field label="Centre name" name="name" error={err(state, "name")}>
        <input id="name" name="name" required className={inputClass} />
      </Field>
      <Field label="City (optional)" name="city">
        <input id="city" name="city" className={inputClass} />
      </Field>
      <Result state={state} />
      <Button type="submit" disabled={pending}>
        {pending ? "Creating…" : "Create centre"}
      </Button>
    </form>
  );
}

export function BatchForm({ institutionId }: { institutionId: string }) {
  const [state, action, pending] = useActionState(createBatch, initialState);
  return (
    <form action={action} className="space-y-3" noValidate>
      <input type="hidden" name="institutionId" value={institutionId} />
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="Batch name" name="name" error={err(state, "name")}>
          <input
            id="name"
            name="name"
            placeholder="Class 7 Maths, evening"
            className={inputClass}
          />
        </Field>
        <Field label="Class (optional)" name="classLevel">
          <select
            id="classLevel"
            name="classLevel"
            defaultValue=""
            className={inputClass}
          >
            <option value="">Mixed</option>
            {[5, 6, 7, 8, 9, 10, 11, 12].map((c) => (
              <option key={c} value={c}>
                Class {c}
              </option>
            ))}
          </select>
        </Field>
      </div>
      <Result state={state} />
      <Button type="submit" variant="secondary" disabled={pending}>
        {pending ? "Creating…" : "Add batch"}
      </Button>
    </form>
  );
}

export function InviteForm({
  institutionId,
  kind,
  batches,
  isOwner,
}: {
  institutionId: string;
  kind: "teacher" | "student";
  batches: { id: string; name: string }[];
  isOwner: boolean;
}) {
  const [state, action, pending] = useActionState(createInvite, initialState);
  if (kind === "teacher" && !isOwner)
    return (
      <p className="text-sm text-muted">
        Only the centre owner can invite teachers.
      </p>
    );
  return (
    <form action={action} className="space-y-3">
      <input type="hidden" name="institutionId" value={institutionId} />
      <input type="hidden" name="kind" value={kind} />
      {kind === "student" && batches.length > 0 ? (
        <Field label="Put students in batch" name={`batch-${kind}`}>
          <select
            id={`batch-${kind}`}
            name="batchId"
            defaultValue=""
            className={inputClass}
          >
            <option value="">No batch yet</option>
            {batches.map((b) => (
              <option key={b.id} value={b.id}>
                {b.name}
              </option>
            ))}
          </select>
        </Field>
      ) : null}
      <Button type="submit" variant="secondary" disabled={pending}>
        {pending
          ? "Creating…"
          : kind === "teacher"
            ? "Create teacher code"
            : "Create parent enrolment code"}
      </Button>
      <Result state={state} />
      <CodeBox code={state.code} />
    </form>
  );
}

export type CurriculumChapter = {
  id: string;
  number: number;
  title: string;
  classLevel: number;
  subjectCode: string;
  subjectName: string;
  topics: { id: string; title: string }[];
};

export function TopicForm({
  students,
  chapters,
  nextHref,
}: {
  students: { id: string; name: string; classLevel: number }[];
  chapters: CurriculumChapter[];
  nextHref: string;
}) {
  const [state, action, pending] = useActionState(registerTopic, initialState);
  const [studentId, setStudentId] = useState(students[0]?.id ?? "");
  const student = students.find((s) => s.id === studentId);
  const [level, setLevel] = useState<number>(student?.classLevel ?? 7);
  const [subject, setSubject] = useState("");
  const [query, setQuery] = useState("");
  const [chapterId, setChapterId] = useState("");
  const [custom, setCustom] = useState(false);
  const [confirmed, setConfirmed] = useState(false);

  const subjects = useMemo(() => {
    const map = new Map<string, string>();
    for (const c of chapters)
      if (c.classLevel === level) map.set(c.subjectCode, c.subjectName);
    return [...map.entries()];
  }, [chapters, level]);

  const visibleChapters = useMemo(() => {
    const q = query.trim().toLowerCase();
    return chapters.filter(
      (c) =>
        c.classLevel === level &&
        (!subject || c.subjectCode === subject) &&
        (!q ||
          c.title.toLowerCase().includes(q) ||
          c.topics.some((t) => t.title.toLowerCase().includes(q))),
    );
  }, [chapters, level, subject, query]);

  // When the search leaves exactly one chapter, pick it so the topic list shows.
  const effectiveChapterId =
    chapterId ||
    (visibleChapters.length === 1 ? visibleChapters[0].id : "");
  const chapter = chapters.find((c) => c.id === effectiveChapterId);
  const today = new Date().toISOString().slice(0, 10);

  return (
    <form
      // Submitted by hand so React does not reset the controlled selects
      // (class, subject, chapter) to their first option after saving.
      onSubmit={(e) => {
        e.preventDefault();
        const data = new FormData(e.currentTarget);
        startTransition(() => action(data));
      }}
      className="space-y-4"
      noValidate
    >
      <div className="grid gap-4 sm:grid-cols-2">
        {students.length > 1 ? (
          <Field label="For" name="studentId">
            <select
              id="studentId"
              name="studentId"
              value={studentId}
              onChange={(e) => {
                setStudentId(e.target.value);
                const s = students.find((x) => x.id === e.target.value);
                if (s) setLevel(s.classLevel);
                setChapterId("");
              }}
              className={inputClass}
            >
              {students.map((s) => (
                <option key={s.id} value={s.id}>
                  {s.name}
                </option>
              ))}
            </select>
          </Field>
        ) : (
          <input type="hidden" name="studentId" value={studentId} />
        )}
        <Field label="Board" name="board">
          <input
            id="board"
            value="CBSE"
            disabled
            className={`${inputClass} bg-slate-100`}
          />
        </Field>
        <Field
          label="Class"
          name="class"
        >
          <select
            id="class"
            value={level}
            onChange={(e) => {
              setLevel(Number(e.target.value));
              setSubject("");
              setChapterId("");
              setConfirmed(false);
            }}
            className={inputClass}
          >
            {[5, 6, 7, 8, 9, 10, 11, 12].map((c) => (
              <option key={c} value={c}>
                Class {c}
              </option>
            ))}
          </select>
        </Field>
        <Field label="Subject" name="subject">
          <select
            id="subject"
            value={subject}
            onChange={(e) => {
              setSubject(e.target.value);
              setChapterId("");
            }}
            className={inputClass}
          >
            <option value="">All subjects</option>
            {subjects.map(([code, name]) => (
              <option key={code} value={code}>
                {name}
              </option>
            ))}
          </select>
        </Field>
      </div>
      {subjects.length === 0 ? (
        <Notice tone="info">
          Chapter lists for Class {level} are not loaded yet. Classes 5 to 8 are
          available now.
        </Notice>
      ) : null}
      {student && level !== student.classLevel ? (
        <label className="flex min-h-11 items-start gap-2 rounded-lg border border-amber-300 bg-amber-50 p-3 text-sm">
          <input
            type="checkbox"
            checked={confirmed}
            onChange={(e) => setConfirmed(e.target.checked)}
            className="mt-1 accent-indigo-700"
          />
          <span>
            {student.name} is registered in Class {student.classLevel}. I
            confirm, as parent or guardian, that this topic is from Class{" "}
            {level}.
          </span>
        </label>
      ) : null}
      <Field label="Search chapters and topics" name="search">
        <input
          id="search"
          type="search"
          value={query}
          onChange={(e) => setQuery(e.target.value)}
          placeholder="e.g. fractions"
          className={inputClass}
        />
      </Field>
      <Field label="Chapter" name="chapterId" error={err(state, "chapterId")}>
        <select
          id="chapterId"
          name="chapterId"
          value={effectiveChapterId}
          onChange={(e) => setChapterId(e.target.value)}
          className={inputClass}
        >
          <option value="">Choose a chapter ({visibleChapters.length})</option>
          {visibleChapters.map((c) => (
            <option key={c.id} value={c.id}>
              {c.subjectName} · {c.number}. {c.title}
            </option>
          ))}
        </select>
      </Field>
      {chapter ? (
        <>
          {!custom ? (
            <Field label="Topic" name="topicId" error={err(state, "topicId")}>
              <select
                key={chapter.id}
                id="topicId"
                name="topicId"
                defaultValue=""
                className={inputClass}
              >
                <option value="">Choose a topic</option>
                {chapter.topics.map((t) => (
                  <option key={t.id} value={t.id}>
                    {t.title}
                  </option>
                ))}
              </select>
            </Field>
          ) : (
            <Field
              label="Topic name"
              name="customTitle"
              hint="An administrator will review new topics."
              error={err(state, "customTitle")}
            >
              <input
                id="customTitle"
                name="customTitle"
                maxLength={160}
                className={inputClass}
              />
            </Field>
          )}
          <button
            type="button"
            onClick={() => setCustom((v) => !v)}
            className="text-sm font-medium text-accent underline"
          >
            {custom ? "Choose from the list instead" : "My topic is not listed"}
          </button>
        </>
      ) : null}
      <div className="grid gap-4 sm:grid-cols-2">
        <Field
          label="Where did you learn it?"
          name="source"
          error={err(state, "source")}
        >
          <select
            id="source"
            name="source"
            defaultValue=""
            className={inputClass}
          >
            <option value="" disabled>
              Choose
            </option>
            {LEARNING_SOURCES.map((s) => (
              <option key={s.value} value={s.value}>
                {s.label}
              </option>
            ))}
          </select>
        </Field>
        <Field
          label="Date learned"
          name="learnedOn"
          error={err(state, "learnedOn")}
        >
          <input
            id="learnedOn"
            name="learnedOn"
            type="date"
            max={today}
            defaultValue={today}
            className={inputClass}
          />
        </Field>
      </div>
      <Field label="How confident do you feel? (optional)" name="confidence">
        <select
          id="confidence"
          name="confidence"
          defaultValue=""
          className={inputClass}
        >
          <option value="">Skip</option>
          <option value="1">1 · Not confident</option>
          <option value="2">2</option>
          <option value="3">3 · Somewhat</option>
          <option value="4">4</option>
          <option value="5">5 · Very confident</option>
        </select>
      </Field>
      <Result state={state} />
      {state.ok ? (
        <p>
          <Link
            href={nextHref}
            className="inline-flex min-h-11 items-center rounded-lg bg-indigo-700 px-4 text-sm font-semibold text-white"
          >
            Go to assessments and practice
          </Link>
        </p>
      ) : null}
      {!chapter ? (
        <p className="text-sm text-muted">
          Choose a chapter, then a topic, to continue.
        </p>
      ) : null}
      <Button type="submit" disabled={pending || !chapter || (!!student && level !== student.classLevel && !confirmed)}>
        {pending ? "Saving…" : "Register topic"}
      </Button>
    </form>
  );
}

export function CentreProfileForm({
  centre,
}: {
  centre: { id: string; name: string; city: string | null; kind: string; tagline: string | null; accent_color: string | null };
}) {
  const [state, action, pending] = useActionState(updateCentreProfile, initialState);
  const [accent, setAccent] = useState(centre.accent_color ?? "#0D9488");
  return (
    <form action={action} className="space-y-3" noValidate>
      <input type="hidden" name="institutionId" value={centre.id} />
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="Name" name="name" error={err(state, "name")}>
          <input id="name" name="name" defaultValue={centre.name} className={inputClass} />
        </Field>
        <Field label="City" name="city">
          <input id="city" name="city" defaultValue={centre.city ?? ""} className={inputClass} />
        </Field>
        <Field label="Type" name="kind">
          <select id="kind" name="kind" defaultValue={centre.kind} className={inputClass}>
            <option value="tuition_centre">Tuition centre</option>
            <option value="school">School</option>
          </select>
        </Field>
        <Field label="Brand colour" name="accent" error={err(state, "accent")}>
          <div className="flex items-center gap-2">
            <input
              id="accent"
              name="accent"
              value={accent}
              onChange={(e) => setAccent(e.target.value)}
              placeholder="#0D9488"
              className={inputClass}
            />
            <span
              aria-hidden
              className="h-9 w-9 shrink-0 rounded-lg border border-line"
              style={{ background: /^#[0-9a-fA-F]{6}$/.test(accent) ? accent : "transparent" }}
            />
          </div>
        </Field>
      </div>
      <Field label="Tagline (shown under the name)" name="tagline" error={err(state, "tagline")}>
        <input id="tagline" name="tagline" defaultValue={centre.tagline ?? ""} maxLength={120} className={inputClass} />
      </Field>
      <Result state={state} />
      <Button type="submit" variant="secondary" disabled={pending}>
        {pending ? "Saving…" : "Save profile"}
      </Button>
    </form>
  );
}
