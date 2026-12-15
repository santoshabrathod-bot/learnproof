"use client";

import { useState } from "react";
import { BAND_LABEL, BAND_MEANING, BAND_STYLE, type BandCode, type ParamCode } from "@/lib/cognitive";

export type RadarSkill = {
  code: ParamCode;
  name: string;
  plain: string;
  explain: string;
  score: number | null; // null when there is not enough evidence
  band: BandCode | null;
  change: number | null; // points since the first comparable check, null if not comparable
  priority: number | null; // 1 = lowest scored skill
  history: { date: string; score: number }[];
  workout: string;
};

function pt(i: number, v: number, R = 95, cx = 150, cy = 140): [number, number] {
  const a = ((-90 + i * 60) * Math.PI) / 180;
  return [cx + ((R * v) / 100) * Math.cos(a), cy + ((R * v) / 100) * Math.sin(a)];
}

export function Radar({ skills }: { skills: RadarSkill[] }) {
  const [open, setOpen] = useState<RadarSkill | null>(null);
  const poly = skills.map((s, i) => pt(i, s.score ?? 0).join(",")).join(" ");
  const anyScore = skills.some((s) => s.score !== null);
  return (
    <>
      <svg viewBox="-25 0 350 285" className="w-full" role="group" aria-label="Cognitive profile">
        {[25, 50, 75, 100].map((v) => (
          <polygon key={v} points={skills.map((_, i) => pt(i, v).join(",")).join(" ")} fill="none" stroke="#ddd8f5" />
        ))}
        {skills.map((_, i) => (
          <line key={i} x1="150" y1="140" x2={pt(i, 100)[0]} y2={pt(i, 100)[1]} stroke="#ddd8f5" />
        ))}
        {anyScore ? <polygon points={poly} fill="rgba(109,40,217,.18)" stroke="#5b3fd6" strokeWidth="2.5" strokeLinejoin="round" /> : null}
        {skills.map((s, i) =>
          s.score === null ? null : <circle key={s.code} cx={pt(i, s.score)[0]} cy={pt(i, s.score)[1]} r="5" fill="#fff" stroke="#5b3fd6" strokeWidth="2.5" />,
        )}
        {skills.map((s, i) => {
          const [x, y] = pt(i, 128);
          return (
            <g key={s.code} role="button" tabIndex={0} aria-label={`${s.code} ${s.name}: ${s.score ?? "not enough evidence"}. Open details`} className="cursor-pointer" onClick={() => setOpen(s)} onKeyDown={(e) => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); setOpen(s); } }}>
              <rect x={x - 54} y={y - 18} width="108" height="40" fill="transparent" />
              <text x={x} y={y - 4} textAnchor="middle" fontSize="11" fontWeight="700" fill="#1c1b3a">{s.code} {s.name.replace("Independent Problem Solving", "Independent").replace("Logical Reasoning", "Reasoning").replace("Concept Clarity", "Concept")}</text>
              <text x={x} y={y + 12} textAnchor="middle" fontSize="12" fontWeight="800" fill="#4b4d6e">{s.score ?? "–"}</text>
            </g>
          );
        })}
      </svg>
      {open ? (
        <div className="fixed inset-0 z-50 flex justify-end bg-[#12163a]/50" onClick={() => setOpen(null)}>
          <aside role="dialog" aria-modal="true" aria-label={`${open.code} ${open.name}`} className="h-full w-full max-w-md overflow-auto bg-white p-6 shadow-2xl" onClick={(e) => e.stopPropagation()}>
            <button type="button" aria-label="Close" onClick={() => setOpen(null)} className="float-right h-11 w-11 rounded-full border border-line text-xl">×</button>
            <h2 className="text-xl font-bold">{open.code} · {open.name}</h2>
            <p className="mt-2 text-sm text-slate-700">{open.explain}</p>
            {open.score === null || open.band === null ? (
              <p className="mt-4 rounded-xl border-2 border-dashed border-indigo-200 p-4 text-center text-sm text-muted">Not enough evidence yet to score this skill.</p>
            ) : (
              <>
                <dl className="mt-4 grid grid-cols-[auto_1fr] gap-x-4 gap-y-2 text-sm">
                  <dt className="text-muted">Score</dt><dd className="font-semibold">{open.score} / 100</dd>
                  <dt className="text-muted">Stage</dt><dd><span className={`rounded-full border px-3 py-0.5 text-xs font-semibold ${BAND_STYLE[open.band].chip}`}>{BAND_LABEL[open.band]}</span></dd>
                  <dt className="text-muted">Since first check</dt><dd className="font-semibold">{open.change === null ? "Not compared" : `${open.change >= 0 ? "+" : ""}${Math.round(open.change)} points`}</dd>
                  <dt className="text-muted">Practice priority</dt><dd className="font-semibold">{open.priority !== null && open.priority <= 2 ? "Focus now" : open.priority !== null && open.priority <= 4 ? "Keep building" : "Maintain"}</dd>
                </dl>
                <p className="mt-4 text-sm"><b>What this stage means.</b> {BAND_MEANING[open.band]}</p>
                {open.history.length > 0 ? (
                  <table className="mt-4 w-full text-sm">
                    <caption className="mb-1 text-left font-semibold">Assessment history</caption>
                    <thead><tr className="text-left text-xs text-muted"><th className="py-1">Date</th><th>Score</th></tr></thead>
                    <tbody>{open.history.map((h) => (<tr key={h.date + h.score} className="border-t border-line"><td className="py-1.5">{h.date}</td><td>{h.score}</td></tr>))}</tbody>
                  </table>
                ) : null}
              </>
            )}
            <p className="mt-4 text-xs text-muted">Practice for this skill: {open.workout}. Practice never changes a score; only a new check can.</p>
          </aside>
        </div>
      ) : null}
    </>
  );
}
