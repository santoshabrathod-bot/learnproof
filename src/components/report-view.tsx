import Link from "next/link";
import { Card, Notice, PageTitle } from "@/components/ui";
import type { ResultRow } from "@/lib/assessment";
import { DIMENSIONS, bandText, questionWord, rangeText, roundToFive } from "@/lib/report";

function DimensionRow({ label, hint, d }: { label: string; hint: string; d: ResultRow["dimension_scores"][string] }) {
  if (!d?.measured) {
    return (
      <li className="py-3">
        <p className="font-medium">{label}</p>
        <p className="text-sm text-muted">Not measured in this assessment.</p>
      </li>
    );
  }
  const low = d.low ?? 0;
  const high = d.high ?? 0;
  const score = d.score ?? 0;
  return (
    <li className="py-3">
      <div className="flex flex-wrap items-baseline justify-between gap-x-4">
        <p className="font-medium">{label}</p>
        <p className="text-sm text-muted">
          {d.correct} of {questionWord(d.n ?? 0)} right · likely {rangeText(low, high)}
        </p>
      </div>
      <p className="text-xs text-muted">{hint}</p>
      <div
        role="img"
        aria-label={`${label}: likely between ${Math.round(low)} and ${Math.round(high)} out of 100`}
        className="relative mt-2 h-3 rounded-full bg-slate-100"
      >
        <div
          className="absolute top-0 h-3 rounded-full bg-indigo-200"
          style={{ left: `${low}%`, width: `${Math.max(high - low, 1)}%` }}
        />
        <div
          className="absolute top-[-2px] h-[16px] w-1 rounded bg-accent"
          style={{ left: `calc(${score}% - 2px)` }}
        />
      </div>
    </li>
  );
}

export function ReportView({ r, backHref }: { r: ResultRow; backHref: string }) {
  const date = new Date(r.created_at).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });
  const measured = DIMENSIONS.filter((d) => r.dimension_scores[d.key]?.measured).length;
  return (
    <>
      <PageTitle
        title={`${r.topics.title}: diagnostic report`}
        subtitle={`${r.topics.chapters.subjects.name} · ${r.topics.chapters.title} · ${date}`}
      />
      <div className="space-y-4">
        {r.uses_unreviewed ? (
          <Notice tone="info">
            This report used draft questions that a teacher has not reviewed yet. Treat it as a first indication.
          </Notice>
        ) : null}
        <Card title="Where this topic stands">
          <p className="text-2xl font-bold tracking-tight">{bandText(r)}</p>
          <p className="mt-1 text-sm text-muted">
            About {roundToFive(r.overall_score)} out of 100. The evidence supports anything from{" "}
            {rangeText(r.overall_low, r.overall_high)}.
          </p>
          <p className="mt-3 text-sm">
            This is an initial reading from {questionWord(r.items_answered)} across {measured} of 6 skills. It is not a
            final grade, and a second assessment will narrow the range.
          </p>
        </Card>
        <Card title="Six skills">
          <ul className="divide-y divide-line">
            {DIMENSIONS.map((d) => (
              <DimensionRow key={d.key} label={d.label} hint={d.hint} d={r.dimension_scores[d.key]} />
            ))}
          </ul>
          <p className="mt-2 text-xs text-muted">
            The bar shows the range the evidence supports. The dark marker is the best single estimate.
          </p>
        </Card>
        <Card title="Misunderstandings spotted">
          {r.misconceptions.length === 0 ? (
            <p className="text-sm text-muted">
              No common misunderstanding showed up in the wrong answers. That does not rule one out with so few
              questions.
            </p>
          ) : (
            <ul className="divide-y divide-line">
              {r.misconceptions.map((m) => (
                <li key={m.code} className="py-3">
                  <p className="font-medium">{m.title}</p>
                  <p className="text-sm text-muted">{m.description}</p>
                  <p className="mt-1 text-xs text-muted">Seen in {m.times === 1 ? "1 answer" : `${m.times} answers`}</p>
                </li>
              ))}
            </ul>
          )}
        </Card>
        <Card title="What happens next">
          <p className="text-sm text-muted">
            Improvement missions built from these results arrive in the next release. They are not available yet.
          </p>
        </Card>
        <Link href={backHref} className="inline-block text-sm font-medium text-accent underline">
          Back
        </Link>
      </div>
    </>
  );
}
