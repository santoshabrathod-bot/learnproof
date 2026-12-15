import type { Metadata } from "next";
import { Card, EmptyState, PageTitle } from "@/components/ui";
import {
  BatchForm,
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

type Member = {
  id: string;
  role: string;
  status: string;
  institutions: { id: string; name: string; city: string | null };
};

export default async function CentreHome() {
  const profile = await getProfile();
  const supabase = await createClient();
  const { data: memberships } = await supabase
    .from("institution_members")
    .select("id, role, status, institutions(id, name, city)")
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
  const [{ data: batches }, { data: team }, { data: enrolments }] =
    await Promise.all([
      supabase
        .from("batches")
        .select("id, name, class_level")
        .eq("institution_id", inst.id)
        .order("name"),
      supabase
        .from("institution_members")
        .select("id, role, profiles(full_name)")
        .eq("institution_id", inst.id)
        .eq("status", "active")
        .returns<
          { id: string; role: string; profiles: { full_name: string } }[]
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
    ]);
  return (
    <>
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
              {batches.map((b) => (
                <li key={b.id} className="py-2">
                  {b.name}
                  {b.class_level ? (
                    <span className="text-muted"> · Class {b.class_level}</span>
                  ) : null}
                </li>
              ))}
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
