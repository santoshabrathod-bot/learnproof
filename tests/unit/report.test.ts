import { describe, expect, it } from "vitest";
import { bandText, dimensionLabel, questionWord, rangeText, roundToFive } from "@/lib/report";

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
});
