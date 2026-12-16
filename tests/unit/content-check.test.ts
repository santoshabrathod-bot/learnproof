import { describe, expect, it } from "vitest";
import { checkDraft, normalizeDraft, parseDraft } from "@/lib/content-check";
import { EXAMPLES } from "@/lib/draft-examples";

const ladder = {
  title: "Savings: book then pen",
  expected_answer: "2/5",
  play: { problem: "Ravi spends 1/3 of his savings on a book and then 2/5 of what is left on a pen. What is left?" },
  steps: [
    { id: "final", text: "Give only your final answer.", marks: 3, answer: { type: "fraction", correct: "2/5", feedback: { right: "Solved alone.", wrong: "Not yet." } } },
    { id: "a", text: "What is 2/5 × 2/3?", marks: 1, show_if: { step: "final", correct: false }, answer: { type: "fraction", correct: "4/15", feedback: { right: "Yes.", wrong: "Try again." } } },
  ],
  hint_ladder: [{ step: "a", levels: ["Multiply the tops, then the bottoms."] }],
};
const clone = <T,>(v: T): T => JSON.parse(JSON.stringify(v));

describe("checkDraft", () => {
  it("accepts a well-formed ladder", () => {
    expect(checkDraft("unscaffold_ladder", ladder)).toEqual([]);
  });
  it("recomputes a product written in the step text", () => {
    const d = clone(ladder);
    d.steps[1].answer.correct = "4/10";
    expect(checkDraft("unscaffold_ladder", d).join()).toMatch(/not 4\/15/);
  });
  it("rejects hints that give away the answer", () => {
    const d = clone(ladder);
    d.hint_ladder[0].levels = ["The answer is 4/15."];
    expect(checkDraft("unscaffold_ladder", d).join()).toMatch(/gives away/);
  });
  it("rejects answer types the template does not use", () => {
    expect(checkDraft("brain_dump", ladder).join()).toMatch(/not used by brain_dump/);
  });
  it("needs the final step for a ladder and a valid reference", () => {
    const d = clone(ladder);
    d.steps[0].id = "first";
    d.steps[1].show_if = { step: "final", correct: false };
    const p = checkDraft("unscaffold_ladder", d).join();
    expect(p).toMatch(/show_if must name/);
    expect(p).toMatch(/id final/);
  });
  it("checks order tiles and the span index", () => {
    const dom = {
      title: "Chain of steps",
      expected_answer: "1/2",
      play: { problem: "Find 2/3 of 3/4 by building the chain of steps in order." },
      steps: [{ id: "chain", text: "Put the tiles in order.", marks: 3, answer: { type: "order", options: [{ id: "a", text: "x" }, { id: "b", text: "y" }, { id: "c", text: "z" }], correct: ["a", "b", "c"], feedback: { right: "Well done.", wrong: "Not yet." } } }],
    };
    expect(checkDraft("domino_chain", dom).join()).toMatch(/already in the right order/);
    dom.steps[0].answer.options.reverse();
    expect(checkDraft("domino_chain", dom)).toEqual([]);
    const myth = { title: "Spot the glitch", expected_answer: "x", play: { parts: [{ t: "A" }, { t: "B", pick: true }, { t: "C" }] }, steps: [{ id: "p", text: "Tap the glitch.", marks: 1, answer: { type: "span", correct: 0, feedback: { right: "Well done.", wrong: "Not yet." } } }] };
    expect(checkDraft("mythbuster", myth).join()).toMatch(/tappable part/);
  });
  it("requires full credit on some option of a branching choice", () => {
    const m = {
      title: "Juice stall",
      expected_answer: "1/2",
      play: { problem: "A jug needs 3/4 litre of juice and a customer wants 2/3 of a jug. Decide." },
      steps: [{ id: "plan", text: "How will you work it out?", marks: 2, answer: { type: "mcq", options: [{ id: "a", credit: 0, text: "Add", feedback: "No, adding gives too much." }, { id: "b", credit: 0.5, text: "Multiply", feedback: "Close enough here." }] } }],
    };
    expect(checkDraft("mission_simulator", m).join()).toMatch(/no option has full credit/);
  });
});

describe("parseDraft", () => {
  it("reads JSON inside a code fence", () => {
    expect(parseDraft('```json\n{"title":"x"}\n```')).toEqual({ title: "x" });
  });
  it("returns null for text without JSON", () => {
    expect(parseDraft("sorry")).toBeNull();
  });
});

describe("worked examples in the AI prompt", () => {
  for (const [template, ex] of Object.entries(EXAMPLES)) {
    it(`${template} example passes the checker as written`, () => {
      expect(checkDraft(template, ex)).toEqual([]);
    });
    it(`${template} example still passes after repair`, () => {
      expect(checkDraft(template, normalizeDraft(ex))).toEqual([]);
    });
  }
});

describe("normalizeDraft", () => {
  it("repairs the slips seen in real replies", () => {
    for (const [template, ex] of Object.entries(EXAMPLES)) {
      const broken = clone(ex) as Record<string, unknown>;
      delete broken.expected_answer;
      for (const st of broken.steps as Record<string, unknown>[]) {
        const a = st.answer as Record<string, unknown>;
        delete a.type; // answer type left out
        if (!Array.isArray(a.options) || !(a.options as Record<string, unknown>[]).every((o) => "credit" in o)) delete a.feedback; // feedback left out
        if (a.correct !== undefined && !Array.isArray(a.correct) && template === "sniper_mode") a.type = "text";
      }
      broken.hint_ladder = [{ step: "nope", levels: ["Look again at this."] }, { step: "dump", levels: [] }];
      const fixed = normalizeDraft(broken);
      const problems = checkDraft(template, fixed).filter((p) => !/answer type|index_set|tappable|unit/.test(p));
      expect(problems.filter((p) => /expected answer|feedback|hint ladder/.test(p))).toEqual([]);
    }
  });
  it("reads feedback written as one string and an expected answer from the last step", () => {
    const d = normalizeDraft({ title: "A fine title", play: { problem: "A problem that is long enough to pass." }, steps: [{ id: "final", text: "Pick one.", marks: 1, answer: { type: "mcq", options: [{ id: "a", text: "Yes" }, { id: "b", text: "No" }], correct: "a", feedback: "Right answer here" } }] });
    expect(d.expected_answer).toBe("Yes");
    expect(checkDraft("unscaffold_ladder", d)).toEqual([]);
  });
  it("does not invent a missing answer", () => {
    const d = normalizeDraft({ title: "A fine title", play: { problem: "A problem that is long enough to pass." }, steps: [{ id: "final", text: "Pick one.", marks: 1, answer: { type: "mcq", options: [{ id: "a", text: "Yes" }, { id: "b", text: "No" }] } }] });
    expect(checkDraft("unscaffold_ladder", d).join()).toMatch(/correct is not one of the options/);
  });
});
