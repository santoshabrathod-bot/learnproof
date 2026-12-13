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
import { getRegisteredTopics, getVisibleStudents } from "@/lib/curriculum";
import { sourceLabel } from "@/lib/roles";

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
        <Card title="Overall competency">
          <EmptyState title="No measurements yet">
            Your competency appears here after your first assessment. We never
            show a score without enough evidence.
          </EmptyState>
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
            <ul className="divide-y divide-line">
              {topics.slice(0, 6).map((t) => (
                <li key={t.id} className="py-2 text-sm">
                  <p className="font-medium">{t.topics.title}</p>
                  <p className="text-xs text-muted">
                    {t.topics.chapters.subjects.name} ·{" "}
                    {sourceLabel(t.learning_source)} · learned {t.learned_on}
                  </p>
                </li>
              ))}
            </ul>
          )}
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
