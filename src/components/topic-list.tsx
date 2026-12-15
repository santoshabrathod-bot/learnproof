import Link from "next/link";
import { StartAssessmentButton } from "@/components/assessment";
import { StartCognitiveButton } from "@/components/cognitive-assessment";
import type { ResultRow } from "@/lib/assessment";
import { bandText } from "@/lib/report";
import type { RegisteredTopic, SiblingTopic } from "@/lib/curriculum";
import { sourceLabel } from "@/lib/roles";

// Registered topics, each with the right next action: start, continue or view the last report.
export function TopicList({
  topics,
  assessable,
  open,
  results,
  studentId,
  base,
  canStart,
  cogReady,
  cogOpen,
  cogResults,
  siblings = [],
}: {
  topics: RegisteredTopic[];
  assessable: Set<string>;
  open: Map<string, string>;
  results: ResultRow[];
  studentId: string;
  base: string;
  canStart: boolean;
  cogReady: Set<string>;
  cogOpen: Map<string, string>;
  cogResults: { id: string; topic_id: string }[];
  siblings?: SiblingTopic[];
}) {
  const ready = siblings.filter((t) => assessable.has(t.id) || open.has(t.id) || cogReady.has(t.id) || cogOpen.has(t.id));
  return (
    <>
    <ul className="divide-y divide-line">
      {topics.map((t) => {
        const latest = results.find((r) => r.topic_id === t.topic_id);
        const openId = open.get(t.topic_id);
        return (
          <li key={t.id} className="space-y-2 py-3 text-sm">
            <div>
              <p className="font-medium">{t.topics.title}</p>
              <p className="text-xs text-muted">
                {t.topics.chapters.subjects.name} · {sourceLabel(t.learning_source)} · learned {t.learned_on}
              </p>
            </div>
            {latest ? (
              <p className="text-xs">
                Last result: <span className="font-semibold">{bandText(latest)}</span> ·{" "}
                <Link href={`${base}/reports/${latest.id}`} className="font-medium text-accent underline">
                  View report
                </Link>
              </p>
            ) : null}
            {cogResults.find((c) => c.topic_id === t.topic_id) ? (
              <p className="text-xs">
                Cognitive check:{" "}
                <Link href={`${base}/cognitive/${cogResults.find((c) => c.topic_id === t.topic_id)!.id}`} className="font-medium text-accent underline">
                  View cognitive report
                </Link>
              </p>
            ) : null}
            {canStart && cogOpen.get(t.topic_id) ? (
              <Link href={`${base}/cogassess/${cogOpen.get(t.topic_id)}`} className="inline-flex min-h-11 items-center rounded-lg border border-line px-4 text-sm font-semibold text-ink hover:bg-slate-50">
                Continue cognitive check
              </Link>
            ) : canStart && cogReady.has(t.topic_id) ? (
              <StartCognitiveButton studentId={studentId} topicId={t.topic_id} label={cogResults.some((c) => c.topic_id === t.topic_id) ? "Check progress with a new form (pilot)" : "Start cognitive check (pilot)"} />
            ) : null}
            {!canStart ? null : openId ? (
              <Link
                href={`${base}/assess/${openId}`}
                className="inline-flex min-h-11 items-center rounded-lg bg-accent px-4 text-sm font-semibold text-white hover:bg-indigo-800"
              >
                Continue assessment
              </Link>
            ) : assessable.has(t.topic_id) ? (
              <StartAssessmentButton
                studentId={studentId}
                topicId={t.topic_id}
                label={latest ? "Assess again" : "Start assessment"}
              />
            ) : (
              <p className="text-xs text-muted">Assessment for this topic is not available yet.</p>
            )}
          </li>
        );
      })}
    </ul>
    {canStart && ready.length > 0 ? (
      <div className="mt-4 space-y-2 border-t border-line pt-3">
        <p className="text-sm font-semibold">Ready to assess in your chapters</p>
        <ul className="divide-y divide-line">
          {ready.map((t) => (
            <li key={t.id} className="space-y-2 py-3 text-sm">
              <div>
                <p className="font-medium">{t.title}</p>
                <p className="text-xs text-muted">{t.chapterTitle}</p>
              </div>
              {cogOpen.get(t.id) ? (
                <Link href={`${base}/cogassess/${cogOpen.get(t.id)}`} className="inline-flex min-h-11 items-center rounded-lg border border-line px-4 text-sm font-semibold text-ink hover:bg-slate-50">
                  Continue cognitive check
                </Link>
              ) : cogReady.has(t.id) ? (
                <StartCognitiveButton studentId={studentId} topicId={t.id} label="Start cognitive check (pilot)" />
              ) : null}
              {open.get(t.id) ? (
                <Link
                  href={`${base}/assess/${open.get(t.id)}`}
                  className="inline-flex min-h-11 items-center rounded-lg bg-accent px-4 text-sm font-semibold text-white hover:bg-indigo-800"
                >
                  Continue assessment
                </Link>
              ) : assessable.has(t.id) ? (
                <StartAssessmentButton studentId={studentId} topicId={t.id} label="Start assessment" />
              ) : null}
            </li>
          ))}
        </ul>
      </div>
    ) : null}
    </>
  );
}
