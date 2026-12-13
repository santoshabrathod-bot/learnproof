import type { Metadata } from "next";
import { EmptyState, PageTitle } from "@/components/ui";
import { getRegisteredTopics } from "@/lib/curriculum";
import { sourceLabel } from "@/lib/roles";

export const metadata: Metadata = { title: "My Learning Record" };

export default async function RecordPage() {
  const topics = await getRegisteredTopics();
  return (
    <>
      <PageTitle
        title="My learning record"
        subtitle="Everything you have registered. Assessment history and verified competencies will appear here as they happen."
      />
      {topics.length === 0 ? (
        <EmptyState title="Nothing recorded yet">
          Register a topic to start your record.
        </EmptyState>
      ) : (
        <ol className="space-y-3">
          {topics.map((t) => (
            <li
              key={t.id}
              className="rounded-xl border border-line bg-white p-4"
            >
              <p className="font-semibold">{t.topics.title}</p>
              <p className="text-sm text-muted">
                Class {t.topics.chapters.classes.level} ·{" "}
                {t.topics.chapters.subjects.name} · Chapter{" "}
                {t.topics.chapters.number}: {t.topics.chapters.title}
              </p>
              <p className="mt-1 text-xs text-muted">
                {sourceLabel(t.learning_source)} · learned {t.learned_on}
                {t.confidence ? ` · confidence ${t.confidence}/5` : ""}
                {t.topics.status === "pending_review"
                  ? " · topic awaiting review"
                  : ""}
              </p>
            </li>
          ))}
        </ol>
      )}
    </>
  );
}
