import Link from "next/link";
import type { Metadata } from "next";
import { ButtonLink, Card, EmptyState, PageTitle } from "@/components/ui";
import { getVisibleStudents } from "@/lib/curriculum";

export const metadata: Metadata = { title: "My children" };

export default async function ParentHome() {
  const students = await getVisibleStudents();
  return (
    <>
      <PageTitle
        title="My children"
        subtitle="Performance, progress and sharing for each child."
      />
      {students.length === 0 ? (
        <EmptyState
          title="No children added yet"
          action={
            <div className="flex flex-wrap justify-center gap-2">
              <ButtonLink href="/p/children/new">Add a child</ButtonLink>
              <ButtonLink href="/p/link" variant="secondary">
                My child already has an account
              </ButtonLink>
            </div>
          }
        >
          Add your child to give consent and let them register what they have
          learned.
        </EmptyState>
      ) : (
        <ul className="grid gap-4 sm:grid-cols-2">
          {students.map((s) => (
            <li key={s.id}>
              <Card>
                <Link href={`/p/children/${s.id}`} className="block">
                  <h2 className="text-lg font-semibold text-accent">
                    {s.full_name}
                  </h2>
                  <p className="text-sm text-muted">
                    Class {s.class_level} · CBSE
                  </p>
                  <p className="mt-2 text-sm">
                    {s.profile_id
                      ? "Has a login"
                      : "No login yet. Create a code on the child's page."}
                  </p>
                  <p className="mt-1 text-xs text-muted">
                    No assessments yet. Performance shows here after the first
                    assessment.
                  </p>
                </Link>
              </Card>
            </li>
          ))}
        </ul>
      )}
    </>
  );
}
