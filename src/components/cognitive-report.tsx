import Link from "next/link";
import { PrintButton } from "@/components/print-button";
import { Card } from "@/components/ui";
import {
  BAND_LABEL,
  BAND_MEANING,
  BAND_STYLE,
  PARAM_ORDER,
  parentLine,
  studentLine,
  REASON_TEXT,
  type CogComparison,
  type CogParameter,
  type CogReport,
} from "@/lib/cognitive";

type Role = "parent" | "student" | "teacher";

function Chip({ className, children }: { className: string; children: React.ReactNode }) {
  return <span className={`inline-flex items-center whitespace-nowrap rounded-full border px-2.5 py-0.5 text-xs font-medium ${className}`}>{children}</span>;
}

function SectionTitle({ n, id, children }: { n: number; id: string; children: React.ReactNode }) {
  return (
    <h2 id={id} className="mb-3 text-base font-semibold">
      <span className="mr-2 text-muted">{n}.</span>
      {children}
    </h2>
  );
}

function BandChip({ p }: { p: CogParameter }) {
  if (p.status !== "scored" || !p.band) return <Chip className="border-slate-300 bg-slate-50 text-slate-600">Insufficient data</Chip>;
  return <Chip className={BAND_STYLE[p.band].chip}>{BAND_LABEL[p.band]}</Chip>;
}

const fmt = (n: number | null | undefined, d = 0) => (n === null || n === undefined ? "–" : n.toFixed(d));

// Six-axis radar. Scored axes join into a shape; axes without enough evidence are drawn dashed and left out of the shape.
function Radar({ params }: { params: CogParameter[] }) {
  const cx = 150, cy = 140, R = 90;
  const pt = (i: number, f: number) => {
    const a = -Math.PI / 2 + (i * Math.PI * 2) / 6;
    return [cx + Math.cos(a) * R * f, cy + Math.sin(a) * R * f] as const;
  };
  const scored = params.map((p, i) => ({ p, i })).filter(({ p }) => p.status === "scored" && p.final !== null);
  const shape = scored.map(({ p, i }) => pt(i, (p.final ?? 0) / 100).join(",")).join(" ");
  const summary = params.map((p) => `${p.short_name}: ${p.status === "scored" ? `${fmt(p.final)} out of 100` : "not enough data"}`).join(". ");
  return (
    <svg viewBox="0 0 300 290" role="img" aria-label={`Cognitive performance signature. ${summary}`} className="mx-auto h-auto w-full max-w-sm">
      {[0.25, 0.5, 0.75, 1].map((f) => (
        <polygon key={f} points={params.map((_, i) => pt(i, f).join(",")).join(" ")} fill="none" stroke="#e2e8f0" strokeWidth="1" />
      ))}
      {params.map((p, i) => {
        const [x, y] = pt(i, 1);
        const ok = p.status === "scored";
        return <line key={p.code} x1={cx} y1={cy} x2={x} y2={y} stroke={ok ? "#cbd5e1" : "#94a3b8"} strokeWidth="1" strokeDasharray={ok ? undefined : "4 4"} />;
      })}
      {scored.length >= 3 ? <polygon points={shape} fill="rgba(79,70,229,0.15)" stroke="#4f46e5" strokeWidth="2" /> : null}
      {scored.map(({ p, i }) => {
        const [x, y] = pt(i, (p.final ?? 0) / 100);
        return <circle key={p.code} cx={x} cy={y} r="4" fill={p.band ? BAND_STYLE[p.band].dot : "#4f46e5"} stroke="#fff" strokeWidth="1.5" />;
      })}
      {params.map((p, i) => {
        const [x, y] = pt(i, 1.2);
        return (
          <text key={p.code} x={x} y={y} textAnchor="middle" dominantBaseline="middle" fontSize="10.5" fill="#334155">
            {p.code} {p.short_name}
          </text>
        );
      })}
    </svg>
  );
}

function IndexCard({ title, idx, note }: { title: string; idx: { status: string; value: number | null; missing: string[] } | undefined; note: string }) {
  const ok = idx?.status === "available" && idx.value !== null;
  return (
    <div className="rounded-lg border border-line p-4">
      <p className="text-sm font-medium">{title}</p>
      <p className="mt-1 text-3xl font-bold tabular-nums">{ok ? fmt(idx!.value, 0) : "Not available"}</p>
      <p className="mt-1 text-xs text-muted">{ok ? note : `Needs enough questions on ${idx?.missing.join(", ") || "all its parameters"} first.`}</p>
    </div>
  );
}

const CHANGE_STYLE = {
  improved: "text-emerald-700",
  steady: "text-slate-700",
  declined: "text-rose-700",
  not_comparable: "text-slate-500",
  not_measured_both_times: "text-slate-500",
} as const;
const CHANGE_WORD = {
  improved: "Improved",
  steady: "About the same",
  declined: "Lower",
  not_comparable: "Not compared",
  not_measured_both_times: "Not measured both times",
} as const;

// Progress is shown only between checks that are fairly comparable; otherwise the reason is given and no change is claimed.
function Progress({ c, params }: { c: CogComparison; params: CogParameter[] }) {
  const since = new Date(c.baseline_date).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });
  return (
    <div className="mt-4 rounded-lg border border-line p-4">
      <h3 className="text-sm font-semibold">Progress since {since} ({c.days_between} days ago)</h3>
      {c.comparable ? null : (
        <p className="mt-1 text-sm text-slate-700">
          We cannot compare these two checks fairly: {c.reasons.map((r) => REASON_TEXT[r] ?? r).join("; ")}. No change is claimed.
        </p>
      )}
      <ul className="mt-2 grid gap-x-8 gap-y-1 text-sm sm:grid-cols-2">
        {params.map((p) => {
          const ch = c.changes[p.code];
          if (!ch) return null;
          return (
            <li key={p.code} className="flex items-baseline justify-between gap-2">
              <span>{p.short_name}</span>
              <span className={`tabular-nums ${CHANGE_STYLE[ch.status]}`}>
                {CHANGE_WORD[ch.status]}
                {c.comparable && ch.change !== null ? ` (${ch.change > 0 ? "+" : ""}${Math.round(ch.change)})` : ""}
              </span>
            </li>
          );
        })}
      </ul>
      <p className="mt-2 text-xs text-muted">A change counts only at 10 points or more, and only between checks that used different questions on a similar mix of skills.</p>
    </div>
  );
}

export function CognitiveReport({
  report,
  role,
  crumbs,
  backHref,
  sample = false,
  comparison = null,
}: {
  report: CogReport;
  role: Role;
  crumbs: { href: string; label: string }[];
  backHref: string;
  sample?: boolean;
  comparison?: CogComparison | null;
}) {
  const { identity: id, parameters: params, indices, findings, items, plan } = report;
  const date = new Date(id.taken_on).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });
  const scoredCount = params.filter((p) => p.status === "scored").length;
  const totalMarks = items.reduce((s, i) => s + i.max_marks, 0);
  const gotMarks = items.reduce((s, i) => s + i.marks, 0);
  const lowAdj = params.find((p) => p.adjusted !== null && p.adjusted !== undefined);
  const strengths = params.filter((p) => p.status === "scored" && (p.final ?? 0) >= 75);
  const focus = params.filter((p) => p.status === "scored" && (p.final ?? 0) < 50).sort((a, b) => (a.final ?? 0) - (b.final ?? 0));
  const first = id.student_name.split(" ")[0];

  return (
    <div className="space-y-5">
      <nav aria-label="Breadcrumb" className="text-xs text-muted print:hidden">
        <ol className="flex flex-wrap items-center gap-1">
          {crumbs.map((c) => (
            <li key={c.label} className="flex items-center gap-1">
              <Link href={c.href} className="hover:text-accent hover:underline">{c.label}</Link>
              <span aria-hidden="true">›</span>
            </li>
          ))}
          <li aria-current="page" className="font-medium text-slate-700">Cognitive diagnostic report</li>
        </ol>
      </nav>

      {sample ? (
        <p role="note" className="rounded-lg border border-amber-200 bg-amber-50 px-4 py-2 text-sm text-amber-900">
          Sample only. This is the blueprint&apos;s Class 10 Electricity test with invented marks, scored by the real engine. It is not a real student.
        </p>
      ) : null}

      {/* 1. Identity */}
      <header className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <p className="text-xs font-medium text-muted"><span className="mr-1">1.</span>Student and test</p>
          <h1 className="text-2xl font-bold tracking-tight">{id.topic}</h1>
          <p className="mt-1 text-sm text-muted">
            {id.student_name} · Class {id.class_level} · {id.subject} · {date}
          </p>
          <p className="mt-1 text-xs text-muted">Scoring {id.scoring_version} · marks {fmt(gotMarks, 0)} of {fmt(totalMarks, 0)}</p>
        </div>
        <PrintButton />
      </header>

      {/* 2. Summary */}
      <Card>
        <SectionTitle n={2} id="summary">Summary</SectionTitle>
        <div className="grid gap-3 sm:grid-cols-2">
          <IndexCard title="Foundation Index" idx={indices.foundation} note="Recall and concept clarity, out of 100." />
          <IndexCard title="CBSE Competency Index" idx={indices.competency} note="Reasoning, application, comprehension and independent solving, out of 100." />
        </div>
        {comparison ? <Progress c={comparison} params={params} /> : null}
        <p className="mt-3 text-sm text-muted">
          Evidence: {scoredCount} of 6 parameters have enough questions to be scored. There is no single overall score, because the two indices answer different questions.
        </p>
      </Card>

      {/* 3. Six parameters */}
      <Card>
        <SectionTitle n={3} id="parameters">The six parameters</SectionTitle>
        <ul className="space-y-4">
          {params.map((p) => (
            <li key={p.code} className="rounded-lg border border-line p-4">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <p className="font-medium">
                  <span className="mr-2 text-muted">{p.code}</span>
                  {p.name}
                </p>
                <div className="flex items-center gap-2">
                  <span className="text-xl font-bold tabular-nums">{p.status === "scored" ? fmt(p.final) : "–"}</span>
                  <BandChip p={p} />
                </div>
              </div>
              <div className="mt-2 h-2 overflow-hidden rounded-full bg-slate-100" aria-hidden="true">
                {p.status === "scored" && p.band ? <div className={`h-full ${BAND_STYLE[p.band].bar}`} style={{ width: `${Math.max(2, p.final ?? 0)}%` }} /> : null}
              </div>
              <p className="mt-2 text-sm">{role === "student" ? studentLine(p) : parentLine(p, id.student_name)}</p>
              <p className="mt-1 text-xs text-muted">
                {p.status === "scored" && p.band ? `${BAND_MEANING[p.band]} ` : "Insufficient Data: add 1 or 2 questions on this parameter. "}
                Evidence: {fmt(p.exposure, 1)} marks from {p.contributions?.length ?? 0} questions.
                {p.adjusted !== null && p.adjusted !== undefined ? ` Raw ${fmt(p.raw, 0)}, adjusted to ${fmt(p.adjusted, 0)} because guided work scored much higher than unguided work.` : ""}
              </p>
            </li>
          ))}
        </ul>
      </Card>

      {/* 4. Signature */}
      <Card>
        <SectionTitle n={4} id="signature">Cognitive performance signature</SectionTitle>
        <Radar params={params} />
        <p className="mt-2 text-center text-xs text-muted">A dashed axis means there were not enough questions to score it.</p>
        {report.independence.gap !== null ? (
          <p className="mt-2 text-sm">
            Guided questions averaged {fmt(report.independence.scaffolded_avg)}% and unguided ones {fmt(report.independence.unscaffolded_avg)}%.{" "}
            {lowAdj ? "This gap lowered the Independent Problem Solving score." : "The gap is small enough to leave the score as it is."}
          </p>
        ) : null}
      </Card>

      {/* 5. Insights */}
      <Card>
        <SectionTitle n={5} id="insights">Diagnostic insights</SectionTitle>
        {findings.length === 0 ? (
          <p className="text-sm text-muted">No pattern stood out in these results.</p>
        ) : (
          <ul className="space-y-3">
            {findings.map((f) => (
              <li key={f.rule_code} className="rounded-lg border border-line p-4">
                <p className="font-medium">{f.name}</p>
                <p className="mt-1 text-sm">{f.meaning}</p>
                <p className="mt-1 text-xs text-muted">
                  Rule {f.rule_code} (version {f.rule_version}), based on {Object.entries(f.inputs).map(([k, v]) => `${k} ${fmt(v)}`).join(", ")}.
                </p>
              </li>
            ))}
          </ul>
        )}
      </Card>

      {/* 6. Question architecture */}
      <Card>
        <SectionTitle n={6} id="architecture">How the questions were built</SectionTitle>
        <div className="overflow-x-auto">
          <table className="w-full min-w-[34rem] text-left text-sm">
            <caption className="sr-only">Each question with its type, marks and the parameters it measured</caption>
            <thead className="text-xs text-muted">
              <tr>
                <th className="py-1 pr-3">Q</th>
                <th className="py-1 pr-3">Type</th>
                <th className="py-1 pr-3">Measures</th>
                <th className="py-1 pr-3 text-right">Marks</th>
              </tr>
            </thead>
            <tbody>
              {items.map((i) => (
                <tr key={i.position} className="border-t border-line">
                  <td className="py-1.5 pr-3">{i.position}</td>
                  <td className="py-1.5 pr-3">{i.archetype_name ?? "–"}{i.scaffold_role ? ` (${i.scaffold_role})` : ""}</td>
                  <td className="py-1.5 pr-3">
                    {PARAM_ORDER.map((c, k) => (i.vector[k] > 0 ? `${c} ${Math.round(i.vector[k] * 100)}%` : null)).filter(Boolean).join(", ")}
                  </td>
                  <td className="py-1.5 pr-3 text-right tabular-nums">{fmt(i.marks, 1)} / {fmt(i.max_marks, 0)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </Card>

      {/* 7. Question review */}
      <Card>
        <SectionTitle n={7} id="review">Question review</SectionTitle>
        <ol className="space-y-3">
          {items.map((i) => (
            <li key={i.position}>
              <details className="rounded-lg border border-line p-3">
                <summary className="cursor-pointer text-sm font-medium">
                  Question {i.position}: {fmt(i.marks, 1)} of {fmt(i.max_marks, 0)} marks
                </summary>
                <p className="mt-2 text-sm">{i.prompt}</p>
                {i.expected_solution ? <p className="mt-2 text-sm"><span className="font-medium">Expected answer: </span>{i.expected_solution}</p> : null}
              </details>
            </li>
          ))}
        </ol>
      </Card>

      {/* 8. Parent interpretation */}
      <Card>
        <SectionTitle n={8} id="interpretation">{role === "student" ? "What this means for you" : "What this means for your child"}</SectionTitle>
        <div className="space-y-2 text-sm">
          {role === "student" ? (
            <>
              {strengths.length > 0 ? <p>Strong: {strengths.map((p) => p.short_name).join(", ")}.</p> : null}
              {focus.length > 0 ? <p>To work on first: {focus.map((p) => p.short_name).join(", ")}.</p> : null}
              {focus.slice(0, 2).map((p) => <p key={p.code}>{studentLine(p)}</p>)}
            </>
          ) : (
            <>
              {strengths.length > 0 ? <p>{first} is doing well in {strengths.map((p) => p.short_name.toLowerCase()).join(" and ")}.</p> : <p>{first} has no parameter at the Mastered level yet, which is normal at this stage.</p>}
              {focus.length > 0 ? <p>The main area to work on is {focus.map((p) => p.short_name.toLowerCase()).join(" and ")}.</p> : <p>No parameter needs urgent attention right now.</p>}
              {findings.map((f) => <p key={f.rule_code}>{f.meaning}</p>)}
              {focus.slice(0, 2).map((p) => <p key={p.code}>{parentLine(p, id.student_name)}</p>)}
            </>
          )}
          <p className="text-xs text-muted">These are bands of current skill, not marks or grades, and they change with practice.</p>
        </div>
      </Card>

      {/* 9. Improvement plan */}
      <Card>
        <SectionTitle n={9} id="plan">Improvement plan</SectionTitle>
        {plan.length === 0 ? (
          <p className="text-sm text-muted">No parameter is below the practice line, so no extra practice is suggested.</p>
        ) : (
          <ul className="space-y-3">
            {plan.map((a) => {
              const p = params.find((x) => x.code === a.parameter_code);
              return (
                <li key={a.id} className="rounded-lg border border-line p-4">
                  <p className="font-medium">{a.title} <span className="text-sm font-normal text-muted">for {p?.short_name ?? a.parameter_code}</span></p>
                  <p className="mt-1 text-sm">{a.instructions}</p>
                  <dl className="mt-2 grid gap-x-4 gap-y-1 text-sm sm:grid-cols-2">
                    <div><dt className="inline text-muted">Why: </dt><dd className="inline">{a.reason === "below_trigger" ? `${p?.short_name} scored ${fmt(a.baseline_score)}, below 50` : `Suggested by the pattern found in section 5`}</dd></div>
                    <div><dt className="inline text-muted">How long: </dt><dd className="inline">{a.duration_days} days, {a.frequency.charAt(0).toLowerCase() + a.frequency.slice(1)}</dd></div>
                    <div><dt className="inline text-muted">Success looks like: </dt><dd className="inline">{p?.short_name} up by at least {a.success_criterion.min_gain} points on a comparable check</dd></div>
                    <div><dt className="inline text-muted">Check again: </dt><dd className="inline">{new Date(a.reassess_on).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" })}</dd></div>
                  </dl>
                  <p className="mt-2 text-sm text-slate-700">{role === "student" ? a.student_text : a.parent_text}</p>
                </li>
              );
            })}
          </ul>
        )}
        <p className="mt-3 text-xs text-muted">
          Doing the activities is not counted as improvement. Progress is shown only when a later check finds a real gain. Durations and targets are draft values pending expert review.
        </p>
      </Card>

      <Link href={backHref} className="inline-block text-sm font-medium text-accent underline print:hidden">Back</Link>
    </div>
  );
}
