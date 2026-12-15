import { notFound } from "next/navigation";
import type { Metadata } from "next";
import { Card, Notice, PageTitle } from "@/components/ui";
import { TopicForm } from "@/components/forms";
import { getCurriculum, getVisibleStudents } from "@/lib/curriculum";

export const metadata: Metadata = { title: "Register a topic for your child" };

export default async function ParentRegisterTopicPage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const [students, chapters] = await Promise.all([
    getVisibleStudents(),
    getCurriculum(),
  ]);
  const student = students.find((s) => s.id === id);
  if (!student) notFound();
  return (
    <>
      <PageTitle
        title={`Register a topic for ${student.full_name}`}
        subtitle="Record what your child has already learned. LearnProof will not teach it."
      />
      {student.consent_status !== "granted" ? (
        <Notice tone="info">
          Consent for this child has not been recorded yet, so topics cannot be
          registered.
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
            nextHref={`/p/children/${student.id}`}
          />
        </Card>
      )}
    </>
  );
}
