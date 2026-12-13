// Pure helpers for showing assessment results. No data access here, so they are unit tested.

export const DIMENSIONS = [
  { key: "concept_clarity", label: "Concept clarity", hint: "Understands what the idea means" },
  { key: "recall", label: "Recall", hint: "Remembers the rule or fact" },
  { key: "comprehension", label: "Comprehension", hint: "Reads and interprets a problem" },
  { key: "reasoning", label: "Reasoning", hint: "Explains why, without calculating" },
  { key: "application", label: "Application", hint: "Uses the idea in a new situation" },
  { key: "independent_execution", label: "Independent execution", hint: "Works it out alone, with no options to choose from" },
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
