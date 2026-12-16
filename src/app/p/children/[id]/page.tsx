import Link from "next/link";
import { notFound } from "next/navigation";
import type { Metadata } from "next";
import { Button, ButtonLink, Card } from "@/components/ui";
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
import { PrivacyChoices } from "@/components/privacy-choices";
import { WorkoutList } from "@/components/workout-list";
import { PracticeDigest } from "@/components/practice-digest";
import { BadgeRow, SprintCard } from "@/components/sprint-card";
import { getRewards } from "@/lib/rewards";
import { getParentMessages, getParentPapers } from "@/lib/centre-messages";
import { ParentMessages, ParentPapers } from "@/components/centre-messages";
import { ParentRewards } from "@/components/rewards-card";
import { getAvailableWorkouts, getAwards, getDigest, getRecommendedWorkouts, getSprint } from "@/lib/workout";
import { getAssessableTopics, getCogReadyTopics, getCogResults, getOpenAssessments, getOpenCog, getResults } from "@/lib/assessment";
import { bandText } from "@/lib/report";
import { Radar } from "@/components/dashboard/radar";
import { getDashboardData } from "@/lib/dashboard-data";
import { buildInsight } from "@/lib/insight";
import { DCard, Header, Journey, ParentSummary, Performance } from "@/components/dashboard/cards";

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
  const [dash, assessable, open, results, cogReady, cogOpen, cogResults, workouts, recommended, sprint, awards, digest, rewards, messages, papers] = await Promise.all([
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
    getRewards(id),
    getParentMessages(id),
    getParentPapers(id),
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
      <Header parent name={student.full_name} classLevel={student.class_level} streak={rewards.summary.streak} />
      <DCard title={`How ${student.full_name.split(" ")[0]} is doing`} sub="Thinking skills, in plain words." className="mb-4">
        <ParentSummary name={student.full_name} data={dash} insight={insight} />
      </DCard>
      <div className="grid gap-4 lg:grid-cols-12">
        <DCard title="Cognitive Performance" sub={dash.latest ? "CBSE Competency Index" : "Waiting for evidence"} className="lg:col-span-4">
          <Performance data={dash} hasStart={cogReady.size > 0} />
        </DCard>
        <DCard title="Cognitive Profile" sub="Tap a skill for details." className="lg:col-span-4">
          {dash.skills.length ? (
            <Radar skills={dash.skills} />
          ) : (
            <p className="rounded-xl border-2 border-dashed border-indigo-200 p-4 text-center text-sm text-muted">The six skills appear after the first cognitive check.</p>
          )}
        </DCard>
        <DCard title="Learning Journey" sub="Only checks with equivalent questions are compared." className="lg:col-span-4">
          <Journey points={dash.journey} comparable={dash.comparison?.comparable ?? false} reasons={dash.comparison?.reasons ?? []} />
        </DCard>
        <DCard title="Topics registered" className="lg:col-span-6">
          {student.consent_status === "granted" ? (
            <div className="mb-3">
              <ButtonLink href={`/p/children/${id}/topics/new`}>Register a topic</ButtonLink>
            </div>
          ) : null}
          {topics.length === 0 ? (
            <p className="text-sm text-muted">Your child has not registered any topics yet.</p>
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
          <p className="mt-3 text-xs text-muted">For a true reading, let your child answer on their own.</p>
        </DCard>
        <DCard title="Reports" className="lg:col-span-6">
          {results.length === 0 && cogResults.length === 0 ? (
            <p className="text-sm text-muted">Reports appear here once your child completes an assessment.</p>
          ) : (
            <ul className="divide-y divide-line">
              {results.slice(0, 5).map((r) => (
                <li key={r.id} className="py-2 text-sm">
                  <p className="font-medium">{r.topics.title}</p>
                  <p className="text-xs text-muted">
                    {bandText(r)} · <Link href={`/p/reports/${r.id}`} className="font-medium text-accent underline">View report</Link>
                  </p>
                </li>
              ))}
              {cogResults.slice(0, 3).map((r) => (
                <li key={r.id} className="py-2 text-sm">
                  <Link href={`/p/cognitive/${r.id}`} className="font-medium text-accent underline">Open cognitive report</Link>
                </li>
              ))}
            </ul>
          )}
        </DCard>
        <DCard title="This week's practice" className="lg:col-span-6">
          <PracticeDigest digest={digest} />
        </DCard>
        <DCard title="7-day sprint" className="lg:col-span-6">
          <SprintCard studentId={id} sprint={sprint} />
        </DCard>
        <DCard title="Points, level and gifts" className="lg:col-span-6">
          <ParentRewards studentId={id} summary={rewards.summary} gifts={rewards.gifts} />
        </DCard>
        <DCard title="Practice badges" className="lg:col-span-6">
          <BadgeRow awards={awards} />
        </DCard>
        <DCard title="Practice workouts" className="lg:col-span-6">
          <WorkoutList ghosts={rewards.ghosts} workouts={workouts} studentId={id} recommended={recommended} />
        </DCard>
        {!student.profile_id ? (
          <Card title="Give your child a login" className="lg:col-span-6">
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
        <DCard title="Messages from the centre" className="lg:col-span-6">
          <ParentMessages notes={messages.notes} notices={messages.notices} />
        </DCard>
        <DCard title="Papers from the centre" className="lg:col-span-6">
          <ParentPapers papers={papers} />
        </DCard>
        <PrivacyChoices studentId={student.id} policyVersion={policyVersion} className="lg:col-span-6" />
        <Card title="Tuition centre sharing" className="lg:col-span-6">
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
