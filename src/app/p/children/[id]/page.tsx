import Link from "next/link";
import { notFound } from "next/navigation";
import type { Metadata } from "next";
import { Button, ButtonLink, Card, EmptyState, PageTitle } from "@/components/ui";
import { ChildLoginForm, ClaimCodeButton, ShareForm } from "@/components/forms";
import { endEnrollment } from "@/app/actions/family";
import {
  getPolicyVersion,
  getRegisteredTopics,
  getSiblingTopics,
  getVisibleStudents,
} from "@/lib/curriculum";
import { createClient } from "@/lib/supabase/server";
import { TopicList } from "@/components/topic-list";
import { WorkoutList } from "@/components/workout-list";
import { PracticeDigest } from "@/components/practice-digest";
import { BadgeRow, SprintCard } from "@/components/sprint-card";
import { getAvailableWorkouts, getAwards, getDigest, getRecommendedWorkouts, getSprint } from "@/lib/workout";
import { getAssessableTopics, getCogReadyTopics, getCogResults, getOpenAssessments, getOpenCog, getResults } from "@/lib/assessment";
import { bandText } from "@/lib/report";
import { getDashboardData } from "@/lib/dashboard-data";
import { buildInsight } from "@/lib/insight";
import { DCard, ParentSummary } from "@/components/dashboard/cards";

export const metadata: Metadata = { title: "Child overview" };

type Enrollment = {
  id: string;
  status: string;
  started_at: string;
  ended_at: string | null;
  institutions: { name: string };
};

export default async function ChildPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const students = await getVisibleStudents();
  const student = students.find((s) => s.id === id);
  if (!student) notFound();
  const supabase = await createClient();
  const [topics, policyVersion, { data: enrollments }] = await Promise.all([
    getRegisteredTopics(id),
    getPolicyVersion(),
    supabase
      .from("student_enrollments")
      .select("id, status, started_at, ended_at, institutions(name)")
      .eq("student_id", id)
      .order("started_at", { ascending: false })
      .returns<Enrollment[]>(),
  ]);
  const siblings = await getSiblingTopics(topics.map((t) => t.topic_id));
  const checkIds = [...topics.map((t) => t.topic_id), ...siblings.map((t) => t.id)];
  const [dash, assessable, open, results, cogReady, cogOpen, cogResults, workouts, recommended, sprint, awards, digest] = await Promise.all([
    getDashboardData(id),
    getAssessableTopics(checkIds),
    getOpenAssessments(id),
    getResults(id),
    getCogReadyTopics(checkIds),
    getOpenCog(id),
    getCogResults(id),
    getAvailableWorkouts(id),
    getRecommendedWorkouts(id),
    getSprint(id),
    getAwards(id),
    getDigest(id),
  ]);
  const first = recommended[0];
  const insight = buildInsight({
    parameters: dash.latest?.parameters ?? [],
    comparison: dash.comparison,
    next: first ? { workout: first.template_name, minutes: first.minutes || 2, parameter: first.parameter as never } : null,
    sprint: sprint && !sprint.ended ? { day: sprint.day_no, days: sprint.days, activities: sprint.items.length, minutes: sprint.minutes_today } : null,
    audience: "parent",
    name: student.full_name.split(" ")[0],
  });
  const active = (enrollments ?? []).filter((e) => e.status === "active");
  return (
    <>
      <PageTitle
        title={student.full_name}
        subtitle={`Class ${student.class_level} · CBSE`}
      />
      <DCard title={`How ${student.full_name.split(" ")[0]} is doing`} sub="Thinking skills, in plain words." className="mb-4">
        <ParentSummary name={student.full_name} data={dash} insight={insight} />
      </DCard>
      <div className="grid gap-4 md:grid-cols-2">
        <Card title="Performance">
          {results.length === 0 ? (
            <EmptyState title="No assessments yet">
              Competency, skills and progress appear here once your child
              completes an assessment. Start one from a registered topic.
            </EmptyState>
          ) : (
            <ul className="divide-y divide-line">
              {results.slice(0, 5).map((r) => (
                <li key={r.id} className="py-2 text-sm">
                  <p className="font-medium">{r.topics.title}</p>
                  <p className="text-xs text-muted">
                    {bandText(r)} ·{" "}
                    <Link href={`/p/reports/${r.id}`} className="font-medium text-accent underline">
                      View report
                    </Link>
                  </p>
                </li>
              ))}
            </ul>
          )}
          <p className="mt-3 text-xs text-muted">
            For a true reading, let your child answer on their own.
          </p>
        </Card>
        <Card title="Topics registered">
          {student.consent_status === "granted" ? (
            <div className="mb-3">
              <ButtonLink href={`/p/children/${id}/topics/new`}>
                Register a topic
              </ButtonLink>
            </div>
          ) : null}
          {topics.length === 0 ? (
            <p className="text-sm text-muted">
              Your child has not registered any topics yet.
            </p>
          ) : (
            <TopicList
              topics={topics}
              assessable={assessable}
              open={open}
              results={results}
              studentId={id}
              base="/p"
              canStart={student.consent_status === "granted"}
              cogReady={cogReady}
              cogOpen={cogOpen}
              cogResults={cogResults}
              siblings={siblings}
            />
          )}
        </Card>
        <Card title="This week's practice">
          <PracticeDigest digest={digest} />
        </Card>
        <Card title="7-day sprint">
          <SprintCard studentId={id} sprint={sprint} />
        </Card>
        <Card title="Practice badges">
          <BadgeRow awards={awards} />
        </Card>
        <Card title="Practice workouts">
          <WorkoutList workouts={workouts} studentId={id} recommended={recommended} />
        </Card>
        {!student.profile_id ? (
          <Card title="Give your child a login">
            <p className="mb-3 text-sm text-muted">
              No email needed. Choose a username and password for your child.
            </p>
            <ChildLoginForm studentId={student.id} />
            <details className="mt-4 text-sm">
              <summary className="cursor-pointer text-muted">My child already has an email and will sign up themselves</summary>
              <p className="my-2 text-muted">Your child signs up as a student, then enters this code to take over this record.</p>
              <ClaimCodeButton studentId={student.id} />
            </details>
          </Card>
        ) : null}
        <Card title="Tuition centre sharing">
          {active.length > 0 ? (
            <ul className="mb-4 space-y-2">
              {active.map((e) => (
                <li
                  key={e.id}
                  className="flex items-center justify-between gap-3 rounded-lg bg-slate-50 p-3 text-sm"
                >
                  <span>
                    <span className="font-medium">{e.institutions.name}</span>{" "}
                    can see assessment results
                  </span>
                  <form action={endEnrollment}>
                    <input type="hidden" name="enrollmentId" value={e.id} />
                    <Button type="submit" variant="danger">
                      Stop sharing
                    </Button>
                  </form>
                </li>
              ))}
            </ul>
          ) : (
            <p className="mb-4 text-sm text-muted">
              Results are not shared with any centre. Your child&apos;s history
              always stays with your child.
            </p>
          )}
          <ShareForm studentId={student.id} policyVersion={policyVersion} />
        </Card>
      </div>
    </>
  );
}
