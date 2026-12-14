// Pure helpers for showing assessment results. No data access here, so they are unit tested.

export const DIMENSIONS = [
  {
    key: "concept_clarity",
    label: "Concept clarity",
    hint: "Understands what the idea means",
    tip: "Does the child understand what the idea actually means, and not only how to follow the steps?",
  },
  {
    key: "recall",
    label: "Recall",
    hint: "Remembers the rule or fact",
    tip: "Can the child remember the rule or fact when asked for it?",
  },
  {
    key: "comprehension",
    label: "Comprehension",
    hint: "Reads and interprets a problem",
    tip: "Can the child read a problem and work out what it is asking?",
  },
  {
    key: "reasoning",
    label: "Reasoning",
    hint: "Explains why, without calculating",
    tip: "Can the child explain why something is true, or judge an answer, without doing the full calculation?",
  },
  {
    key: "application",
    label: "Application",
    hint: "Uses the idea in a new situation",
    tip: "Can the child use the idea in a new, real-life style problem?",
  },
  {
    key: "independent_execution",
    label: "Independent execution",
    hint: "Works it out alone, with no options to choose from",
    tip: "Can the child do the working alone and type the answer, with no options to pick from?",
  },
] as const;

export type DimensionKey = (typeof DIMENSIONS)[number]["key"];

export type DimensionScore = {
  measured: boolean;
  weight: number;
  n?: number;
  correct?: number;
  score?: number;
  low?: number;
  high?: number;
};

export type ResultSummary = {
  band: string;
  band_low: string;
  band_high: string;
  overall_score: number;
  overall_low: number;
  overall_high: number;
  items_answered: number;
};

// A point score from a handful of questions is not that precise, so show it to the nearest 5.
export function roundToFive(n: number): number {
  return Math.round(n / 5) * 5;
}

export function rangeText(low: number, high: number): string {
  return `${Math.round(low)} to ${Math.round(high)}`;
}

// One band when the whole range sits inside it, otherwise the span the evidence allows.
export function bandText(r: Pick<ResultSummary, "band" | "band_low" | "band_high">): string {
  return r.band_low === r.band_high ? r.band : `${r.band_low} to ${r.band_high}`;
}

export function dimensionLabel(key: string): string {
  return DIMENSIONS.find((d) => d.key === key)?.label ?? key;
}

export function questionWord(n: number): string {
  return n === 1 ? "1 question" : `${n} questions`;
}

// ---- Evidence and wording helpers ----

export type EvidenceLevel = "limited" | "moderate" | "strong";

export const EVIDENCE_LABEL: Record<EvidenceLevel, string> = {
  limited: "Limited evidence",
  moderate: "Moderate evidence",
  strong: "Stronger evidence",
};

// How firmly the whole assessment supports its own range: few questions or a wide range means limited.
export function overallEvidence(low: number, high: number, items: number): EvidenceLevel {
  if (items < 8) return "limited";
  const width = high - low;
  if (width >= 30) return "limited";
  if (width >= 15) return "moderate";
  return "strong";
}

// How much one skill's score can be trusted, by how many questions measured it.
export function skillEvidence(n: number): EvidenceLevel {
  if (n < 3) return "limited";
  if (n < 6) return "moderate";
  return "strong";
}

export type Signal = "secure" | "mixed" | "support";

export const SIGNAL_LABEL: Record<Signal, string> = {
  secure: "Looks secure",
  mixed: "Mixed",
  support: "Needs support",
};

export function skillSignal(correct: number, n: number): Signal {
  const share = n === 0 ? 0 : correct / n;
  if (share >= 0.75) return "secure";
  if (share >= 0.4) return "mixed";
  return "support";
}

export type GapPriority = { level: "high" | "medium" | "watch"; label: string };

// Priority follows how often the pattern showed up. It is a hint for what to look at first.
export function gapPriority(times: number): GapPriority {
  if (times >= 3) return { level: "high", label: "High priority" };
  if (times === 2) return { level: "medium", label: "Medium priority" };
  return { level: "watch", label: "Keep an eye on this" };
}

export function gapEvidence(times: number): string {
  if (times >= 3) return "Stronger evidence";
  if (times === 2) return "Some evidence";
  return "Early signal";
}

// Friendly names for the default bands. Bands are configuration, so unknown names are shown as they are.
const FRIENDLY_BAND: Record<string, string> = {
  "Foundational gap": "Core ideas need support",
  Emerging: "Starting to understand",
  Developing: "Partly secure",
  "Functional understanding": "Working understanding",
  "Strong competency": "Strong understanding",
  "Advanced competency": "Advanced understanding",
};

export function friendlyBand(label: string): string {
  return FRIENDLY_BAND[label] ?? label;
}

export function friendlyBandText(r: Pick<ResultSummary, "band" | "band_low" | "band_high">): string {
  return r.band_low === r.band_high
    ? friendlyBand(r.band)
    : `${friendlyBand(r.band_low)} to ${friendlyBand(r.band_high)}`;
}

// ---------- parent explanation and improvement plan (rule-based, from real results only) ----------

export type Strategy = { name: string; action: string; minutes: string };

// Practice type chosen for each suspected pattern. Draft content: a teacher should review it.
const STRATEGY_BY_CODE: Record<string, Strategy> = {
  mf_add_instead: {
    name: "Pattern recognition",
    action: "Sort short fraction problems into add or multiply, then say why. Compare 1/2 + 1/2 with 1/2 × 1/2 using a drawing.",
    minutes: "10 minutes, 3 days a week",
  },
  mf_invert_wrong: {
    name: "Error detection",
    action: "Find the mistake in worked examples where the second fraction was flipped, and explain what went wrong.",
    minutes: "10 minutes, 3 days a week",
  },
  mf_common_denominator: {
    name: "Visual thinking",
    action: "Draw an area model for fraction products to see why no common denominator is needed.",
    minutes: "10 minutes, 3 days a week",
  },
  mf_multiply_makes_bigger: {
    name: "Reasoning puzzles",
    action: "Predict whether a product will be bigger or smaller than the starting number before calculating, then check.",
    minutes: "10 minutes, 3 days a week",
  },
  mf_of_means_subtract: {
    name: "Real-life application",
    action: "Turn \"a half of a quarter of a pizza\" style situations into fraction products, using real objects.",
    minutes: "10 minutes, 3 days a week",
  },
};

export function strategyFor(code: string): Strategy {
  return (
    STRATEGY_BY_CODE[code] ?? {
      name: "Teach-back",
      action: "Explain the idea aloud to a parent, in the child's own words, then try one question.",
      minutes: "10 minutes, 3 days a week",
    }
  );
}

export type ParentPoints = { secure: string[]; support: string[]; caution: string };

// Plain-language points for parents, built only from what the assessment measured.
export function parentPoints(
  dims: Record<string, DimensionScore>,
  gaps: { title: string; times: number }[],
): ParentPoints {
  const secure: string[] = [];
  const support: string[] = [];
  for (const d of DIMENSIONS) {
    const s = dims[d.key];
    if (!s?.measured || !s.n) continue;
    const sig = skillSignal(s.correct ?? 0, s.n);
    if (sig === "secure") secure.push(`${d.label}: ${d.hint.toLowerCase()} looked secure in this assessment.`);
    if (sig === "support") support.push(`${d.label}: ${d.hint.toLowerCase()} needs more practice.`);
  }
  for (const g of gaps) support.push(`${g.title} (seen in ${g.times === 1 ? "1 answer" : `${g.times} answers`}).`);
  return {
    secure,
    support,
    caution:
      "This is an early reading from a small number of questions. It describes this one topic on one day and says nothing about your child's ability overall.",
  };
}

// Dates for the reassessment plan, from the configured intervals.
export function reassessmentDates(from: Date, intervalsDays: number[]): Date[] {
  return intervalsDays.map((d) => new Date(from.getTime() + d * 86_400_000));
}

// ---------- comparing a result with the one before it ----------

export type ComparableResult = {
  created_at: string;
  overall_score: number;
  overall_low: number;
  overall_high: number;
  dimension_scores: Record<string, DimensionScore>;
  misconceptions: { code: string; title: string; times: number }[];
};

export type Change = {
  verdict: "improved" | "lower" | "unclear";
  headline: string;
  detail: string;
  days: number;
};

export function daysBetween(a: string, b: string): number {
  return Math.max(0, Math.round((new Date(b).getTime() - new Date(a).getTime()) / 86_400_000));
}

// Only the two evidence-supported ranges decide the verdict. If they overlap, the difference
// could be chance, so no change is claimed. This never uses the point estimate alone.
export function compareResults(prev: ComparableResult, cur: ComparableResult): Change {
  const days = daysBetween(prev.created_at, cur.created_at);
  if (cur.overall_low > prev.overall_high) {
    return {
      verdict: "improved",
      headline: "Higher than last time",
      detail: "The two ranges do not overlap, so this is evidence of improvement. A third assessment would make it firmer.",
      days,
    };
  }
  if (cur.overall_high < prev.overall_low) {
    return {
      verdict: "lower",
      headline: "Lower than last time",
      detail: "The two ranges do not overlap. This may mean the idea has faded, or that this set of questions was harder.",
      days,
    };
  }
  return {
    verdict: "unclear",
    headline: "No reliable change yet",
    detail: "The two ranges overlap, so the difference could be chance. No improvement is claimed from this result.",
    days,
  };
}

export type SkillChange = { key: string; label: string; before: string; after: string };

export function skillChanges(prev: Record<string, DimensionScore>, cur: Record<string, DimensionScore>): SkillChange[] {
  const out: SkillChange[] = [];
  for (const d of DIMENSIONS) {
    const p = prev[d.key];
    const c = cur[d.key];
    if (!p?.measured || !c?.measured) continue;
    out.push({ key: d.key, label: d.label, before: `${p.correct ?? 0} / ${p.n ?? 0}`, after: `${c.correct ?? 0} / ${c.n ?? 0}` });
  }
  return out;
}

export type GapChange = { code: string; title: string; before: number; after: number };

export function gapChanges(prev: ComparableResult["misconceptions"], cur: ComparableResult["misconceptions"]): GapChange[] {
  const map = new Map<string, GapChange>();
  for (const m of prev) map.set(m.code, { code: m.code, title: m.title, before: m.times, after: 0 });
  for (const m of cur) {
    const e = map.get(m.code);
    if (e) e.after = m.times;
    else map.set(m.code, { code: m.code, title: m.title, before: 0, after: m.times });
  }
  return [...map.values()].sort((a, b) => b.before + b.after - (a.before + a.after));
}
