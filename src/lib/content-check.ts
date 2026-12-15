// Deterministic checks for workout content, including content written by a model.
// Pure, so it is unit tested. A draft that fails any check is never stored.

export const GEN_PROMPT_VERSION = "gen-v1";

type Json = Record<string, unknown>;
export type Draft = {
  title?: unknown;
  expected_answer?: unknown;
  play?: unknown;
  steps?: unknown;
  hint_ladder?: unknown;
};

const ALLOWED: Record<string, string[]> = {
  sniper_mode: ["index_set", "fraction", "text"],
  mythbuster: ["span", "mcq", "fraction", "text"],
  domino_chain: ["order", "mcq", "fraction"],
  mission_simulator: ["mcq", "fraction"],
  brain_dump: ["recall"],
  unscaffold_ladder: ["fraction", "text", "mcq"],
};
const NEEDS_PARTS = new Set(["sniper_mode", "mythbuster"]);
const FRACTION = /^\s*\d{1,4}\s*(?:\/\s*[1-9]\d{0,3})?\s*$/;

const obj = (v: unknown): v is Json => typeof v === "object" && v !== null && !Array.isArray(v);
const str = (v: unknown, min = 1, max = 400): v is string => typeof v === "string" && v.trim().length >= min && v.length <= max;

function value(f: string): number | null {
  if (!FRACTION.test(f)) return null;
  const [n, d] = f.split("/").map((x) => Number(x.trim()));
  return d === undefined ? n : n / d;
}

// Recomputes "a/b × c/d" written in a step's own text and compares it with the stored fraction answer.
function recomputeProblem(text: string, correct: string): string | null {
  const m = text.match(/(\d+)\s*\/\s*(\d+)\s*(?:×|x|\*)\s*(\d+)\s*\/\s*(\d+)/);
  if (!m) return null;
  const [a, b, c, d] = m.slice(1).map(Number);
  if (b === 0 || d === 0) return "a denominator is zero";
  const want = (a * c) / (b * d);
  const got = value(correct);
  if (got === null) return null;
  return Math.abs(got - want) < 1e-9 ? null : `step says ${a}/${b} × ${c}/${d} but the stored answer ${correct} is not ${a * c}/${b * d}`;
}

export function checkDraft(template: string, draft: Draft): string[] {
  const p: string[] = [];
  const allowed = ALLOWED[template];
  if (!allowed) return ["unknown template"];
  if (!str(draft.title, 5, 120)) p.push("title must be 5 to 120 characters");
  if (!str(draft.expected_answer, 1, 200)) p.push("expected answer is missing");
  const play = obj(draft.play) ? draft.play : null;
  if (!play) p.push("play section is missing");
  const parts = play && Array.isArray(play.parts) ? (play.parts as unknown[]) : null;
  if (NEEDS_PARTS.has(template)) {
    if (!parts || parts.length < 3 || !parts.every((x) => obj(x) && str(x.t, 1, 300))) p.push("play.parts must list at least 3 text parts");
  } else if (!play || !str(play.problem, 20, 600)) p.push("play.problem must be 20 to 600 characters");
  if (!Array.isArray(draft.steps) || draft.steps.length < 1 || draft.steps.length > 6) return [...p, "needs 1 to 6 steps"];

  const ids: string[] = [];
  let total = 0;
  const answers = new Map<string, string>();
  for (const raw of draft.steps as unknown[]) {
    if (!obj(raw)) {
      p.push("a step is not an object");
      continue;
    }
    const id = typeof raw.id === "string" ? raw.id : "";
    const at = `step ${id || "?"}`;
    if (!/^[a-z0-9_]{1,20}$/.test(id)) p.push(`${at}: id must be lowercase letters, digits or underscore`);
    if (ids.includes(id)) p.push(`${at}: duplicate id`);
    if (!str(raw.text, 5, 300)) p.push(`${at}: text is missing`);
    const marks = Number(raw.marks);
    if (!(marks > 0 && marks <= 6)) p.push(`${at}: marks must be above 0 and at most 6`);
    else if (!(raw.show_if && obj(raw.show_if))) total += marks;
    if (raw.requires !== undefined && !(typeof raw.requires === "string" && ids.includes(raw.requires))) p.push(`${at}: requires must name an earlier step`);
    if (raw.show_if !== undefined) {
      const s = obj(raw.show_if) ? raw.show_if.step : undefined;
      if (!(typeof s === "string" && ids.includes(s))) p.push(`${at}: show_if must name an earlier step`);
    }
    ids.push(id);
    const a = obj(raw.answer) ? raw.answer : null;
    if (!a) {
      p.push(`${at}: answer is missing`);
      continue;
    }
    const type = String(a.type);
    if (!allowed.includes(type)) {
      p.push(`${at}: answer type ${type} is not used by ${template}`);
      continue;
    }
    const fb = obj(a.feedback) ? a.feedback : null;
    const options = Array.isArray(a.options) ? (a.options as unknown[]).filter(obj) : [];
    const optIds = options.map((o) => String(o.id));
    const perOption = options.length > 0 && options.every((o) => "credit" in o);
    if (!perOption && !(fb && str(fb.right, 3, 300) && str(fb.wrong, 3, 300))) p.push(`${at}: feedback needs right and wrong text`);
    if (type === "fraction") {
      if (typeof a.correct !== "string" || value(a.correct) === null) p.push(`${at}: correct must be a fraction like 3/4`);
      else {
        answers.set(id, a.correct);
        const r = recomputeProblem(String(raw.text), a.correct);
        if (r) p.push(`${at}: ${r}`);
      }
    } else if (type === "mcq") {
      if (options.length < 2 || options.length > 5 || new Set(optIds).size !== optIds.length || !options.every((o) => str(o.text, 1, 200))) p.push(`${at}: needs 2 to 5 options with unique ids and text`);
      else if (perOption) {
        if (!options.every((o) => typeof o.credit === "number" && o.credit >= 0 && o.credit <= 1 && str(o.feedback, 3, 300))) p.push(`${at}: every option needs a credit from 0 to 1 and a consequence`);
        if (!options.some((o) => o.credit === 1)) p.push(`${at}: no option has full credit`);
      } else if (!optIds.includes(String(a.correct))) p.push(`${at}: correct is not one of the options`);
    } else if (type === "order") {
      const c = Array.isArray(a.correct) ? (a.correct as unknown[]).map(String) : [];
      if (options.length < 3 || options.length > 8 || c.length !== options.length || [...c].sort().join() !== [...optIds].sort().join() || new Set(optIds).size !== optIds.length) p.push(`${at}: correct must list every tile once`);
      else if (c.join() === optIds.join()) p.push(`${at}: tiles are listed already in the right order`);
    } else if (type === "span") {
      const idx = Number(a.correct);
      const part = parts && Number.isInteger(idx) ? parts[idx] : undefined;
      if (!(obj(part) && part.pick === true)) p.push(`${at}: correct must be the index of a tappable part`);
    } else if (type === "index_set") {
      const c = Array.isArray(a.correct) ? (a.correct as unknown[]) : [];
      if (c.length < 1 || !c.every((i) => Number.isInteger(i) && parts && obj(parts[i as number]) && (parts[i as number] as Json).pick === true)) p.push(`${at}: correct must list tappable part indexes`);
      if (!(play && Array.isArray(play.units) && typeof a.unit === "string" && (play.units as unknown[]).includes(a.unit))) p.push(`${at}: unit must be one of play.units`);
    } else if (type === "recall") {
      const g = Array.isArray(a.groups) ? (a.groups as unknown[]) : [];
      if (g.length < 3 || g.length > 12 || !g.every((x) => Array.isArray(x) && x.length > 0 && x.every((t) => str(t, 3, 40)))) p.push(`${at}: groups need 3 to 12 lists of terms of at least 3 letters`);
    } else if (type === "text") {
      if (!Array.isArray(a.accepted) || a.accepted.length < 1) p.push(`${at}: accepted answers are missing`);
    }
  }
  if (total > 10) p.push("main steps add up to more than 10 marks");
  if (ids.length > 0 && total <= 0) p.push("no main step carries marks");

  const ladder = Array.isArray(draft.hint_ladder) ? (draft.hint_ladder as unknown[]) : [];
  for (const h of ladder) {
    if (!obj(h) || typeof h.step !== "string" || !ids.includes(h.step) || !Array.isArray(h.levels) || h.levels.length < 1 || h.levels.length > 3 || !h.levels.every((l) => str(l, 3, 200))) {
      p.push("hint ladder entries need a known step and 1 to 3 hint texts");
      continue;
    }
    for (const l of h.levels as string[]) {
      const ans = answers.get(h.step);
      if (ans && l.replace(/\s+/g, "").includes(ans.replace(/\s+/g, ""))) p.push(`a hint on ${h.step} gives away the answer ${ans}`);
    }
  }
  if (template === "unscaffold_ladder" && !ids.some((i) => i === "final")) p.push("the ladder needs a step with id final that is tried without scaffolding");
  return p;
}

// Pulls the first JSON object out of a model reply, tolerating code fences.
export function parseDraft(text: string): Draft | null {
  const start = text.indexOf("{");
  const end = text.lastIndexOf("}");
  if (start < 0 || end <= start) return null;
  try {
    const v = JSON.parse(text.slice(start, end + 1));
    return obj(v) ? (v as Draft) : null;
  } catch {
    return null;
  }
}
