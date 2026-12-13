import Link from "next/link";
import { StartAssessmentButton } from "@/components/assessment";
import type { ResultRow } from "@/lib/assessment";
import { bandText } from "@/lib/report";
import type { RegisteredTopic } from "@/lib/curriculum";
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
}: {
  topics: RegisteredTopic[];
  assessable: Set<string>;
  open: Map<string, string>;
  results: ResultRow[];
  studentId: string;
  base: string;
  canStart: boolean;
}) {
  return (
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
  );
}
