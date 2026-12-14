import Link from "next/link";
import { InfoTip } from "@/components/info-tip";
import { PrintButton } from "@/components/print-button";
import { Card } from "@/components/ui";
import { NextSteps, ParentSection } from "@/components/guidance-sections";
import { ReviewSection, type ReportRole } from "@/components/review-section";
import type { FeedbackRow, ResultRow, ReviewRow } from "@/lib/assessment";
import {
  DIMENSIONS,
  compareResults,
  gapChanges,
  skillChanges,
  EVIDENCE_LABEL,
  SIGNAL_LABEL,
  bandText,
  friendlyBandText,
  gapEvidence,
  gapPriority,
  overallEvidence,
  questionWord,
  roundToFive,
  skillEvidence,
  skillSignal,
  type EvidenceLevel,
} from "@/lib/report";

const EVIDENCE_STYLE: Record<EvidenceLevel, string> = {
  limited: "bg-amber-50 text-amber-800 border-amber-200",
  moderate: "bg-sky-50 text-sky-800 border-sky-200",
  strong: "bg-emerald-50 text-emerald-800 border-emerald-200",
};

const SIGNAL_STYLE = {
  secure: "text-emerald-700",
  mixed: "text-amber-700",
  support: "text-rose-700",
} as const;

const PRIORITY_STYLE = {
  high: "bg-rose-50 text-rose-800 border-rose-200",
  medium: "bg-amber-50 text-amber-800 border-amber-200",
  watch: "bg-slate-50 text-slate-700 border-slate-200",
} as const;

function Chip({ className, children }: { className: string; children: React.ReactNode }) {
  return (
    <span
      className={`inline-flex items-center whitespace-nowrap rounded-full border px-2.5 py-0.5 text-xs font-medium ${className}`}
    >
      {children}
    </span>
  );
}

function EvidenceMeter({ level }: { level: EvidenceLevel }) {
  const steps: EvidenceLevel[] = ["limited", "moderate", "strong"];
  const at = steps.indexOf(level);
  return (
    <div>
      <div
        role="img"
        aria-label={`Evidence confidence: ${EVIDENCE_LABEL[level]}`}
        className="flex gap-1"
      >
        {steps.map((s, i) => (
          <span key={s} className={`h-2 flex-1 rounded-full ${i <= at ? "bg-accent" : "bg-slate-200"}`} />
        ))}
      </div>
      <div className="mt-1 flex justify-between text-[11px] text-muted" aria-hidden="true">
        <span>Limited</span>
        <span>Moderate</span>
        <span>More evidence</span>
      </div>
    </div>
  );
}

function SkillRow({ label, hint, tip, d }: { label: string; hint: string; tip: string; d: ResultRow["dimension_scores"][string] }) {
  const name = (
    <div>
      <p className="flex items-center gap-1.5 font-medium">
        {label}
        <InfoTip label={label}>{tip}</InfoTip>
      </p>
      <p className="text-xs text-muted">{hint}</p>
    </div>
  );
  if (!d?.measured) {
    return (
      <li className="py-3">
        {name}
        <p className="mt-1 text-sm text-muted">Not measured in this assessment.</p>
      </li>
    );
  }
  const n = d.n ?? 0;
  const correct = d.correct ?? 0;
  const evidence = skillEvidence(n);
  const signal = skillSignal(correct, n);
  return (
    <li className="py-3">
      <div className="flex flex-wrap items-start justify-between gap-2">
        {name}
        <Chip className={EVIDENCE_STYLE[evidence]}>{EVIDENCE_LABEL[evidence]}</Chip>
      </div>
      <div className="mt-2 flex items-center gap-3">
        <div
          role="img"
          aria-label={`${correct} of ${questionWord(n)} correct`}
          className="flex flex-1 gap-1"
        >
          {Array.from({ length: n }, (_, i) => (
            <span
              key={i}
              className={`h-2.5 flex-1 rounded-full ${i < correct ? "bg-accent" : "bg-slate-200"}`}
            />
          ))}
        </div>
        <p className="whitespace-nowrap text-sm text-muted">
          {correct} / {n} correct
        </p>
      </div>
      <p className={`mt-1 text-xs font-medium ${SIGNAL_STYLE[signal]}`}>
        Early signal: {SIGNAL_LABEL[signal]}
        {evidence === "limited" ? " (based on very few questions)" : ""}
      </p>
    </li>
  );
}

const VERDICT_STYLE = {
  improved: "border-emerald-200 bg-emerald-50 text-emerald-900",
  lower: "border-amber-200 bg-amber-50 text-amber-900",
  unclear: "border-slate-200 bg-slate-50 text-slate-800",
} as const;

function Progress({ prev, cur }: { prev: ResultRow; cur: ResultRow }) {
  const c = compareResults(prev, cur);
  const skills = skillChanges(prev.dimension_scores, cur.dimension_scores);
  const gaps = gapChanges(prev.misconceptions, cur.misconceptions);
  return (
    <Card title="Progress since the last assessment">
      <div className={`rounded-lg border px-3 py-2 ${VERDICT_STYLE[c.verdict]}`}>
        <p className="font-semibold">{c.headline}</p>
        <p className="mt-1 text-sm">{c.detail}</p>
      </div>
      <dl className="mt-3 grid gap-3 text-sm sm:grid-cols-2">
        <div>
          <dt className="text-xs text-muted">Last time ({c.days} {c.days === 1 ? "day" : "days"} earlier)</dt>
          <dd className="font-medium">Range {Math.round(prev.overall_low)} – {Math.round(prev.overall_high)}</dd>
        </div>
        <div>
          <dt className="text-xs text-muted">This time</dt>
          <dd className="font-medium">Range {Math.round(cur.overall_low)} – {Math.round(cur.overall_high)}</dd>
        </div>
      </dl>
      {skills.length > 0 && (
        <div className="mt-3">
          <p className="text-sm font-medium">Correct answers by skill</p>
          <ul className="mt-1 divide-y divide-line text-sm">
            {skills.map((k) => (
              <li key={k.key} className="flex justify-between py-1.5">
                <span>{k.label}</span>
                <span className="text-muted">{k.before} → {k.after}</span>
              </li>
            ))}
          </ul>
        </div>
      )}
      {gaps.length > 0 && (
        <div className="mt-3">
          <p className="text-sm font-medium">Suspected gaps</p>
          <ul className="mt-1 divide-y divide-line text-sm">
            {gaps.map((g) => (
              <li key={g.code} className="flex flex-wrap justify-between gap-2 py-1.5">
                <span>{g.title}</span>
                <span className="text-muted">
                  {g.before} → {g.after} {g.after === 0 ? "(not seen this time)" : g.before === 0 ? "(new)" : ""}
                </span>
              </li>
            ))}
          </ul>
        </div>
      )}
      <p className="mt-3 text-xs text-muted">
        Different questions were used where possible, so the two results are comparable but not identical in difficulty.
        Counts are the number of answers that showed each pattern.
      </p>
    </Card>
  );
}

export function ReportView({
  r,
  review,
  feedback,
  aiOn,
  previous,
  role,
  backHref,
  crumbs,
}: {
  r: ResultRow;
  review: ReviewRow | null;
  feedback: FeedbackRow | null;
  aiOn: boolean;
  previous: ResultRow | null;
  role: ReportRole;
  backHref: string;
  crumbs: { href: string; label: string }[];
}) {
  const date = new Date(r.created_at).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });
  const measured = DIMENSIONS.filter((d) => r.dimension_scores[d.key]?.measured).length;
  const evidence = overallEvidence(r.overall_low, r.overall_high, r.items_answered);
  const insufficient = r.evidence === "insufficient";
  const level = r.topics.chapters.classes.level;
  return (
    <div className="space-y-5">
      <nav aria-label="Breadcrumb" className="text-xs text-muted print:hidden">
        <ol className="flex flex-wrap items-center gap-1">
          {crumbs.map((c) => (
            <li key={c.label} className="flex items-center gap-1">
              <Link href={c.href} className="hover:text-accent hover:underline">
                {c.label}
              </Link>
              <span aria-hidden="true">›</span>
            </li>
          ))}
          <li aria-current="page" className="font-medium text-slate-700">
            Diagnostic report
          </li>
        </ol>
      </nav>

      <header className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h1 className="text-2xl font-bold tracking-tight">{r.topics.title}</h1>
          <p className="mt-1 text-sm text-muted">
            {r.students ? `${r.students.full_name} · ` : ""}Class {level} · {r.topics.chapters.subjects.name} ·{" "}
            {r.topics.chapters.title} · {date}
          </p>
        </div>
        <div className="flex flex-col items-start gap-2 sm:items-end">
          <Chip
            className={
              r.uses_unreviewed
                ? "border-amber-200 bg-amber-50 text-amber-800"
                : "border-emerald-200 bg-emerald-50 text-emerald-800"
            }
          >
            {r.attempt_no > 1 ? `Assessment ${r.attempt_no}` : "Initial assessment"} · {r.uses_unreviewed ? "Teacher review pending" : "Questions teacher reviewed"}
          </Chip>
          <PrintButton />
        </div>
      </header>

      <Card>
        <div className="grid gap-5 md:grid-cols-[1.4fr_1fr_1fr] md:items-center">
          <div>
            <p className="text-sm font-medium text-muted">Early indication</p>
            <p className="mt-1 text-2xl font-bold leading-tight tracking-tight">{friendlyBandText(r)}</p>
            <p className="mt-1 text-xs text-muted">Band: {bandText(r)}</p>
          </div>
          <div>
            {insufficient ? (
              <p className="text-sm text-muted">Too few questions for a single number. See the range.</p>
            ) : (
              <>
                <p className="text-5xl font-bold tracking-tight text-accent">
                  {roundToFive(r.overall_score)}
                  <span className="text-xl font-semibold text-muted"> / 100</span>
                </p>
                <p className="mt-1 text-sm text-muted">Estimated demonstrated competency</p>
              </>
            )}
            <p className="mt-2 inline-flex items-center gap-1.5 rounded-lg bg-accent-soft px-3 py-1.5 text-sm font-medium text-indigo-900">
              <span className="whitespace-nowrap">Evidence-supported range: {Math.round(r.overall_low)} – {Math.round(r.overall_high)}</span>
              <InfoTip label="the evidence-supported range">
                With only {questionWord(r.items_answered)}, the true level could sit anywhere in this range. A
                second assessment narrows it.
              </InfoTip>
            </p>
          </div>
          <div>
            <p className="mb-2 flex items-center gap-1.5 text-sm font-medium">
              Evidence confidence
              <InfoTip label="evidence confidence">
                How firmly this assessment supports its own result. It depends on how many questions were asked and
                how wide the range is.
              </InfoTip>
            </p>
            <EvidenceMeter level={evidence} />
          </div>
        </div>
        <p className="mt-4 rounded-lg bg-slate-50 px-3 py-2 text-sm text-slate-700">
          This is an initial reading from {questionWord(r.items_answered)} across {measured} of 6 skills. It is{" "}
          <strong>not a final academic grade</strong>.
          {r.uses_unreviewed
            ? " It used draft questions that a teacher has not reviewed yet, so treat it as a first indication."
            : ""}
        </p>
      </Card>

      {previous && <Progress prev={previous} cur={r} />}

      <div className="grid gap-5 lg:grid-cols-2">
        <Card title="What the assessment tells us">
          <p className="mb-1 text-sm text-muted">How the child did across the six skills.</p>
          <ul className="divide-y divide-line">
            {DIMENSIONS.map((d) => (
              <SkillRow key={d.key} label={d.label} hint={d.hint} tip={d.tip} d={r.dimension_scores[d.key]} />
            ))}
          </ul>
          <p className="mt-2 text-xs text-muted">
            Filled bars show correct answers. With so few questions per skill, treat each as an early signal only.
          </p>
        </Card>

        <Card title="Learning gaps identified">
          <p className="mb-1 text-sm text-muted">
            Possible patterns behind the wrong answers. These are suspected, not confirmed.
          </p>
          {r.misconceptions.length === 0 ? (
            <p className="py-3 text-sm text-muted">
              No common pattern showed up in the wrong answers. That does not rule one out with so few questions.
            </p>
          ) : (
            <ol className="divide-y divide-line">
              {r.misconceptions.map((m, i) => {
                const p = gapPriority(m.times);
                return (
                  <li key={m.code} className="py-3">
                    <div className="flex flex-wrap items-start justify-between gap-2">
                      <p className="font-medium">
                        <span className="mr-2 inline-flex h-6 w-6 items-center justify-center rounded-full bg-accent-soft text-xs font-semibold text-accent">
                          {i + 1}
                        </span>
                        {review?.items.find((i) => i.misconception?.code === m.code)?.misconception?.suspected ?? m.title}
                      </p>
                      <Chip className={PRIORITY_STYLE[p.level]}>{p.label}</Chip>
                    </div>
                    <p className="mt-1 text-sm text-muted">{m.description}</p>
                    <p className="mt-1 text-xs text-muted">
                      {gapEvidence(m.times)} · seen in {m.times === 1 ? "1 answer" : `${m.times} answers`}
                    </p>
                    <details className="mt-2 text-sm">
                      <summary className="cursor-pointer font-medium text-accent">Why we identified this</summary>
                      <ul className="mt-1 list-disc space-y-1 pl-5 text-muted">
                        {(review?.items.filter((i) => i.misconception?.code === m.code) ?? []).map((i) => (
                          <li key={i.question_id}>Question {i.n}: {i.evidence}</li>
                        ))}
                        {!review && <li>The detailed evidence is not available for this report.</li>}
                      </ul>
                    </details>
                  </li>
                );
              })}
            </ol>
          )}
        </Card>
      </div>

      <ReviewSection review={review} role={role} feedback={feedback} aiOn={aiOn} />

      {role !== "student" && <ParentSection r={r} review={review} />}

      <NextSteps r={r} review={review} canAct={role !== "teacher"} />

      <Link href={backHref} className="inline-block text-sm font-medium text-accent underline print:hidden">
        Back to overview
      </Link>
    </div>
  );
}
