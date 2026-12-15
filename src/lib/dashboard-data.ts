import { getCogResults } from "@/lib/assessment";
import { getCogComparison, getCogReport } from "@/lib/cognitive-data";
import type { CogComparison, CogReport, ParamCode } from "@/lib/cognitive";
import type { RadarSkill } from "@/components/dashboard/radar";
import { SKILL_NAME } from "@/lib/insight";

export const WORKOUT_FOR: Record<ParamCode, string> = {
  P1: "Brain Dump", P2: "MythBuster", P3: "Domino Chain", P4: "Mission Simulator", P5: "Sniper Mode", P6: "Un-Scaffold Ladder",
};
const EXPLAIN: Record<ParamCode, string> = {
  P1: "How well you remember key facts and terms without looking.",
  P2: "Whether you understand the idea, not only the words, and can spot a wrong idea.",
  P3: "Putting steps in a sensible order and explaining why one thing leads to the next.",
  P4: "Using what you know in a new, real-life situation.",
  P5: "Reading a question carefully, finding what matters and ignoring extra details.",
  P6: "Solving a multi-step problem on your own, without hints or steps given.",
};

export type DashboardData = {
  latest: CogReport | null;
  latestId: string | null;
  comparison: CogComparison | null;
  skills: RadarSkill[];
  journey: { date: string; competency: number | null; foundation: number | null }[];
};

// Everything on the dashboard that comes from cognitive results. Reads only; nothing is calculated here
// except sorting and picking, so the scores are exactly what the scoring engine stored.
export async function getDashboardData(studentId: string): Promise<DashboardData> {
  const results = await getCogResults(studentId); // newest first
  if (results.length === 0) return { latest: null, latestId: null, comparison: null, skills: [], journey: [] };
  const top = results[0];
  const sameTopic = results.filter((r) => r.topic_id === top.topic_id).slice(0, 4);
  const reports = await Promise.all(sameTopic.map((r) => getCogReport(r.id)));
  const comparison = await getCogComparison(top.id);
  const latest = reports[0];
  if (!latest) return { latest: null, latestId: top.id, comparison, skills: [], journey: [] };
  const chrono = reports.filter((r): r is CogReport => r !== null).reverse();
  const scored = latest.parameters.filter((p) => p.status === "scored" && p.final !== null).sort((a, b) => (a.final as number) - (b.final as number));
  const skills: RadarSkill[] = latest.parameters.map((p) => {
    const ch = comparison?.comparable ? comparison.changes[p.code] : null;
    return {
      code: p.code,
      name: p.short_name || p.name,
      plain: SKILL_NAME[p.code].student,
      explain: EXPLAIN[p.code],
      score: p.status === "scored" && p.final !== null ? Math.round(p.final) : null,
      band: p.status === "scored" ? p.band : null,
      change: ch && ch.change !== null && (ch.status === "improved" || ch.status === "steady" || ch.status === "declined") ? ch.change : null,
      priority: scored.findIndex((s) => s.code === p.code) + 1 || null,
      history: chrono.flatMap((r) => {
        const pp = r.parameters.find((x) => x.code === p.code);
        return pp && pp.status === "scored" && pp.final !== null ? [{ date: r.identity.taken_on, score: Math.round(pp.final) }] : [];
      }),
      workout: WORKOUT_FOR[p.code],
    };
  });
  const journey = chrono.map((r) => ({
    date: r.identity.taken_on,
    competency: r.indices.competency?.status === "available" ? Math.round(r.indices.competency.value ?? 0) : null,
    foundation: r.indices.foundation?.status === "available" ? Math.round(r.indices.foundation.value ?? 0) : null,
  }));
  return { latest, latestId: top.id, comparison, skills, journey };
}
