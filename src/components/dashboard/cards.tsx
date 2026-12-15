import Link from "next/link";
import type { ReactNode } from "react";
import { BAND_LABEL, BAND_STYLE, type BandCode } from "@/lib/cognitive";
import { SKILL_NAME, bandOf, type Insight } from "@/lib/insight";
import type { DashboardData } from "@/lib/dashboard-data";

export function DCard({ id, title, sub, children, className = "" }: { id?: string; title: string; sub?: string; children: ReactNode; className?: string }) {
  return (
    <section id={id} className={`scroll-mt-4 rounded-2xl border border-line bg-white p-5 shadow-sm ${className}`}>
      <h2 className="text-lg font-bold tracking-tight">{title}</h2>
      {sub ? <p className="mb-3 text-sm text-muted">{sub}</p> : <div className="mb-3" />}
      {children}
    </section>
  );
}

export function Header({ name, classLevel, streak, parent = false }: { name: string; classLevel: number; streak: number; parent?: boolean }) {
  return (
    <header className="mb-5 flex flex-wrap items-center gap-4 rounded-2xl border border-line bg-gradient-to-r from-[#e9e4ff] via-[#f5f2ff] to-[#e6ecff] p-5">
      <div aria-hidden="true" className="grid h-16 w-16 shrink-0 place-items-center rounded-full border-4 border-white bg-gradient-to-br from-violet-700 to-indigo-600 text-2xl font-extrabold text-white shadow">{name.charAt(0).toUpperCase()}</div>
      <div className="min-w-48 flex-1">
        <h1 className="text-2xl font-extrabold tracking-tight md:text-3xl">{parent ? name : `Hi ${name.split(" ")[0]}!`}</h1>
        <p className="text-sm text-muted">Class {classLevel} · CBSE</p>
        <p className="text-sm text-muted">{parent ? "Parent view" : "Build stronger thinking skills, one workout at a time."}</p>
      </div>
      {streak > 0 ? (
        <div className="rounded-2xl border border-line bg-white px-4 py-2 text-sm">
          <b className="block text-base">{streak} day streak</b>
          <span className="text-xs text-muted">Days with finished practice</span>
        </div>
      ) : null}
    </header>
  );
}

function Gauge({ value, color }: { value: number; color: string }) {
  return (
    <svg viewBox="0 0 200 110" width="200" aria-hidden="true" className="mx-auto block">
      <path d="M20 100a80 80 0 0160 -77a80 80 0 01100 77" fill="none" stroke="#ece9fb" strokeWidth="16" strokeLinecap="round" pathLength="100" />
      <path d="M20 100a80 80 0 0160 -77a80 80 0 01100 77" fill="none" stroke={color} strokeWidth="16" strokeLinecap="round" pathLength="100" strokeDasharray={`${value} 100`} />
    </svg>
  );
}

export function Performance({ data, hasStart }: { data: DashboardData; hasStart: boolean }) {
  const comp = data.latest?.indices.competency;
  if (!data.latest || !comp || comp.status !== "available" || comp.value === null) {
    return (
      <div className="rounded-xl border-2 border-dashed border-indigo-200 p-4 text-center text-sm text-muted">
        <b className="block text-foreground">Not enough evidence yet</b>
        {data.latest
          ? "A headline score needs evidence on the reasoning, application, comprehension and independent-solving skills. We never show a score without it."
          : hasStart
            ? "Your performance appears after your first cognitive check. Start one from My Topics."
            : "Your performance appears after your first cognitive check."}
      </div>
    );
  }
  const v = Math.round(comp.value);
  const band = bandOf(v);
  const bc: BandCode = band;
  const weakest = [...data.skills].filter((s) => s.score !== null).sort((a, b) => (a.score as number) - (b.score as number)).slice(0, 2);
  const changes = Object.values(data.comparison?.comparable ? data.comparison.changes : {}).filter((c) => c.change !== null);
  return (
    <>
      <div className="relative mx-auto w-[200px]">
        <Gauge value={v} color={BAND_STYLE[bc].dot} />
        <div className="absolute inset-x-0 bottom-1 text-center">
          <b className="block text-4xl leading-none tracking-tight">{v}</b>
          <span className={`mt-1 inline-block rounded-full border px-3 py-0.5 text-xs font-semibold ${BAND_STYLE[bc].chip}`}>{BAND_LABEL[bc]}</span>
        </div>
      </div>
      <p className="mt-3 text-center text-sm text-muted">
        {data.comparison?.comparable
          ? `Compared with your check on ${data.comparison.baseline_date}, using equivalent questions.${changes.length ? "" : ""}`
          : "No earlier check with equivalent questions to compare with yet."}
      </p>
      {weakest.length ? (
        <div className="mt-3 rounded-xl bg-[#f4f2ff] p-3 text-sm">
          <span className="text-xs text-muted">Current focus</span>
          <b className="block">{weakest.map((s) => s.name).join(" and ")}</b>
        </div>
      ) : null}
      <p className="mt-3 text-xs text-muted">The headline is the CBSE Competency Index. It is not an average of the six skills.</p>
    </>
  );
}

function InsightBlock({ t, lines }: { t: string; lines: string[] }) {
  if (!lines.length) return null;
  return (
    <div className="rounded-xl bg-[#f4f2ff] p-3">
      <b className="mb-1 block text-xs font-bold uppercase tracking-wide text-violet-700">{t}</b>
      {lines.map((l) => (<p key={l} className="text-sm">{l}</p>))}
    </div>
  );
}

export function InsightCard({ insight }: { insight: Insight | null }) {
  if (!insight) return <p className="rounded-xl border-2 border-dashed border-indigo-200 p-4 text-center text-sm text-muted">Your insight appears once there is enough evidence to be fair.</p>;
  return (
    <div className="space-y-2.5">
      <InsightBlock t="Doing well" lines={insight.doing} />
      <InsightBlock t="Needs practice" lines={insight.needs} />
      <InsightBlock t="Why it matters" lines={insight.why ? [insight.why] : []} />
      <InsightBlock t="Since your first check" lines={insight.changes} />
      <InsightBlock t="Next" lines={insight.next} />
      <p className="text-xs text-muted">Built from your results with fixed rules. It never marks or scores your work.</p>
    </div>
  );
}

export function Journey({ points, comparable, reasons }: { points: DashboardData["journey"]; comparable: boolean; reasons: string[] }) {
  const pts = points.filter((p) => p.competency !== null);
  if (pts.length === 0) return <p className="rounded-xl border-2 border-dashed border-indigo-200 p-4 text-center text-sm text-muted">No checks to chart yet.</p>;
  const W = 420, H = 210;
  const x = (i: number) => (pts.length === 1 ? W / 2 : 50 + (i * (W - 100)) / (pts.length - 1));
  const y = (v: number) => 170 - ((v - 20) * 140) / 80;
  return (
    <>
      <svg viewBox={`0 0 ${W} ${H}`} className="w-full" role="img" aria-label={`CBSE Competency Index over ${pts.length} checks: ${pts.map((p) => `${p.date} ${p.competency}`).join(", ")}`}>
        {[40, 60, 80, 100].map((t) => (<g key={t}><line x1="40" x2={W - 10} y1={y(t)} y2={y(t)} stroke="#eceaf8" /><text x="8" y={y(t) + 4} fontSize="11" fill="#6b6e8c">{t}</text></g>))}
        {pts.length > 1 ? <polyline points={pts.map((p, i) => `${x(i)},${y(p.competency as number)}`).join(" ")} fill="none" stroke="#5b3fd6" strokeWidth="3" strokeDasharray={comparable ? undefined : "6 5"} /> : null}
        {pts.map((p, i) => (<g key={p.date + i}><circle cx={x(i)} cy={y(p.competency as number)} r="6" fill={i === pts.length - 1 ? "#5b3fd6" : "#fff"} stroke="#5b3fd6" strokeWidth="3" /><text x={x(i)} y={y(p.competency as number) - 12} textAnchor="middle" fontSize="13" fontWeight="800">{p.competency}</text><text x={x(i)} y="200" textAnchor="middle" fontSize="11" fill="#5b5e7a">{p.date}</text></g>))}
      </svg>
      <p className="mt-1 text-xs text-muted">
        {pts.length === 1
          ? "One check so far. A change is shown after a second check with a different, equivalent form."
          : comparable
            ? "These checks used equivalent questions, so the change is real. Practice never changes a score."
            : `A dashed line means these checks cannot be compared fairly${reasons.length ? ": see the report for why" : ""}.`}
      </p>
    </>
  );
}

export function WorkoutHero({ items, minutes, sprintLine, startHref, hasResult }: { items: { title: string; trains: string; minutes: number }[]; minutes: number; sprintLine: string | null; startHref: string; hasResult: boolean }) {
  return (
    <section id="workout" className="rounded-2xl bg-gradient-to-br from-indigo-700 to-violet-700 p-5 text-white shadow-md">
      <h2 className="text-lg font-bold">Today&apos;s Cognitive Workout</h2>
      {items.length === 0 ? (
        <>
          <p className="mt-1 text-sm text-indigo-100">{hasResult ? "No workout is available for your topics yet." : "Your first workout is chosen from your first cognitive check, so you never have to search for activities."}</p>
        </>
      ) : (
        <>
          <p className="mb-3 text-sm text-indigo-100">{items.length} {items.length === 1 ? "activity" : "activities"} · about {minutes} minutes{sprintLine ? ` · ${sprintLine}` : ""}</p>
          <ul className="mb-4 space-y-2">
            {items.map((w) => (
              <li key={w.title} className="flex items-center justify-between gap-3 rounded-xl bg-white/15 px-3 py-2 text-sm">
                <span><b>{w.title}</b><br /><span className="text-xs text-indigo-100">Trains {w.trains}</span></span>
                <span className="whitespace-nowrap text-xs">{w.minutes} min</span>
              </li>
            ))}
          </ul>
          <Link href={startHref} className="flex min-h-12 items-center justify-center rounded-xl bg-white px-5 text-base font-bold text-indigo-800">Open my workouts →</Link>
        </>
      )}
    </section>
  );
}

// Plain-language summary for parents. Same data and rules as the student page, third-person wording.
export function ParentSummary({ name, data, insight }: { name: string; data: DashboardData; insight: Insight | null }) {
  const first = name.split(" ")[0];
  const comp = data.latest?.indices.competency;
  const v = comp && comp.status === "available" && comp.value !== null ? Math.round(comp.value) : null;
  if (!data.latest) {
    return <p className="rounded-xl border-2 border-dashed border-indigo-200 p-4 text-sm text-muted">There is not enough evidence yet to show a score. {first} needs to finish a first cognitive check from a registered topic.</p>;
  }
  return (
    <div className="space-y-4">
      {v !== null ? (
        <p className="text-base">
          <span className={`mr-2 rounded-full border px-3 py-0.5 text-xs font-semibold ${BAND_STYLE[bandOf(v)].chip}`}>{BAND_LABEL[bandOf(v)]}</span>
          Overall thinking skills score <b>{v}</b> out of 100 (CBSE Competency Index).
          {data.comparison?.comparable ? " It was compared with an earlier check that used different but equivalent questions." : " There is no earlier equivalent check to compare with yet."}
        </p>
      ) : (
        <p className="text-sm text-muted">An overall score needs evidence on all the reasoning and application skills. It is not shown until there is enough.</p>
      )}
      <table className="w-full text-sm">
        <thead><tr className="text-left text-xs text-muted"><th className="py-1">Skill</th><th>Score</th><th>Stage</th></tr></thead>
        <tbody>
          {data.skills.map((s) => (
            <tr key={s.code} className="border-t border-line">
              <td className="py-1.5 capitalize">{SKILL_NAME[s.code].parent}</td>
              <td>{s.score ?? "–"}</td>
              <td>{s.band ? <span className={`rounded-full border px-2.5 py-0.5 text-xs font-semibold ${BAND_STYLE[s.band].chip}`}>{BAND_LABEL[s.band]}</span> : <span className="text-xs text-muted">Not enough evidence</span>}</td>
            </tr>
          ))}
        </tbody>
      </table>
      <InsightCard insight={insight} />
    </div>
  );
}
