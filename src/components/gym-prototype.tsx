"use client";

import { useState } from "react";
import { BADGES, GYM_PARAMS, JOURNEY, MYTH, RETENTION, SNIPER, STUDIO, TODAY } from "@/lib/gym-sample";

const NAVY = "text-[#14213d]";
const TABS = [
  { id: "gym", label: "Student gym" },
  { id: "sniper", label: "Sniper Mode" },
  { id: "myth", label: "MythBuster" },
  { id: "dash", label: "Studio: dashboard" },
  { id: "gen", label: "Studio: generator" },
] as const;
type Tab = (typeof TABS)[number]["id"];

function frac(a: string, b: string) {
  const f = (s: string) => {
    const m = s.trim().match(/^(\d+)\s*\/\s*(\d+)$/);
    return m ? [Number(m[1]), Number(m[2])] : s.trim().match(/^\d+$/) ? [Number(s.trim()), 1] : null;
  };
  const x = f(a), y = f(b);
  return !!x && !!y && x[1] !== 0 && y[1] !== 0 && x[0] * y[1] === y[0] * x[1];
}

function Panel({ title, children, className = "" }: { title?: string; children: React.ReactNode; className?: string }) {
  return (
    <section className={`rounded-2xl border border-slate-200 bg-white p-4 shadow-sm sm:p-5 ${className}`}>
      {title ? <h2 className={`mb-3 text-sm font-semibold uppercase tracking-wide ${NAVY}`}>{title}</h2> : null}
      {children}
    </section>
  );
}

function Radar() {
  const cx = 150, cy = 140, R = 90;
  const pt = (i: number, f: number) => {
    const a = -Math.PI / 2 + (i * Math.PI * 2) / 6;
    return [cx + Math.cos(a) * R * f, cy + Math.sin(a) * R * f].join(",");
  };
  const poly = (key: "start" | "now") => GYM_PARAMS.map((p, i) => pt(i, p[key] / 100)).join(" ");
  const summary = GYM_PARAMS.map((p) => `${p.name}: ${p.start} at the start, ${p.now} now`).join(". ");
  return (
    <svg viewBox="0 0 300 290" role="img" aria-label={`Live cognitive radar. ${summary}`} className="mx-auto h-auto w-full max-w-sm">
      {[0.25, 0.5, 0.75, 1].map((f) => (
        <polygon key={f} points={GYM_PARAMS.map((_, i) => pt(i, f)).join(" ")} fill="none" stroke="#e2e8f0" />
      ))}
      {GYM_PARAMS.map((_, i) => {
        const [x, y] = pt(i, 1).split(",");
        return <line key={i} x1={cx} y1={cy} x2={x} y2={y} stroke="#e2e8f0" />;
      })}
      <polygon points={poly("start")} fill="none" stroke="#94a3b8" strokeWidth="1.5" strokeDasharray="4 4" />
      <polygon points={poly("now")} fill="rgba(109,40,217,0.14)" stroke="#6d28d9" strokeWidth="2" />
      {GYM_PARAMS.map((p, i) => {
        const [x, y] = pt(i, p.now / 100).split(",");
        const [lx, ly] = pt(i, 1.2).split(",");
        return (
          <g key={p.code}>
            <circle cx={x} cy={y} r="4" fill="#0d9488" stroke="#fff" strokeWidth="1.5" />
            <text x={lx} y={ly} textAnchor="middle" dominantBaseline="middle" fontSize="10.5" fill="#14213d">
              {p.code} {p.name.split(" ")[0]}
            </text>
          </g>
        );
      })}
    </svg>
  );
}

function Gym({ go }: { go: (t: Tab) => void }) {
  const growth = [...GYM_PARAMS].sort((a, b) => b.now - b.start - (a.now - a.start))[0];
  return (
    <div className="space-y-4">
      <div className="rounded-2xl bg-[#14213d] p-5 text-white sm:p-6">
        <p className="text-sm text-violet-200">Wednesday · Day 3 of your 7-day sprint</p>
        <h2 className="mt-1 text-2xl font-semibold">Good to see you, Aarav.</h2>
        <p className="mt-1 text-sm text-slate-200">
          Your comprehension has grown the most this week, up {growth.now - growth.start} points since your first check.
        </p>
        <button
          type="button"
          onClick={() => go("sniper")}
          className="mt-4 inline-flex min-h-12 items-center rounded-xl bg-teal-400 px-6 text-base font-bold tracking-wide text-[#14213d] hover:bg-teal-300"
        >
          START TODAY’S WORKOUT
        </button>
      </div>
      <div className="grid gap-4 lg:grid-cols-2">
        <Panel title="Live cognitive radar">
          <Radar />
          <p className="mt-2 flex items-center justify-center gap-4 text-xs text-slate-600">
            <span className="inline-flex items-center gap-1"><span className="h-0.5 w-5 border-t-2 border-dashed border-slate-400" /> First check</span>
            <span className="inline-flex items-center gap-1"><span className="h-2 w-5 rounded bg-violet-300" /> Now</span>
          </p>
          <p className="mt-2 text-center text-xs text-slate-500">Practice moves this picture only for effort. Your scores change after a reassessment.</p>
        </Panel>
        <div className="space-y-4">
          <Panel title="Today’s workout">
            <p className="text-sm text-slate-600">{TODAY.objective}</p>
            <ul className="mt-3 space-y-2">
              {TODAY.activities.map((a) => (
                <li key={a.id} className="flex items-center justify-between rounded-lg border border-slate-200 px-3 py-2 text-sm">
                  <span>
                    <span className={`font-semibold ${NAVY}`}>{a.name}</span>
                    <span className="text-slate-500"> · {a.detail}</span>
                  </span>
                  <span className="rounded-full bg-violet-50 px-2 py-0.5 text-xs font-medium text-violet-700">{a.parameter} · {a.minutes} min</span>
                </li>
              ))}
            </ul>
            <p className="mt-3 text-xs text-slate-500">About {TODAY.minutes} minutes in total.</p>
          </Panel>
          <Panel title="Current performance signature">
            <div className="grid grid-cols-2 gap-3 text-sm">
              <div className="rounded-lg bg-teal-50 p-3"><p className="text-xs text-teal-800">Strongest</p><p className={`font-semibold ${NAVY}`}>Recall</p></div>
              <div className="rounded-lg bg-violet-50 p-3"><p className="text-xs text-violet-800">Growing now</p><p className={`font-semibold ${NAVY}`}>Comprehension, Independent Solving</p></div>
            </div>
          </Panel>
        </div>
      </div>
      <div className="grid gap-4 lg:grid-cols-2">
        <Panel title="Improvement journey">
          <ol className="grid grid-cols-7 gap-1 text-center text-xs">
            {JOURNEY.map((d) => (
              <li key={d.day} className={`rounded-lg border px-1 py-2 ${d.state === "today" ? "border-violet-500 bg-violet-50 font-semibold" : d.state === "done" ? "border-teal-300 bg-teal-50" : "border-slate-200"}`}>
                <p>{d.day}</p>
                <p aria-hidden className="mt-1">{d.state === "done" ? "✓" : d.state === "check" ? "★" : "·"}</p>
                <span className="sr-only">{d.state}</span>
              </li>
            ))}
          </ol>
          <p className="mt-2 text-xs text-slate-500">★ A new equivalent check is planned after the sprint. That is what shows real progress.</p>
        </Panel>
        <Panel title="Upcoming retention checks">
          <ul className="space-y-2 text-sm">
            {RETENTION.map((r) => (
              <li key={r.kind} className="flex justify-between"><span>{r.kind}<span className="text-slate-500"> · {r.topic}</span></span><span className="text-teal-700">{r.due}</span></li>
            ))}
          </ul>
        </Panel>
      </div>
      <Panel title="Personal achievements">
        <ul className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3">
          {BADGES.map((b) => (
            <li key={b.name} className={`rounded-xl border p-3 text-sm ${b.earned ? "border-violet-300 bg-violet-50" : "border-slate-200"}`}>
              <p className={`font-semibold ${NAVY}`}>{b.earned ? "● " : "○ "}{b.name}</p>
              <p className="text-xs text-slate-600">{b.rule}</p>
              {!b.earned ? <p className="mt-1 text-xs text-teal-700">{b.progress}</p> : null}
            </li>
          ))}
        </ul>
      </Panel>
    </div>
  );
}

function Sniper({ go }: { go: (t: Tab) => void }) {
  const [crossed, setCrossed] = useState<Set<number>>(new Set());
  const [unit, setUnit] = useState<string | null>(null);
  const [checked, setChecked] = useState(false);
  const [ans, setAns] = useState("");
  const [solved, setSolved] = useState<boolean | null>(null);
  const noise = SNIPER.parts.map((p, i) => (p.k === "noise" ? i : -1)).filter((i) => i >= 0);
  const missed = noise.filter((i) => !crossed.has(i));
  const wrong = [...crossed].filter((i) => SNIPER.parts[i].k !== "noise");
  const clean = missed.length === 0 && wrong.length === 0 && unit === SNIPER.correctUnit;
  const toggle = (i: number) => {
    if (checked && clean) return;
    setChecked(false);
    setCrossed((s) => { const n = new Set(s); if (n.has(i)) n.delete(i); else n.add(i); return n; });
  };
  return (
    <Panel title="Sniper Mode: filter the noise">
      <p className="text-sm text-slate-600">Tap the numbers that do not help, then pick the unit of the answer. Solving unlocks when the reading is clean.</p>
      <p className="mt-4 text-lg leading-9">
        {SNIPER.parts.map((p, i) =>
          p.k === "plain" ? <span key={i}>{p.t}</span> : (
            <button key={i} type="button" onClick={() => toggle(i)} aria-pressed={crossed.has(i)}
              className={`mx-0.5 rounded-md px-1.5 py-0.5 ${crossed.has(i) ? "bg-rose-100 text-rose-700 line-through" : "bg-slate-100 hover:bg-violet-100"}`}>
              {p.t}
            </button>
          ))}
      </p>
      <fieldset className="mt-4">
        <legend className={`text-sm font-semibold ${NAVY}`}>The answer will be in</legend>
        <div className="mt-2 flex gap-2">
          {SNIPER.units.map((u) => (
            <button key={u} type="button" onClick={() => { setUnit(u); setChecked(false); }} aria-pressed={unit === u}
              className={`min-h-10 rounded-lg border px-4 text-sm ${unit === u ? "border-violet-600 bg-violet-50 font-semibold" : "border-slate-300"}`}>{u}</button>
          ))}
        </div>
      </fieldset>
      <button type="button" onClick={() => setChecked(true)} className="mt-4 min-h-11 rounded-lg bg-violet-700 px-5 text-sm font-semibold text-white hover:bg-violet-800">Check my reading</button>
      {checked ? (
        <p role="status" className={`mt-3 rounded-lg p-3 text-sm ${clean ? "bg-teal-50 text-teal-900" : "bg-amber-50 text-amber-900"}`}>
          {clean
            ? "Clean reading. You kept the two numbers that matter and found all three distractors."
            : `Not quite yet. ${missed.length ? `${missed.length} distractor${missed.length > 1 ? "s are" : " is"} still in. ` : ""}${wrong.length ? `${wrong.length} number${wrong.length > 1 ? "s you crossed are" : " you crossed is"} needed. ` : ""}${unit !== SNIPER.correctUnit ? "Check which unit the question asks for." : ""}`}
        </p>
      ) : null}
      {checked && clean ? (
        <div className="mt-4 rounded-xl border border-violet-200 p-4">
          <p className={`text-sm font-semibold ${NAVY}`}>Unlocked. How much milk does Meera need?</p>
          <input value={ans} onChange={(e) => setAns(e.target.value)} aria-label="Your answer" placeholder="for example 3/4"
            className="mt-2 min-h-11 w-40 rounded-lg border border-slate-300 px-3" />
          <button type="button" onClick={() => setSolved(frac(ans, SNIPER.answer))} className="ml-2 min-h-11 rounded-lg border border-violet-600 px-4 text-sm font-semibold text-violet-700">Submit</button>
          {solved !== null ? <p role="status" className="mt-2 text-sm">{solved ? "Correct: 2/3 of 3/4 is 1/2 cup." : "Not this time. Which two numbers do you multiply?"}</p> : null}
          {solved ? <button type="button" onClick={() => go("myth")} className="mt-3 block text-sm font-semibold text-violet-700 underline">Next: MythBuster</button> : null}
        </div>
      ) : null}
      <p className="mt-4 text-xs text-slate-500">Prototype: nothing is saved. In the real build, marks come from stored tags and fixed rules, never from AI.</p>
    </Panel>
  );
}

function Myth({ go }: { go: (t: Tab) => void }) {
  const [step, setStep] = useState(0);
  const [msg, setMsg] = useState<string | null>(null);
  const [val, setVal] = useState("");
  const say = (m: string) => setMsg(m);
  return (
    <Panel title="MythBuster: spot the glitch">
      <p className="text-sm text-slate-600">You are the examiner. Find the faulty phrase, pick the real reason, then patch it.</p>
      <p className="mt-4 text-lg leading-9">
        {MYTH.claim.map((c, i) => (
          <button key={i} type="button" disabled={step > 0} onClick={() => {
            if (c.bad) { setStep(1); setMsg(null); } else say("That part is fine. Look at the general rule being claimed.");
          }} className={`mx-0.5 rounded-md px-1.5 py-0.5 ${step > 0 && c.bad ? "bg-rose-100 text-rose-700" : "bg-slate-100 hover:bg-violet-100"}`}>{c.t}</button>
        ))}
      </p>
      {step >= 1 ? (
        <div className="mt-4">
          <p className={`text-sm font-semibold ${NAVY}`}>Why is that phrase wrong?</p>
          <div className="mt-2 space-y-2">
            {MYTH.reasons.map((r) => (
              <button key={r.id} type="button" disabled={step > 1} onClick={() => { if (r.ok) { setStep(2); setMsg(null); } else say("Not that one. Try it with 1/2 × 1/4 and see what happens."); }}
                className="block min-h-11 w-full rounded-lg border border-slate-300 px-3 py-2 text-left text-sm hover:border-violet-500">{r.t}</button>
            ))}
          </div>
        </div>
      ) : null}
      {step >= 2 ? (
        <div className="mt-4">
          <p className={`text-sm font-semibold ${NAVY}`}>Patch the glitch: what is 1/2 × 1/4?</p>
          <input value={val} onChange={(e) => setVal(e.target.value)} aria-label="Your patch" className="mt-2 min-h-11 w-40 rounded-lg border border-slate-300 px-3" placeholder="for example 3/4" />
          <button type="button" onClick={() => { if (frac(val, MYTH.patch)) { setStep(3); setMsg(null); } else say("Multiply the tops, then the bottoms."); }} className="ml-2 min-h-11 rounded-lg border border-violet-600 px-4 text-sm font-semibold text-violet-700">Patch</button>
        </div>
      ) : null}
      {step >= 3 ? (
        <p role="status" className="mt-4 rounded-lg bg-teal-50 p-3 text-sm text-teal-900">
          Patched. 1/2 × 1/4 = 1/8, which is smaller than 1/2. A progressive challenge comes next: the same idea in a new glitch.
          <button type="button" onClick={() => go("gym")} className="ml-2 font-semibold underline">Back to the gym</button>
        </p>
      ) : null}
      {msg ? <p role="status" className="mt-3 rounded-lg bg-amber-50 p-3 text-sm text-amber-900">{msg}</p> : null}
      <p className="mt-4 text-xs text-slate-500">Prototype: the answer is never shown first; the student must show the reasoning.</p>
    </Panel>
  );
}

const TONE: Record<string, string> = { slate: "bg-slate-100 text-slate-800", purple: "bg-violet-100 text-violet-800", teal: "bg-teal-100 text-teal-800", rose: "bg-rose-100 text-rose-800" };

function Dash() {
  const max = Math.max(...STUDIO.coverage.map((c) => c.n));
  return (
    <div className="space-y-4">
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        {STUDIO.statuses.map((s) => (
          <div key={s.label} className={`rounded-2xl p-4 ${TONE[s.tone]}`}><p className="text-3xl font-semibold">{s.n}</p><p className="text-sm">{s.label}</p></div>
        ))}
      </div>
      <div className="grid gap-4 lg:grid-cols-2">
        <Panel title="Approved and draft content by parameter">
          <ul className="space-y-2 text-sm">
            {STUDIO.coverage.map((c) => (
              <li key={c.code} className="grid grid-cols-[7rem_1fr_2rem] items-center gap-2">
                <span className={NAVY}>{c.code} {c.name.split(" ")[0]}</span>
                <span className="h-3 rounded-full bg-slate-100"><span className="block h-3 rounded-full bg-teal-500" style={{ width: `${(c.n / max) * 100}%` }} /></span>
                <span className="text-right text-slate-600">{c.n}</span>
              </li>
            ))}
          </ul>
        </Panel>
        <Panel title="Waiting for review">
          <ul className="divide-y divide-slate-100 text-sm">
            {STUDIO.queue.map((q) => (
              <li key={q.title} className="py-2">
                <p className={`font-semibold ${NAVY}`}>{q.title}</p>
                <p className="text-xs text-slate-500">{q.format} · {q.topic}</p>
                <span className="mt-1 inline-block rounded-full bg-violet-50 px-2 py-0.5 text-xs text-violet-700">{q.route}</span>
              </li>
            ))}
          </ul>
        </Panel>
      </div>
    </div>
  );
}

function Gen() {
  const [made, setMade] = useState(false);
  const [state, setState] = useState<string | null>(null);
  const field = "mt-1 min-h-10 w-full rounded-lg border border-slate-300 bg-white px-3 text-sm";
  return (
    <div className="grid gap-4 lg:grid-cols-2">
      <Panel title="1 to 5. Choose what to create">
        <div className="grid gap-3 text-sm sm:grid-cols-2">
          {[
            ["Curriculum", ["CBSE / NCERT"]],
            ["Class and subject", ["Class 7 · Mathematics"]],
            ["Chapter and topic", ["Fractions and Decimals · Multiplying two fractions"]],
            ["Learning outcome", ["Multiplies two fractions and explains the result"]],
            ["Cognitive parameter", ["P5 Comprehension", "P2 Concept Clarity", "P6 Independent Solving"]],
            ["Workout format", ["Sniper Mode", "MythBuster", "Un-Scaffold Ladder"]],
            ["Difficulty", ["Foundation", "Challenge", "Mastery"]],
            ["Approval route", ["Admin approval", "External expert", "Real-time (practice only)"]],
          ].map(([label, opts]) => (
            <label key={label as string} className="block text-slate-700">{label as string}
              <select className={field}>{(opts as string[]).map((o) => <option key={o}>{o}</option>)}</select>
            </label>
          ))}
        </div>
        <button type="button" onClick={() => { setMade(true); setState(null); }} className="mt-4 min-h-11 rounded-lg bg-violet-700 px-5 text-sm font-semibold text-white hover:bg-violet-800">Generate content</button>
        <p className="mt-2 text-xs text-slate-500">Prototype: shows a fixed example. The real generator runs on the server and never scores.</p>
      </Panel>
      <Panel title="6 to 9. Validate, review, publish">
        {!made ? <p className="text-sm text-slate-500">Generate content to see the draft and its checks.</p> : (
          <div className="space-y-3">
            <div className="rounded-xl border border-slate-200 p-3 text-sm">
              <p className={`font-semibold ${NAVY}`}>Milk, eggs and a jug: filter the noise</p>
              <p className="mt-1 text-slate-600">A recipe needs 3/4 cup of milk. Meera has 5 cups, 12 eggs and a 2 litre jug. She makes 2/3 of a batch. How much milk does she need?</p>
              <p className="mt-1 text-xs text-slate-500">Expected answer 1/2 cup · P5 80%, P4 20% · Foundation</p>
            </div>
            <ul className="grid gap-1 text-sm sm:grid-cols-2">
              {STUDIO.checks.map((c) => <li key={c} className="text-teal-800">✓ {c}</li>)}
            </ul>
            <p className="text-xs text-slate-500">Answer accuracy is recomputed by code. The model-assisted checks are advice for the reviewer, not an approval.</p>
            <div className="flex flex-wrap gap-2">
              {["Approve", "Edit", "Reject", "Regenerate"].map((a) => (
                <button key={a} type="button" onClick={() => setState(a)} className="min-h-10 rounded-lg border border-violet-600 px-4 text-sm font-semibold text-violet-700 hover:bg-violet-50">{a}</button>
              ))}
            </div>
            {state ? <p role="status" className="rounded-lg bg-teal-50 p-3 text-sm text-teal-900">{state === "Approve" ? "Approved as version 1 and stored in the library (sample)." : `${state} chosen (sample). Nothing is saved.`}</p> : null}
          </div>
        )}
      </Panel>
    </div>
  );
}

export function GymPrototype() {
  const [tab, setTab] = useState<Tab>("gym");
  return (
    <div className="mx-auto max-w-6xl">
      <p className="mb-3 rounded-lg bg-violet-50 px-3 py-2 text-sm text-violet-900">
        Clickable prototype with sample data. Nothing here reads or saves a real student’s information.
      </p>
      <div role="tablist" aria-label="Prototype screens" className="mb-4 flex gap-1 overflow-x-auto border-b border-slate-200">
        {TABS.map((t) => (
          <button key={t.id} role="tab" aria-selected={tab === t.id} type="button" onClick={() => setTab(t.id)}
            className={`min-h-11 whitespace-nowrap border-b-2 px-4 text-sm ${tab === t.id ? "border-violet-700 font-semibold text-violet-800" : "border-transparent text-slate-600 hover:text-violet-700"}`}>{t.label}</button>
        ))}
      </div>
      {tab === "gym" ? <Gym go={setTab} /> : tab === "sniper" ? <Sniper go={setTab} /> : tab === "myth" ? <Myth go={setTab} /> : tab === "dash" ? <Dash /> : <Gen />}
    </div>
  );
}
