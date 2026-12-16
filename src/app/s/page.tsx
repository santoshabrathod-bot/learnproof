import Link from "next/link";
import type { Metadata } from "next";
import {
  ButtonLink,
  Card,
  EmptyState,
  Notice,
  PageTitle,
} from "@/components/ui";
import {
  ClaimForm,
  OwnStudentForm,
  ParentLinkCodeButton,
} from "@/components/forms";
import { TopicList } from "@/components/topic-list";
import { WorkoutList } from "@/components/workout-list";
import { PracticeDigest } from "@/components/practice-digest";
import { BadgeRow, SprintCard } from "@/components/sprint-card";
import { getRewards } from "@/lib/rewards";
import { getStudentNotes } from "@/lib/centre-messages";
import { StudentNotes } from "@/components/centre-messages";
import { RewardsCard } from "@/components/rewards-card";
import { getAvailableWorkouts, getAwards, getDigest, getRecommendedWorkouts, getSprint } from "@/lib/workout";
import { getAssessableTopics, getCogReadyTopics, getCogResults, getOpenAssessments, getOpenCog, getResults } from "@/lib/assessment";
import { getRegisteredTopics, getSiblingTopics, getVisibleStudents } from "@/lib/curriculum";
import { bandText } from "@/lib/report";
import { getDashboardData } from "@/lib/dashboard-data";
import { buildInsight } from "@/lib/insight";
import { Radar } from "@/components/dashboard/radar";
import { DCard, Header, InsightCard, Journey, Performance, WorkoutHero } from "@/components/dashboard/cards";

export const metadata: Metadata = { title: "My Performance" };

export default async function StudentHome() {
  const [student] = await getVisibleStudents();
  if (!student) {
    return (
      <>
        <PageTitle
          title="Welcome to LearnProof"
          subtitle="Link your account so we can keep your learning record."
        />
        <div className="grid gap-4 md:grid-cols-2">
          <Card title="My parent already added me">
            <ClaimForm />
          </Card>
          <Card title="I am setting up myself">
            <p className="mb-3 text-sm text-muted">
              A parent or guardian will need to link and give consent before you
              can register topics.
            </p>
            <OwnStudentForm />
          </Card>
        </div>
      </>
    );
  }
  const topics = await getRegisteredTopics(student.id);
  const siblings = await getSiblingTopics(topics.map((t) => t.topic_id));
  const checkIds = [...topics.map((t) => t.topic_id), ...siblings.map((t) => t.id)];
  const [dash, assessable, open, results, cogReady, cogOpen, cogResults, workouts, recommended, sprint, awards, digest, rewards, notes] = await Promise.all([
    getDashboardData(student.id),
    getAssessableTopics(checkIds),
    getOpenAssessments(student.id),
    getResults(student.id),
    getCogReadyTopics(checkIds),
    getOpenCog(student.id),
    getCogResults(student.id),
    getAvailableWorkouts(student.id),
    getRecommendedWorkouts(student.id),
    getSprint(student.id),
    getAwards(student.id),
    getDigest(student.id),
    getRewards(student.id),
    getStudentNotes(student.id),
  ]);
  const first = recommended[0];
  const insight = buildInsight({
    parameters: dash.latest?.parameters ?? [],
    comparison: dash.comparison,
    next: first ? { workout: first.template_name, minutes: first.minutes || 2, parameter: first.parameter as never } : null,
    sprint: sprint && !sprint.ended ? { day: sprint.day_no, days: sprint.days, activities: sprint.items.length, minutes: sprint.minutes_today } : null,
    audience: "student",
    name: student.full_name.split(" ")[0],
  });
  const plan = (sprint && !sprint.ended && sprint.items.length ? sprint.items.filter((w) => !w.done) : recommended).slice(0, 3);
  return (
    <>
      <Header name={student.full_name} classLevel={student.class_level} streak={rewards.summary.streak} />
      {student.consent_status !== "granted" ? (
        <Card title="A parent needs to link your account" className="mb-4">
          <Notice tone="info">
            Until a parent or guardian gives consent you cannot register topics.
          </Notice>
          <div className="mt-3">
            <ParentLinkCodeButton />
          </div>
        </Card>
      ) : null}
      <div className="grid gap-4 lg:grid-cols-12">
        <DCard title="Your Cognitive Performance" sub={dash.latest ? "CBSE Competency Index" : "Waiting for evidence"} className="lg:col-span-4">
          <Performance data={dash} hasStart={cogReady.size > 0} />
        </DCard>
        <DCard title="Your Cognitive Profile" sub="Tap a skill for details." className="lg:col-span-4">
          {dash.skills.length ? (
            <Radar skills={dash.skills} />
          ) : (
            <p className="rounded-xl border-2 border-dashed border-indigo-200 p-4 text-center text-sm text-muted">The six skills appear after your first cognitive check.</p>
          )}
        </DCard>
        <div className="lg:col-span-4">
          <WorkoutHero
            items={plan.map((w) => ({ title: w.template_name, trains: `${w.parameter} · ${w.title}`, minutes: w.minutes || 2 }))}
            minutes={plan.reduce((a, w) => a + (w.minutes || 2), 0)}
            sprintLine={sprint && !sprint.ended ? `Sprint day ${sprint.day_no} of ${sprint.days}` : null}
            startHref="#workouts"
            hasResult={dash.latest !== null}
          />
        </div>
        <DCard id="topics" title="My Topics" className="lg:col-span-4">
          {topics.length === 0 ? (
            <EmptyState
              title="No topics yet"
              action={student.consent_status === "granted" ? <ButtonLink href="/s/topics/new">Register a topic</ButtonLink> : undefined}
            >
              Tell us what you have learned at school or tuition. We will never start a lesson.
            </EmptyState>
          ) : (
            <>
              <TopicList
                topics={topics.slice(0, 6)}
                assessable={assessable}
                open={open}
                results={results}
                studentId={student.id}
                base="/s"
                canStart={student.consent_status === "granted"}
                cogReady={cogReady}
                cogOpen={cogOpen}
                cogResults={cogResults}
                siblings={siblings}
              />
              {student.consent_status === "granted" ? (
                <div className="mt-3"><ButtonLink href="/s/topics/new" variant="secondary" className="w-full">+ Register a new topic</ButtonLink></div>
              ) : null}
            </>
          )}
        </DCard>
        <DCard id="journey" title="My Learning Journey" sub="Only checks with equivalent questions are compared." className="lg:col-span-5">
          <Journey points={dash.journey} comparable={dash.comparison?.comparable ?? false} reasons={dash.comparison?.reasons ?? []} />
        </DCard>
        <DCard title="7-Day Cognitive Sprint" className="lg:col-span-3">
          <SprintCard studentId={student.id} sprint={sprint} />
        </DCard>
        <DCard title="Your Performance Insight" className="lg:col-span-6">
          <InsightCard insight={insight} />
        </DCard>
        <DCard title="Your level" className="lg:col-span-6">
          <RewardsCard summary={rewards.summary} gifts={rewards.gifts} />
        </DCard>
        {notes.length > 0 ? (
          <DCard title="Notes from your teacher" className="lg:col-span-6">
            <StudentNotes notes={notes} />
          </DCard>
        ) : null}
        <DCard id="achievements" title="Achievements" className="lg:col-span-6">
          <BadgeRow awards={awards} />
        </DCard>
        <DCard id="workouts" title="Practice workouts" className="lg:col-span-12">
          <WorkoutList ghosts={rewards.ghosts} workouts={workouts} studentId={student.id} recommended={recommended} />
        </DCard>
        <DCard title="This week's practice" className="lg:col-span-6">
          <PracticeDigest digest={digest} />
        </DCard>
        <DCard title="Latest reports" className="lg:col-span-6">
          {results.length === 0 ? (
            <p className="text-sm text-muted">Your reports appear here after your first assessment. We never show a score without enough evidence.</p>
          ) : (
            <ul className="divide-y divide-line">
              {results.slice(0, 5).map((r) => (
                <li key={r.id} className="py-2 text-sm">
                  <p className="font-medium">{r.topics.title}</p>
                  <p className="text-xs text-muted">
                    {bandText(r)} ·{" "}
                    <Link href={`/s/reports/${r.id}`} className="font-medium text-accent underline">View report</Link>
                  </p>
                </li>
              ))}
              {cogResults.slice(0, 3).map((r) => (
                <li key={r.id} className="py-2 text-sm">
                  <Link href={`/s/cognitive/${r.id}`} className="font-medium text-accent underline">Open cognitive report</Link>
                </li>
              ))}
            </ul>
          )}
        </DCard>
      </div>
    </>
  );
}
