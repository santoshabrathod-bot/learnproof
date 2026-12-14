import { StartFollowupButton } from "@/components/assessment";
import { Card } from "@/components/ui";
import type { ResultRow } from "@/lib/assessment";
import { gapPriority, parentPoints, reassessmentDates, strategyFor } from "@/lib/report";
import type { ReviewRow } from "@/lib/assessment";

const INTERVALS = [3, 7, 30]; // matches config retention.intervals_days

function title(r: ResultRow, review: ReviewRow | null, code: string, fallback: string) {
  return review?.items.find((i) => i.misconception?.code === code)?.misconception?.suspected ?? fallback;
}

export function ParentSection({ r, review }: { r: ResultRow; review: ReviewRow | null }) {
  const p = parentPoints(
    r.dimension_scores,
    r.misconceptions.map((m) => ({ title: title(r, review, m.code, m.title), times: m.times })),
  );
  return (
    <Card title="What should parents understand?">
      <div className="grid gap-4 sm:grid-cols-2">
        <div>
          <p className="text-sm font-medium text-emerald-800">What looks secure</p>
          {p.secure.length === 0 ? (
            <p className="mt-1 text-sm text-muted">No skill stood out as secure yet. That is normal for a first look.</p>
          ) : (
            <ul className="mt-1 list-disc space-y-1 pl-5 text-sm">{p.secure.map((s) => <li key={s}>{s}</li>)}</ul>
          )}
        </div>
        <div>
          <p className="text-sm font-medium text-amber-800">Where support may help</p>
          {p.support.length === 0 ? (
            <p className="mt-1 text-sm text-muted">Nothing stood out as needing support in these questions.</p>
          ) : (
            <ul className="mt-1 list-disc space-y-1 pl-5 text-sm">{p.support.map((s) => <li key={s}>{s}</li>)}</ul>
          )}
        </div>
      </div>
      <p className="mt-3 rounded-lg bg-slate-50 px-3 py-2 text-sm text-slate-700">{p.caution}</p>
    </Card>
  );
}

export function NextSteps({ r, review, canAct }: { r: ResultRow; review: ReviewRow | null; canAct: boolean }) {
  const dates = reassessmentDates(new Date(r.created_at), INTERVALS);
  const fmt = (d: Date) => d.toLocaleDateString("en-IN", { day: "numeric", month: "short" });
  return (
    <Card title="What happens next?">
      <p className="rounded-lg bg-amber-50 px-3 py-2 text-sm text-amber-900">
        <strong>Provisional plan.</strong> It is based on one short assessment
        {r.uses_unreviewed ? " with draft questions that a teacher has not reviewed" : ""}. No improvement is claimed
        until a new assessment shows it.
      </p>
      {r.misconceptions.length === 0 ? (
        <p className="mt-3 text-sm text-muted">
          No specific pattern was found, so there is no targeted practice to suggest yet. Re-checking after a few days will
          show whether the result holds.
        </p>
      ) : (
        <ol className="mt-3 space-y-3">
          {r.misconceptions.map((m, i) => {
            const s = strategyFor(m.code);
            const pr = gapPriority(m.times);
            return (
              <li key={m.code} className="rounded-lg border border-line p-3 text-sm">
                <p className="font-medium">
                  {i + 1}. {s.name} <span className="font-normal text-muted">· {pr.label}</span>
                </p>
                <p className="mt-1">{s.action}</p>
                <p className="mt-1 text-xs text-muted">
                  Why chosen: {title(r, review, m.code, m.title)}. Suggested time: {s.minutes}.
                </p>
              </li>
            );
          })}
        </ol>
      )}
      {canAct && r.misconceptions.length > 0 && (
        <div className="mt-3 print:hidden">
          <p className="mb-2 text-sm text-muted">
            A short check of 2 to 6 questions on these gaps. It does not change this report or give a score.
          </p>
          <StartFollowupButton resultId={r.id} />
        </div>
      )}
      <p className="mt-3 text-sm">
        <span className="font-medium">Reassessment plan:</span> check again around {dates.map(fmt).join(", ")} with a new
        assessment on this topic.
      </p>
    </Card>
  );
}
