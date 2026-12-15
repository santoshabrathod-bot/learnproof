// Fixed-rule performance insight. No AI: every sentence is a template filled from stored scores.
// All wording is a draft for teacher review (see the "Dashboard insight wording" doc).
import { type BandCode, type CogComparison, type CogParameter, type ParamCode } from "@/lib/cognitive";

export const SKILL_NAME: Record<ParamCode, { student: string; parent: string }> = {
  P1: { student: "remembering key facts", parent: "remembering key facts" },
  P2: { student: "understanding ideas", parent: "understanding the ideas" },
  P3: { student: "reasoning step by step", parent: "reasoning step by step" },
  P4: { student: "using ideas in new situations", parent: "using ideas in new situations" },
  P5: { student: "reading questions carefully", parent: "reading questions carefully" },
  P6: { student: "solving problems on your own", parent: "solving problems on their own" },
};

const WHY: Record<ParamCode, string> = {
  P1: "Facts you remember quickly leave more time to think in exams.",
  P2: "Understanding the idea, not just the words, helps with questions you have not seen before.",
  P3: "Showing why each step follows is what earns the method marks.",
  P4: "Exams often set familiar ideas in new, real-life situations.",
  P5: "Exam questions often hide the key detail in a long sentence.",
  P6: "Many marks need you to work through a problem without hints.",
};

export const GAIN_POINTS = 10;

export type InsightInput = {
  parameters: Pick<CogParameter, "code" | "status" | "final" | "band">[];
  comparison: CogComparison | null;
  next: { workout: string; minutes: number; parameter: ParamCode } | null;
  sprint: { day: number; days: number; activities: number; minutes: number } | null;
  audience: "student" | "parent";
  name: string;
};

export type Insight = { doing: string[]; needs: string[]; why: string | null; next: string[]; changes: string[] };

export function bandOf(score: number): BandCode {
  if (score >= 80) return "mastered";
  if (score >= 60) return "developing";
  if (score >= 40) return "emerging";
  return "priority_focus";
}

export function buildInsight(i: InsightInput): Insight | null {
  const scored = i.parameters
    .filter((p) => p.status === "scored" && p.final !== null)
    .map((p) => ({ code: p.code, score: Math.round(p.final as number) }));
  if (scored.length === 0) return null;
  const who = i.audience === "parent" ? i.name : "You";
  const are = i.audience === "parent" ? "is" : "are";
  const nm = (c: ParamCode) => SKILL_NAME[c][i.audience];
  const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
  const hi = [...scored].sort((a, b) => b.score - a.score);
  const lo = [...scored].sort((a, b) => a.score - b.score);

  const doing: string[] = [];
  if (hi[0].score >= 80) doing.push(`${who} ${are} strong at ${nm(hi[0].code)} (${hi[0].score}).`);
  else if (hi[0].score >= 60) doing.push(`${who} ${are} doing well at ${nm(hi[0].code)} (${hi[0].score}).`);
  if (hi[1] && hi[1].score >= 60 && doing.length) doing.push(`${cap(nm(hi[1].code))} is also going well (${hi[1].score}).`);
  if (doing.length === 0) {
    doing.push(i.audience === "parent" ? `${i.name} has made a start on all six skills. Each workout builds them.` : "You have made a start on all six skills. Each workout builds them.");
  }

  const needs: string[] = [];
  const l0 = lo[0];
  if (l0.score >= 80) needs.push(i.audience === "parent" ? "All skills are strong. Mixed practice will keep them that way." : "All your skills are strong. Mixed practice will keep them that way.");
  else if (l0.score < 40) needs.push(`${cap(nm(l0.code))} is the best place to put practice next (${l0.score}).`);
  else if (l0.score < 60) needs.push(`${cap(nm(l0.code))} is improving and needs steady practice (${l0.score}).`);
  else needs.push(`${cap(nm(l0.code))} is nearly there (${l0.score}). A little more practice will help.`);
  if (lo[1] && l0.score < 80 && lo[1].score < 60 && lo[1].code !== l0.code) needs.push(`${cap(nm(lo[1].code))} would also benefit from practice (${lo[1].score}).`);

  const why = l0.score < 80 ? WHY[l0.code] : null;

  const next: string[] = [];
  if (i.next) next.push(`Try ${i.next.workout} today (${i.next.minutes} min). It trains ${nm(i.next.parameter)}.`);
  if (i.sprint) next.push(`Day ${i.sprint.day} of ${i.sprint.days}: ${i.sprint.activities} activities, about ${i.sprint.minutes} minutes.`);

  const changes: string[] = [];
  if (i.comparison?.comparable) {
    for (const [code, c] of Object.entries(i.comparison.changes)) {
      if (c.change === null || c.status === "not_comparable" || c.status === "not_measured_both_times") continue;
      const sk = nm(code as ParamCode);
      if (c.change >= GAIN_POINTS) changes.push(`${who === "You" ? "You" : i.name} gained ${Math.round(c.change)} points in ${sk} since the first check.`);
      else if (c.change <= -GAIN_POINTS) changes.push(`${cap(sk)} dipped a little. A few short workouts usually help.`);
    }
  }
  return { doing, needs, why, next, changes };
}
