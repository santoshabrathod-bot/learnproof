import { describe, expect, it } from "vitest";
import { buildInsight, type InsightInput } from "@/lib/insight";

const P = (code: string, final: number | null, status: "scored" | "insufficient" = "scored") =>
  ({ code, status, final, band: null }) as InsightInput["parameters"][number];
const base = (parameters: InsightInput["parameters"]): InsightInput => ({
  parameters, comparison: null, next: null, sprint: null, audience: "student", name: "Asha",
});

describe("buildInsight", () => {
  it("returns null with no scored skill", () => {
    expect(buildInsight(base([P("P1", null, "insufficient")]))).toBeNull();
  });
  it("names the strongest and weakest skills with their scores", () => {
    const r = buildInsight(base([P("P1", 85), P("P2", 70), P("P3", 68), P("P4", 72), P("P5", 58), P("P6", 56)]))!;
    expect(r.doing[0]).toContain("strong at remembering key facts (85)");
    expect(r.needs[0]).toContain("Solving problems on your own is improving");
    expect(r.why).toContain("without hints");
  });
  it("leaves out skills without evidence", () => {
    const r = buildInsight(base([P("P1", 85), P("P6", null, "insufficient"), P("P5", 50)]))!;
    expect(JSON.stringify(r)).not.toContain("on your own");
  });
  it("uses parent wording", () => {
    const r = buildInsight({ ...base([P("P1", 85), P("P6", 30)]), audience: "parent" })!;
    expect(r.doing[0]).toBe("Asha is strong at remembering key facts (85).");
    expect(r.needs[0]).toContain("Solving problems on their own is the best place");
  });
  it("reports gains and dips only when comparable", () => {
    const comparison = { comparable: true, reasons: [], coverage_match: 1, baseline_date: "x", days_between: 7,
      changes: { P1: { status: "improved", from: 70, to: 85, change: 15 }, P5: { status: "declined", from: 70, to: 58, change: -12 } } } as InsightInput["comparison"];
    const r = buildInsight({ ...base([P("P1", 85), P("P5", 58)]), comparison })!;
    expect(r.changes).toHaveLength(2);
    const r2 = buildInsight({ ...base([P("P1", 85), P("P5", 58)]), comparison: { ...comparison!, comparable: false } })!;
    expect(r2.changes).toHaveLength(0);
  });
  it("says a start is made when nothing is 60 or more", () => {
    expect(buildInsight(base([P("P1", 45), P("P2", 30)]))!.doing[0]).toContain("made a start");
  });
});
