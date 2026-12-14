import { describe, expect, it } from "vitest";
import {
  bandText,
  dimensionLabel,
  friendlyBandText,
  gapEvidence,
  gapPriority,
  overallEvidence,
  questionWord,
  rangeText,
  roundToFive,
  skillEvidence,
  skillSignal,
} from "@/lib/report";

describe("report helpers", () => {
  it("rounds a point score to the nearest 5", () => {
    expect(roundToFive(72.5)).toBe(75);
    expect(roundToFive(71)).toBe(70);
    expect(roundToFive(0)).toBe(0);
    expect(roundToFive(100)).toBe(100);
  });
  it("formats a range with whole numbers", () => {
    expect(rangeText(54.6, 88.2)).toBe("55 to 88");
  });
  it("shows one band when the range sits inside it", () => {
    expect(bandText({ band: "Strong competency", band_low: "Strong competency", band_high: "Strong competency" })).toBe("Strong competency");
  });
  it("shows the span when the range crosses bands", () => {
    expect(bandText({ band: "Strong competency", band_low: "Functional understanding", band_high: "Advanced competency" })).toBe(
      "Functional understanding to Advanced competency",
    );
  });
  it("labels dimensions and counts questions", () => {
    expect(dimensionLabel("independent_execution")).toBe("Independent execution");
    expect(dimensionLabel("unknown")).toBe("unknown");
    expect(questionWord(1)).toBe("1 question");
    expect(questionWord(12)).toBe("12 questions");
  });

  it("rates overall evidence by question count and range width", () => {
    expect(overallEvidence(8, 38, 12)).toBe("limited");
    expect(overallEvidence(40, 60, 12)).toBe("moderate");
    expect(overallEvidence(50, 60, 12)).toBe("strong");
    expect(overallEvidence(50, 60, 6)).toBe("limited");
  });
  it("rates a skill by how many questions measured it", () => {
    expect(skillEvidence(2)).toBe("limited");
    expect(skillEvidence(4)).toBe("moderate");
    expect(skillEvidence(8)).toBe("strong");
  });
  it("describes a skill signal without a percentage", () => {
    expect(skillSignal(2, 2)).toBe("secure");
    expect(skillSignal(1, 2)).toBe("mixed");
    expect(skillSignal(0, 2)).toBe("support");
    expect(skillSignal(0, 0)).toBe("support");
  });
  it("ranks learning gaps by how often they appear", () => {
    expect(gapPriority(3).level).toBe("high");
    expect(gapPriority(2).level).toBe("medium");
    expect(gapPriority(1).level).toBe("watch");
    expect(gapEvidence(1)).toBe("Early signal");
    expect(gapEvidence(3)).toBe("Stronger evidence");
  });
  it("uses friendly names for default bands and keeps custom ones", () => {
    expect(friendlyBandText({ band: "Emerging", band_low: "Foundational gap", band_high: "Emerging" })).toBe(
      "Core ideas need support to Starting to understand",
    );
    expect(friendlyBandText({ band: "Custom", band_low: "Custom", band_high: "Custom" })).toBe("Custom");
  });
});

import { parentPoints, reassessmentDates, strategyFor } from "@/lib/report";
describe("parent and plan helpers", () => {
  it("only reports what was measured", () => {
    const p = parentPoints({ recall: { measured: true, weight: 10, n: 2, correct: 2 }, reasoning: { measured: false, weight: 20 } }, []);
    expect(p.secure).toHaveLength(1);
    expect(p.support).toHaveLength(0);
  });
  it("falls back to teach-back for unknown patterns", () => {
    expect(strategyFor("zzz").name).toBe("Teach-back");
  });
  it("dates follow the intervals", () => {
    const d = reassessmentDates(new Date("2026-12-13T00:00:00Z"), [3, 7, 30]);
    expect(d[2].toISOString().slice(0, 10)).toBe("2027-01-12");
  });
});

import { checkFeedback } from "@/lib/feedback-check";
describe("feedback check", () => {
  const src = ["Work out 2/5 × 3/7", "5/12", "6/35", "2 × 3 = 6", "5 × 7 = 35"];
  it("accepts feedback that only uses known numbers", () => {
    expect(checkFeedback("You added the tops and bottoms to get 5/12. Multiply 2 × 3 = 6 and 5 × 7 = 35 to get 6/35.", src).ok).toBe(true);
  });
  it("rejects invented numbers, scoring talk and empty text", () => {
    expect(checkFeedback("The answer is 7/12, so you were close to the right answer here.", src).ok).toBe(false);
    expect(checkFeedback("Your score shows you should try 6/35 again with care.", src).ok).toBe(false);
    expect(checkFeedback("ok", src).ok).toBe(false);
  });
});

import { compareResults, gapChanges, skillChanges } from "@/lib/report";
describe("comparing results", () => {
  const base = { created_at: "2026-12-13T00:00:00Z", dimension_scores: {}, misconceptions: [] };
  it("claims improvement only when the ranges do not overlap", () => {
    const prev = { ...base, overall_score: 25, overall_low: 8, overall_high: 38 };
    expect(compareResults(prev, { ...base, created_at: "2026-12-20T00:00:00Z", overall_score: 80, overall_low: 60, overall_high: 92 }).verdict).toBe("improved");
    expect(compareResults(prev, { ...base, overall_score: 45, overall_low: 30, overall_high: 60 }).verdict).toBe("unclear");
    expect(compareResults({ ...prev, overall_low: 60, overall_high: 90 }, { ...base, overall_score: 20, overall_low: 5, overall_high: 40 }).verdict).toBe("lower");
  });
  it("counts days between assessments", () => {
    const prev = { ...base, overall_score: 25, overall_low: 8, overall_high: 38 };
    expect(compareResults(prev, { ...base, created_at: "2026-12-20T00:00:00Z", overall_score: 30, overall_low: 10, overall_high: 45 }).days).toBe(7);
  });
  it("lists gaps that appeared, stayed or went away", () => {
    const g = gapChanges([{ code: "a", title: "A", times: 2 }], [{ code: "b", title: "B", times: 1 }]);
    expect(g.find((x) => x.code === "a")).toMatchObject({ before: 2, after: 0 });
    expect(g.find((x) => x.code === "b")).toMatchObject({ before: 0, after: 1 });
  });
  it("compares only skills measured both times", () => {
    const s = skillChanges({ recall: { measured: true, weight: 1, n: 2, correct: 1 } }, { recall: { measured: true, weight: 1, n: 2, correct: 2 }, reasoning: { measured: true, weight: 1, n: 2, correct: 1 } });
    expect(s).toHaveLength(1);
    expect(s[0]).toMatchObject({ before: "1 / 2", after: "2 / 2" });
  });
});
