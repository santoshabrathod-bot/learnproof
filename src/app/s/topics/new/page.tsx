import type { Metadata } from "next";
import { Card, Notice, PageTitle } from "@/components/ui";
import { TopicForm } from "@/components/forms";
import { getCurriculum, getVisibleStudents } from "@/lib/curriculum";

export const metadata: Metadata = { title: "Register a Topic" };

export default async function RegisterTopicPage() {
  const [students, chapters] = await Promise.all([
    getVisibleStudents(),
    getCurriculum(),
  ]);
  const student = students[0];
  return (
    <>
      <PageTitle
        title="Register a topic"
        subtitle="Tell us what you have already learned. LearnProof will not teach it."
      />
      {!student ? (
        <Notice tone="info">
          Set up your student profile on the My Performance page first.
        </Notice>
      ) : student.consent_status !== "granted" ? (
        <Notice tone="info">
          A parent or guardian needs to link your account and give consent
          before you can register topics.
        </Notice>
      ) : (
        <Card>
          <TopicForm
            students={[
              {
                id: student.id,
                name: student.full_name,
                classLevel: student.class_level,
              },
            ]}
            chapters={chapters}
            nextHref="/s"
          />
        </Card>
      )}
    </>
  );
}
