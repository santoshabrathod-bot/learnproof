import { describe, expect, it } from "vitest";
import { checkDraft, normalizeDraft } from "@/lib/content-check";
import { EXAMPLES } from "@/lib/draft-examples";
import { duplicateProblems, evidenceProblems, parseCritique, parsePlan, qualityProblems, windowAround, type Concept } from "@/lib/draft-quality";

const fb = (right: string, wrong: string) => ({ right, wrong });
// Excerpts of a Class 7 Maths "Congruence" chapter, as read from a scan.
const MATERIAL = `CONGRUENCE OF PLANE FIGURES The easiest test to determine whether two plane figures are congruent or not is to place them over each other. If both the figures cover each other completely, they are congruent. CONGRUENCE OF LINE SEGMENTS
PQ is 4 cm and XY is 6.4 cm. XY covers PQ but PQ does not cover XY, so they are not congruent. As these criteria fix the shape and size of a triangle, these are the criteria on which the congruence of two triangles depends. SSS SAS ASA RHS.
Fig. 12.10 shows six rectangles on page 189.`;

const MYTH: Concept = { name: "Congruent figures must cover each other both ways", rule: "Two figures are congruent only if each completely covers the other.", misconception: "If one segment covers the other it is enough.", hook: "Matching a new pencil to an old one", evidence: "If both the figures cover each other completely, they are congruent." };
const mythItem = {
  title: "Does covering one way prove congruent?",
  expected_answer: "Both must cover each other, so a longer segment is not congruent to a shorter one",
  play: { parts: [{ t: "Meera lays a 4 cm pencil on a 6.4 cm ruler edge and says: " }, { t: "the ruler edge covers my pencil completely, so the two are congruent", pick: true }, { t: ". She is sure because nothing of the pencil sticks out." }] },
  steps: [
    { id: "phrase", text: "Tap the part of Meera's claim that does not hold.", marks: 1, retry: true, answer: { type: "span", correct: 1, feedback: fb("Yes, that is the faulty reasoning.", "Not that part. Look for the reason she gives for congruent.") } },
    { id: "reason", text: "Why does her test not prove the two are congruent?", marks: 2, retry: true, requires: "phrase", answer: { type: "mcq", options: [{ id: "a", text: "The pencil must also cover the ruler edge, and it cannot" }, { id: "b", text: "A pencil can never be congruent to a ruler" }, { id: "c", text: "Congruent figures need the same colour as well" }], correct: "a", feedback: fb("Right. Both figures must cover each other completely.", "Think about whether the pencil would cover the whole ruler edge.") } },
    { id: "patch", text: "Which fix makes her claim true?", marks: 2, requires: "reason", answer: { type: "mcq", options: [{ id: "a", text: "Say they are congruent only if each covers the other, i.e. equal length" }, { id: "b", text: "Say the longer one is congruent to the shorter one" }, { id: "c", text: "Say they are congruent if they are both straight" }], correct: "a", feedback: fb("Yes: congruent segments have equal length.", "Check each sentence against: do both cover each other?") } },
  ],
  hint_ladder: [{ step: "reason", levels: ["Turn it around: would the pencil cover the full ruler edge?"] }],
};

const MISSION: Concept = { name: "Which three measurements fix a triangle", rule: "SSS, SAS or ASA fix the shape and size of a triangle.", misconception: "Three angles are enough to copy a triangle.", hook: "Cutting a matching flag for sports day", evidence: "As these criteria fix the shape and size of a triangle, these are the criteria on which the congruence of two triangles depends." };
const missionItem = {
  title: "Cut a matching sports-day flag",
  expected_answer: "Copy two sides and the angle between them",
  play: { problem: "The first triangular flag has sides of 30 cm and 40 cm with a right angle between them. You must cut a second flag exactly the same size from new cloth, but you can only measure and copy a few things from the first flag." },
  steps: [
    { id: "plan", text: "Which measurements will you copy so the new flag is congruent?", marks: 2, answer: { type: "mcq", options: [{ id: "a", credit: 0, text: "All three angles only", feedback: "The new flag would have the same shape, but it could come out bigger or smaller." }, { id: "b", credit: 1, text: "Two sides and the angle between them", feedback: "Yes. Two sides and the angle between them fix the triangle (SAS)." }, { id: "c", credit: 0.5, text: "Two sides, any angle you like", feedback: "The sides alone leave the angle free, so the flag can open wider or narrower." }] } },
    { id: "calc", text: "You copy 30 cm, 40 cm and the right angle between them. What do you now know about the third side?", marks: 2, show_if: { step: "plan", chose: "b" }, answer: { type: "mcq", options: [{ id: "a", text: "It is already fixed, it matches the first flag" }, { id: "b", text: "You must measure it too" }], correct: "a", feedback: fb("Yes, SAS fixes the whole triangle.", "Once SAS is copied, the triangle cannot change, so the third side is fixed.") } },
    { id: "sense", text: "Your first choice left the flag able to change size or shape. Which fact tells you so?", marks: 1, retry: true, show_if: { step: "plan", chose: ["a", "c"] }, answer: { type: "mcq", options: [{ id: "a", credit: 0, text: "Angles alone fix a triangle", feedback: "Not so: equal angles still allow smaller or larger copies." }, { id: "b", credit: 1, text: "Only SSS, SAS or ASA fix a triangle", feedback: "Right, those are the combinations that fix it." }] } },
    { id: "calc2", text: "So what should you copy instead?", marks: 1, requires: "sense", show_if: { step: "plan", chose: ["a", "c"] }, answer: { type: "mcq", options: [{ id: "a", text: "Two sides and the angle between them" }, { id: "b", text: "Only the three angles" }], correct: "a", feedback: fb("Yes, that is SAS.", "Angles alone do not fix the size.") } },
  ],
  hint_ladder: [],
};

describe("quality gate accepts strong items", () => {
  it("MythBuster on covering both ways", () => {
    expect(checkDraft("mythbuster", normalizeDraft(mythItem))).toEqual([]);
    expect(qualityProblems("mythbuster", mythItem)).toEqual([]);
    expect(evidenceProblems(MYTH, MATERIAL, mythItem)).toEqual([]);
  });
  it("Mission Simulator on SAS", () => {
    expect(checkDraft("mission_simulator", normalizeDraft(missionItem))).toEqual([]);
    expect(qualityProblems("mission_simulator", missionItem)).toEqual([]);
    expect(evidenceProblems(MISSION, MATERIAL, missionItem)).toEqual([]);
  });
  it("the six built-in examples still pass", () => {
    for (const [t, ex] of Object.entries(EXAMPLES)) expect(qualityProblems(t, ex), t).toEqual([]);
  });
});

describe("quality gate rejects the weak drafts that were really produced", () => {
  it("generic brain dump title", () => {
    const d = { title: "Congruence words dump", steps: [{ id: "dump", text: "Type what you remember.", marks: 4, answer: { type: "recall", groups: [["same shape"], ["same size"], ["cover"]] } }], play: { problem: "You have 60 seconds. Type every word you remember." } };
    expect(qualityProblems("brain_dump", d).join()).toMatch(/generic/);
  });
  it("sniper whose decoys are page and figure numbers", () => {
    const d = { title: "Find the rectangle twin", play: { parts: [{ t: "Fig. " }, { t: "12.10", pick: true }, { t: " shows six rectangles. It is printed on page " }, { t: "189", pick: true }, { t: ". Look at one." }] }, steps: [{ id: "read", text: "Tap the parts that do not help.", marks: 2, answer: { type: "index_set" } }] };
    expect(qualityProblems("sniper_mode", d).join()).toMatch(/page, figure or bare number|too short/);
  });
  it("yes/no choice", () => {
    const d = { title: "Are the two segments congruent here", play: { problem: "x" }, steps: [{ id: "a", text: "Are 4 cm and 6.4 cm segments congruent?", marks: 2, answer: { type: "mcq", options: [{ id: "a", text: "Yes" }, { id: "b", text: "No" }], correct: "b" } }] };
    expect(qualityProblems("mythbuster", d).join()).toMatch(/yes\/no/);
  });
  it("right option much longer, all-of-the-above", () => {
    const d = { title: "Pick the true statement now", play: { problem: "x" }, steps: [{ id: "a", text: "Which statement about congruence is true?", marks: 2, answer: { type: "mcq", options: [{ id: "a", text: "Figures that cover each other completely after placing one over the other are congruent figures" }, { id: "b", text: "Only squares" }, { id: "c", text: "None of the above" }], correct: "a" } }] };
    const r = qualityProblems("mythbuster", d).join();
    expect(r).toMatch(/longer/);
    expect(r).toMatch(/none of the above|all\/none/i);
  });
  it("a book sentence copied as the item", () => {
    const d = { play: { problem: "If both the figures cover each other completely, they are congruent." }, steps: [] };
    expect(evidenceProblems(MYTH, MATERIAL, d).join()).toMatch(/repeats the book/);
  });
  it("evidence not in the material", () => {
    expect(evidenceProblems({ ...MYTH, evidence: "Triangles with equal perimeters are always congruent to each other." }, MATERIAL, {}).join()).toMatch(/not in the material/);
  });
  it("near duplicate", () => {
    expect(duplicateProblems(mythItem, [{ title: "Does covering one way prove congruent?", text: "" }]).join()).toMatch(/already exists/);
    expect(duplicateProblems(mythItem, [{ title: "Covering test", text: "Meera lays a pencil on a ruler edge and says the ruler edge covers my pencil completely so the two are congruent nothing of the pencil sticks out" }]).join()).toMatch(/too close/);
    expect(duplicateProblems(missionItem, [{ title: "Covering test", text: "Meera lays a pencil on a ruler edge" }])).toEqual([]);
  });
});

describe("plan and critic parsing", () => {
  it("drops concepts missing fields and remaps assignments", () => {
    const p = parsePlan(JSON.stringify({ concepts: [{ name: "x" }, { ...MYTH }], assignments: { mythbuster: 1, brain_dump: 0 } }));
    expect(p?.concepts.length).toBe(1);
    expect(p?.assignments).toEqual({ mythbuster: 0 });
  });
  it("critic passes only with no low score and 17+", () => {
    const mk = (s: number[]) => parseCritique(JSON.stringify({ scores: { tests_understanding: s[0], interesting: s[1], clear: s[2], distractors: s[3], needs_material: s[4] }, note: "n" }));
    expect(mk([4, 4, 4, 3, 4])?.verdict).toBe("pass");
    expect(mk([5, 5, 5, 5, 2])?.verdict).toBe("fail");
    expect(mk([3, 3, 3, 3, 3])?.verdict).toBe("fail");
  });
  it("window finds the evidence", () => {
    expect(windowAround(MATERIAL, MISSION.evidence, 50)).toContain("criteria fix the shape");
  });
});
