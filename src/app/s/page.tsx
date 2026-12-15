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
import { getAvailableWorkouts, getAwards, getDigest, getRecommendedWorkouts, getSprint } from "@/lib/workout";
import { getAssessableTopics, getCogReadyTopics, getCogResults, getOpenAssessments, getOpenCog, getResults } from "@/lib/assessment";
import { getRegisteredTopics, getSiblingTopics, getVisibleStudents } from "@/lib/curriculum";
import { bandText } from "@/lib/report";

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
  const [assessable, open, results, cogReady, cogOpen, cogResults, workouts, recommended, sprint, awards, digest] = await Promise.all([
    getAssessableTopics(checkIds),
    getOpenAssessments(student.id),
    getResults(student.id),
    getCogReadyTopics(topics.map((t) => t.topic_id)),
    getOpenCog(student.id),
    getCogResults(student.id),
    getAvailableWorkouts(student.id),
    getRecommendedWorkouts(student.id),
    getSprint(student.id),
    getAwards(student.id),
    getDigest(student.id),
  ]);
  return (
    <>
      <PageTitle
        title={`Hi ${student.full_name.split(" ")[0]}`}
        subtitle={`Class ${student.class_level} · CBSE`}
      />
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
      <div className="grid gap-4 md:grid-cols-2">
        <Card title="Latest results">
          {results.length === 0 ? (
            <EmptyState title="No measurements yet">
              Your results appear here after your first assessment. We never
              show a score without enough evidence.
            </EmptyState>
          ) : (
            <ul className="divide-y divide-line">
              {results.slice(0, 5).map((r) => (
                <li key={r.id} className="py-2 text-sm">
                  <p className="font-medium">{r.topics.title}</p>
                  <p className="text-xs text-muted">
                    {bandText(r)} ·{" "}
                    <Link href={`/s/reports/${r.id}`} className="font-medium text-accent underline">
                      View report
                    </Link>
                  </p>
                </li>
              ))}
            </ul>
          )}
        </Card>
        <Card title="Topics you have registered">
          {topics.length === 0 ? (
            <EmptyState
              title="No topics yet"
              action={
                student.consent_status === "granted" ? (
                  <ButtonLink href="/s/topics/new">Register a topic</ButtonLink>
                ) : undefined
              }
            >
              Tell us what you have learned at school or tuition. We will never
              start a lesson.
            </EmptyState>
          ) : (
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
          )}
        </Card>
        <Card title="This week's practice">
          <PracticeDigest digest={digest} />
        </Card>
        <Card title="7-day sprint">
          <SprintCard studentId={student.id} sprint={sprint} />
        </Card>
        <Card title="Practice badges">
          <BadgeRow awards={awards} />
        </Card>
        <Card title="Practice workouts">
          <WorkoutList workouts={workouts} studentId={student.id} recommended={recommended} />
        </Card>
        <Card title="Upcoming reassessments">
          <p className="text-sm text-muted">
            Reassessment reminders start after your first assessment.
          </p>
        </Card>
        <Card title="Improvement summary">
          <p className="text-sm text-muted">
            Improvement missions are chosen from your assessment results.
          </p>
        </Card>
      </div>
    </>
  );
}
