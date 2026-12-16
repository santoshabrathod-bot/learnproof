import type { Metadata } from "next";
import { Button, Card, EmptyState, PageTitle } from "@/components/ui";
import { setCentreAi } from "@/app/actions/materials";
import { assignBatchTeacher, postNotice, removeBatchTeacher, removeNotice, sendTeacherNote } from "@/app/actions/centre";
import {
  BatchForm,
  CentreProfileForm,
  CreateCentreForm,
  InviteForm,
  JoinCentreForm,
} from "@/components/forms";
import { createClient } from "@/lib/supabase/server";
import { getProfile } from "@/lib/auth";
import { getResults } from "@/lib/assessment";
import Link from "next/link";
import { getEducatorPractice } from "@/lib/workout";

export const metadata: Metadata = { title: "Centre" };

const ACTIVITY: Record<string, string> = {
  "institution.created": "Centre created",
  "institution.profile_changed": "Profile changed",
  "batch.created": "Batch created",
  "batch.teacher_assigned": "Teacher added to a batch",
  "batch.teacher_removed": "Teacher removed from a batch",
  "enrollment.started": "Student enrolled",
  "member.joined": "Teacher joined",
};

type Member = {
  id: string;
  role: string;
  status: string;
  institutions: { id: string; name: string; city: string | null; kind: string; tagline: string | null; accent_color: string | null; ai_material_ok: boolean };
};

export default async function CentreHome() {
  const profile = await getProfile();
  const supabase = await createClient();
  const { data: memberships } = await supabase
    .from("institution_members")
    .select("id, role, status, institutions(id, name, city, kind, tagline, accent_color, ai_material_ok)")
    .eq("profile_id", profile!.id)
    .eq("status", "active")
    .returns<Member[]>();
  const membership = memberships?.[0];
  if (!membership) {
    return (
      <>
        <PageTitle
          title="Set up your tuition centre"
          subtitle="Create a centre, or join one with a code from its owner."
        />
        <div className="grid gap-4 md:grid-cols-2">
          <Card title="Register a new centre">
            <CreateCentreForm />
          </Card>
          <Card title="Join an existing centre">
            <JoinCentreForm />
          </Card>
        </div>
      </>
    );
  }
  const inst = membership.institutions;
  const isOwner = membership.role === "owner";
  const results = await getResults();
  const practice = await getEducatorPractice();
  const [{ data: batches }, { data: team }, { data: enrolments }, { data: assigned }, { data: activity }, { data: noticeData }, { data: sentData }] =
    await Promise.all([
      supabase
        .from("batches")
        .select("id, name, class_level")
        .eq("institution_id", inst.id)
        .order("name"),
      supabase
        .from("institution_members")
        .select("id, role, profile_id, profiles(full_name)")
        .eq("institution_id", inst.id)
        .eq("status", "active")
        .returns<
          { id: string; role: string; profile_id: string; profiles: { full_name: string } }[]
        >(),
      supabase
        .from("student_enrollments")
        .select("id, batch_id, student_id, students(full_name, class_level)")
        .eq("institution_id", inst.id)
        .eq("status", "active")
        .returns<
          {
            id: string;
            batch_id: string | null;
            student_id: string;
            students: { full_name: string; class_level: number } | null;
          }[]
        >(),
      supabase.from("batch_teachers").select("batch_id, profile_id"),
      isOwner
        ? supabase.rpc("institution_activity", { p_institution: inst.id, p_limit: 20 })
        : Promise.resolve({ data: null }),
      supabase.rpc("notices_for_centre", { p_institution: inst.id }),
      supabase.rpc("teacher_notes_sent", { p_institution: inst.id }),
    ]);
  const notices = (noticeData as { id: string; title: string; body: string; created_at: string; batch: string | null; mine: boolean }[] | null) ?? [];
  const sent = (sentData as { id: string; student: string; body: string; created_at: string; seen: boolean }[] | null) ?? [];
  return (
    <>
      <div
        className="mb-4 rounded-xl border-l-4 bg-white p-4 shadow-sm"
        style={{ borderLeftColor: inst.accent_color ?? "#0D9488" }}
      >
        <p className="text-lg font-semibold">{inst.name}</p>
        <p className="text-sm text-muted">
          {inst.tagline || (inst.kind === "school" ? "School" : "Tuition centre")}
        </p>
      </div>
      <PageTitle
        title={inst.name}
        subtitle={[
          inst.city,
          isOwner ? "You are the owner" : "You are a teacher",
        ]
          .filter(Boolean)
          .join(" · ")}
      />
      <div className="grid gap-4 md:grid-cols-2">
        <Card title="Students">
          {!enrolments || enrolments.length === 0 ? (
            <EmptyState title="No students yet">
              Create an enrolment code below and give it to parents. A student
              appears here only after a parent enters it and agrees to share
              results.
            </EmptyState>
          ) : (
            <ul className="divide-y divide-line">
              {enrolments.map((e) => {
                const latest = results.find((x) => x.student_id === e.student_id);
                return (
                <li key={e.id} className="py-2 text-sm">
                  <p className="font-medium">
                    {e.students?.full_name ?? "Student"}
                  </p>
                  <p className="text-xs text-muted">
                    Class {e.students?.class_level} ·{" "}
                    {batches?.find((b) => b.id === e.batch_id)?.name ??
                      "No batch"}{" "}
                    ·{" "}
                    {latest ? (
                      <Link href={`/c/reports/${latest.id}`} className="font-medium text-accent underline">
                        Latest report
                      </Link>
                    ) : (
                      "no assessments yet"
                    )}
                  </p>
                  <details className="mt-1">
                    <summary className="cursor-pointer text-xs font-medium text-accent">Write a note to the parent</summary>
                    <form action={sendTeacherNote} className="mt-1 flex flex-col gap-1">
                      <input type="hidden" name="studentId" value={e.student_id} />
                      <textarea name="body" required maxLength={500} rows={2} aria-label={`Note about ${e.students?.full_name ?? "student"}`} className="rounded-lg border border-line px-2 py-1 text-sm" placeholder="Practice and effort, in a sentence or two." />
                      <Button type="submit" variant="secondary">Send to parent</Button>
                    </form>
                  </details>
                </li>
                );
              })}
            </ul>
          )}
        </Card>
        <Card title="Practice in the last 14 days">
          {practice.length === 0 ? (
            <p className="text-sm text-muted">Shown for students whose parents have shared results with your centre.</p>
          ) : (
            <ul className="divide-y divide-line text-sm">
              {practice.map((r) => (
                <li key={r.student_id} className="py-2">
                  <p className="font-medium">{r.name} <span className="text-xs font-normal text-muted">Class {r.class_level}</span></p>
                  <p className="text-xs text-muted">
                    {r.workouts === 0
                      ? "No practice finished"
                      : `${r.workouts} workout${r.workouts === 1 ? "" : "s"} · worked without hints ${r.avg_independent_percent ?? "-"}% · hints ${r.hints_used}`}
                  </p>
                </li>
              ))}
            </ul>
          )}
          <p className="mt-2 text-xs text-muted">Practice activity only, limited to the subjects each parent shared.</p>
        </Card>
        <Card title="Batches">
          {batches && batches.length > 0 ? (
            <ul className="mb-4 divide-y divide-line text-sm">
              {batches.map((b) => {
                const teachers = (assigned ?? []).filter((a) => a.batch_id === b.id);
                const free = (team ?? []).filter((m) => !teachers.some((t) => t.profile_id === (m as { profile_id?: string }).profile_id));
                return (
                  <li key={b.id} className="py-2">
                    {b.name}
                    {b.class_level ? (
                      <span className="text-muted"> · Class {b.class_level}</span>
                    ) : null}
                    <p className="text-xs"><Link href={`/c/batches/${b.id}`} className="font-medium text-accent underline">Skill heatmap</Link></p>
                    <p className="text-xs text-muted">
                      Taught by:{" "}
                      {teachers.length === 0
                        ? "nobody yet"
                        : teachers
                            .map((t) => (team ?? []).find((m) => (m as { profile_id?: string }).profile_id === t.profile_id)?.profiles.full_name ?? "Teacher")
                            .join(", ")}
                    </p>
                    {isOwner ? (
                      <div className="mt-1 flex flex-wrap items-center gap-2">
                        {teachers.map((t) => (
                          <form key={t.profile_id} action={removeBatchTeacher}>
                            <input type="hidden" name="batchId" value={b.id} />
                            <input type="hidden" name="profileId" value={t.profile_id} />
                            <Button type="submit" variant="danger">
                              Remove {(team ?? []).find((m) => (m as { profile_id?: string }).profile_id === t.profile_id)?.profiles.full_name ?? "teacher"}
                            </Button>
                          </form>
                        ))}
                        {free.length > 0 ? (
                          <form action={assignBatchTeacher} className="flex items-center gap-2">
                            <input type="hidden" name="batchId" value={b.id} />
                            <select name="profileId" aria-label={`Add a teacher to ${b.name}`} className="rounded-lg border border-line px-2 py-1 text-sm">
                              {free.map((m) => (
                                <option key={m.id} value={(m as { profile_id?: string }).profile_id}>
                                  {m.profiles.full_name}
                                </option>
                              ))}
                            </select>
                            <Button type="submit" variant="secondary">Add teacher</Button>
                          </form>
                        ) : null}
                      </div>
                    ) : null}
                  </li>
                );
              })}
            </ul>
          ) : (
            <p className="mb-4 text-sm text-muted">No batches yet.</p>
          )}
          <BatchForm institutionId={inst.id} />
        </Card>
        <Card title="Enrol students">
          <p className="mb-3 text-sm text-muted">
            Parents enter this code to enrol their child and agree to share
            results. You never see a student without that agreement.
          </p>
          <InviteForm
            institutionId={inst.id}
            kind="student"
            batches={batches ?? []}
            isOwner={isOwner}
          />
        </Card>
        <Card title="Notice board">
          <form action={postNotice} className="mb-3 flex flex-col gap-2 text-sm">
            <input type="hidden" name="institutionId" value={inst.id} />
            <input name="title" required maxLength={80} placeholder="Title" aria-label="Notice title" className="rounded-lg border border-line px-3 py-2" />
            <textarea name="body" required maxLength={500} rows={3} placeholder="What parents need to know" aria-label="Notice text" className="rounded-lg border border-line px-3 py-2" />
            <select name="batchId" aria-label="Who sees it" className="rounded-lg border border-line px-3 py-2">
              {isOwner ? <option value="">Whole centre</option> : null}
              {(batches ?? []).map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
            </select>
            <Button type="submit">Post notice</Button>
          </form>
          {notices.length === 0 ? <p className="text-sm text-muted">No notices yet. Parents see them for their child&apos;s batch. They disappear after 30 days.</p> : (
            <ul className="divide-y divide-line text-sm">
              {notices.map((n) => (
                <li key={n.id} className="flex items-start justify-between gap-2 py-2">
                  <span><b>{n.title}</b> <span className="text-xs text-muted">· {n.batch ?? "Whole centre"}</span><br />{n.body}</span>
                  {isOwner || n.mine ? (
                    <form action={removeNotice}><input type="hidden" name="noticeId" value={n.id} /><Button type="submit" variant="secondary">Remove</Button></form>
                  ) : null}
                </li>
              ))}
            </ul>
          )}
        </Card>
        <Card title="Notes you sent">
          {sent.length === 0 ? <p className="text-sm text-muted">Notes go to the parent first. Keep them about practice and effort, never about ranking. Up to three a day for one child.</p> : (
            <ul className="divide-y divide-line text-sm">
              {sent.map((n) => (
                <li key={n.id} className="py-2"><b>{n.student}</b>: {n.body}<span className="block text-xs text-muted">{n.seen ? "Read by parent" : "Not read yet"}</span></li>
              ))}
            </ul>
          )}
        </Card>
        {isOwner ? (
          <Card title="Centre profile">
            <CentreProfileForm centre={inst} />
          </Card>
        ) : null}
        {isOwner ? (
          <Card title="Outside AI for your material">
            <p className="text-sm text-muted">
              When on, the wording of your own question papers can be sent to an AI to draft solved answers. Never names, marks or a child&apos;s answers. Every draft waits for a teacher to approve it.
              {" "}It is {inst.ai_material_ok ? "on" : "off"} now. Each change is logged.
            </p>
            <form action={setCentreAi} className="mt-2">
              <input type="hidden" name="institutionId" value={inst.id} />
              <input type="hidden" name="on" value={inst.ai_material_ok ? "false" : "true"} />
              <Button type="submit" variant={inst.ai_material_ok ? "danger" : "secondary"}>{inst.ai_material_ok ? "Switch off" : "Switch on"}</Button>
            </form>
          </Card>
        ) : null}
        {isOwner ? (
          <Card title="Recent activity">
            {!activity || activity.length === 0 ? (
              <p className="text-sm text-muted">Nothing yet.</p>
            ) : (
              <ul className="divide-y divide-line text-sm">
                {(activity as { created_at: string; action: string; actor_name: string | null }[]).map((a, i) => (
                  <li key={i} className="py-1.5">
                    <span className="font-medium">{ACTIVITY[a.action] ?? a.action}</span>
                    <span className="text-muted">
                      {" "}· {a.actor_name ?? "Someone"} · {new Date(a.created_at).toLocaleString("en-IN", { dateStyle: "medium", timeStyle: "short" })}
                    </span>
                  </li>
                ))}
              </ul>
            )}
            <p className="mt-2 text-xs text-muted">Only owners can see this. It cannot be edited.</p>
          </Card>
        ) : null}
        <Card title="Teachers">
          <ul className="mb-4 divide-y divide-line text-sm">
            {(team ?? []).map((m) => (
              <li key={m.id} className="py-2">
                {m.profiles.full_name}{" "}
                <span className="text-muted">· {m.role}</span>
              </li>
            ))}
          </ul>
          <InviteForm
            institutionId={inst.id}
            kind="teacher"
            batches={[]}
            isOwner={isOwner}
          />
        </Card>
      </div>
    </>
  );
}
