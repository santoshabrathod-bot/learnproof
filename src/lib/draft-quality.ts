// Quality gate for AI-drafted practice items. checkDraft (content-check.ts) only proves an item is well formed; these checks
// reject items that are well formed but weak: trivial, generic, copied from the book, duplicated, or built on a concept the
// material does not really contain. Pure, so it is unit tested. Fewer strong items is better than six weak ones.

import type { Draft } from "@/lib/content-check";

type Json = Record<string, unknown>;
const obj = (v: unknown): v is Json => typeof v === "object" && v !== null && !Array.isArray(v);

export type Concept = {
  name: string; // the idea being tested, e.g. "Congruent segments must cover each other both ways"
  rule: string; // the fact or rule, in one sentence
  misconception: string; // the believable wrong idea a pupil holds
  hook: string; // a real-life situation a 12-year-old knows
  evidence: string; // an exact sentence or two copied from the material that states the rule
  figure_ids?: string[]; // captured figures of the material that belong with this concept
};

export type Critique = { scores: Record<string, number>; verdict: "pass" | "fail"; note: string };

const norm = (s: string) => s.toLowerCase().replace(/[^\p{L}\p{N}\s]/gu, " ").replace(/\s+/g, " ").trim();
const STOP = new Set("the a an of to is are was were and or in on at it its this that these those for with as by be can do does you your we they he she which what how why when if then so than not no".split(" "));
const tokens = (s: string) => new Set(norm(s).split(" ").filter((w) => w.length > 2 && !STOP.has(w)));
export function jaccard(a: string, b: string): number {
  const x = tokens(a), y = tokens(b);
  if (x.size === 0 || y.size === 0) return 0;
  let n = 0;
  for (const t of x) if (y.has(t)) n++;
  return n / (x.size + y.size - n);
}

// Text a pupil reads in the item (scenario, claim, step questions, option texts).
export function itemText(draft: Draft): string {
  const bits: string[] = [];
  const play = obj(draft.play) ? draft.play : {};
  if (typeof play.problem === "string") bits.push(play.problem);
  if (Array.isArray(play.parts)) bits.push((play.parts as unknown[]).map((p) => (obj(p) ? String(p.t ?? "") : "")).join(" "));
  for (const s of Array.isArray(draft.steps) ? (draft.steps as unknown[]) : []) {
    if (!obj(s)) continue;
    bits.push(String(s.text ?? ""));
    const a = obj(s.answer) ? s.answer : {};
    for (const o of Array.isArray(a.options) ? (a.options as unknown[]) : []) if (obj(o)) bits.push(String(o.text ?? ""));
  }
  return bits.join(" ");
}

export function playText(draft: Draft): string {
  const play = obj(draft.play) ? draft.play : {};
  return `${typeof play.problem === "string" ? play.problem : ""} ${Array.isArray(play.parts) ? (play.parts as unknown[]).map((x) => (obj(x) ? String(x.t ?? "") : "")).join(" ") : ""}`;
}

const GENERIC_TITLE = /^(quiz|question|practice|worksheet|exercise|test|revision|words? dump|brain dump|myth ?buster|sniper|mission|ladder|domino)( \d+)?$/i;
const SMALL_TALK = /\b(all|none) of the above\b|\bboth (a|b) and (b|c)\b/i;
const YESNO = new Set(["yes", "no", "true", "false", "correct", "incorrect"]);

export function qualityProblems(template: string, draft: Draft): string[] {
  const p: string[] = [];
  const title = typeof draft.title === "string" ? draft.title.trim() : "";
  if (title.split(/\s+/).length < 3 || GENERIC_TITLE.test(title) || /\b(words? dump|quiz|worksheet)\b/i.test(title)) p.push("the title is generic: it should name the idea or the situation");
  const steps = (Array.isArray(draft.steps) ? (draft.steps as unknown[]) : []).filter(obj);
  const main = steps.filter((s) => !obj(s.show_if) || template === "mission_simulator");
  const play = obj(draft.play) ? draft.play : {};

  for (const s of main) {
    const id = String(s.id);
    const text = String(s.text ?? "");
    const a = obj(s.answer) ? s.answer : {};
    if (text.trim().length < 18 && a.type !== "recall") p.push(`step ${id}: the question is too short to test anything`);
    const options = (Array.isArray(a.options) ? (a.options as unknown[]) : []).filter(obj);
    if (a.type === "mcq" || a.type === "order") {
      const optTexts = options.map((o) => String(o.text ?? "").trim());
      if (a.type === "mcq" && optTexts.length > 0 && optTexts.every((t) => YESNO.has(norm(t)))) p.push(`step ${id}: a yes/no choice can be guessed; ask for the reason or the case`);
      if (optTexts.some((t) => SMALL_TALK.test(t))) p.push(`step ${id}: "all/none of the above" options are not allowed`);
      if (new Set(optTexts.map(norm)).size !== optTexts.length) p.push(`step ${id}: two options say the same thing`);
      if (a.type === "mcq" && optTexts.length >= 3 && optTexts.some((t) => t.length < 3)) p.push(`step ${id}: an option is too short`);
      if (a.type === "mcq" && optTexts.length >= 3) {
        const good = options.filter((o) => String(o.id) === String(a.correct) || o.credit === 1).map((o) => String(o.text ?? "").length);
        const others = options.filter((o) => String(o.id) !== String(a.correct) && o.credit !== 1).map((o) => String(o.text ?? "").length);
        const avgOthers = others.length ? others.reduce((x, y) => x + y, 0) / others.length : 0;
        if (good.length === 1 && avgOthers > 0 && good[0] > avgOthers * 2 + 12) p.push(`step ${id}: the right option is much longer than the others, so it can be spotted without thinking`);
      }
      // wrong options should have a reason attached
      if (options.length && options.every((o) => "credit" in o) && options.filter((o) => o.credit === 0).some((o) => String(o.feedback ?? "").trim().length < 12)) p.push(`step ${id}: a wrong option needs a real consequence, not a one-word reply`);
    }
  }

  if (template === "sniper_mode") {
    const parts = (Array.isArray(play.parts) ? (play.parts as unknown[]) : []).filter(obj);
    const picks = parts.filter((x) => x.pick === true).map((x) => String(x.t ?? ""));
    if (parts.map((x) => String(x.t ?? "")).join("").length < 90) p.push("sniper: the passage is too short to hide a distractor in");
    if (picks.length < 2) p.push("sniper: needs at least two tappable distractors");
    if (picks.some((t) => /^\s*(fig(ure)?\.?|page|pg|table|example|exercise|chapter|section)\b/i.test(t) || /^\s*[\d.]+\s*$/.test(t))) p.push("sniper: a tappable part is a page, figure or bare number, not a believable distractor");
    if (picks.length >= parts.length - 2) p.push("sniper: almost everything is tappable");
  }
  if (template === "brain_dump") {
    const g = steps.flatMap((s) => (obj(s.answer) && Array.isArray(s.answer.groups) ? (s.answer.groups as unknown[]) : []));
    if (g.length < 5) p.push("brain dump: needs at least five idea groups");
    const flat = g.flatMap((x) => (Array.isArray(x) ? x.map(String) : []));
    if (flat.some((t) => /^(the|and|figure|page|chapter|example|exercise)$/i.test(t.trim()))) p.push("brain dump: a listed term is not a real idea of the chapter");
  }
  if (template === "mythbuster") {
    const parts = (Array.isArray(play.parts) ? (play.parts as unknown[]) : []).filter(obj);
    const claim = parts.filter((x) => x.pick === true).map((x) => String(x.t ?? "")).join(" ");
    if (claim.trim().split(/\s+/).length < 5) p.push("mythbuster: the faulty claim is too short to be a believable pupil idea");
  }
  if (template === "unscaffold_ladder") {
    const final = steps.find((s) => s.id === "final");
    if (final && obj(final.answer) && final.answer.type === "mcq" && (Array.isArray(final.answer.options) ? final.answer.options.length : 0) < 3) p.push("ladder: the unaided question needs at least three options or a typed answer");
  }
  const hasFigure = obj(play.figure) && typeof play.figure.svg === "string";
  if (!hasFigure && /\b(the (figure|diagram|picture|graph|chart|drawing)|shown (above|below)|in (the|this) (figure|diagram|picture)|fig\. ?\d)/i.test(itemText(draft))) p.push("the item points to a picture that is not attached");
  if (!/[a-z]{3,}/i.test(itemText(draft))) p.push("the item has no readable text");
  return p;
}

// The evidence the model quotes must really be in the material (so the item rests on it), and the item must not just restate it.
export function evidenceProblems(concept: Concept, material: string, draft: Draft): string[] {
  const p: string[] = [];
  const ev = norm(concept.evidence || "");
  if (ev.length < 25) return ["no evidence quote from the material was given"];
  const hay = norm(material);
  if (!hay.includes(ev)) {
    // allow small slips: most of the quote's words must appear in order-free form inside one 2x-sized window
    const words = ev.split(" ");
    const hit = words.filter((w) => hay.includes(w)).length / words.length;
    if (hit < 0.9 || !hay.includes(words.slice(0, 4).join(" "))) p.push("the quoted evidence is not in the material");
  }
  const text = itemText(draft);
  if (jaccard(text, concept.evidence) > 0.8) p.push("the item only repeats the book's sentence");
  return p;
}

// Rejects an item that says almost the same as one already drafted from this material.
export function duplicateProblems(draft: Draft, existing: { title: string; text: string }[]): string[] {
  const mine = `${draft.title ?? ""} ${playText(draft)}`;
  for (const e of existing) {
    if (norm(e.title) === norm(String(draft.title ?? ""))) return [`a draft called "${e.title}" already exists`];
    if (jaccard(mine, `${e.title} ${e.text}`) > 0.55) return [`too close to the existing draft "${e.title}"`];
  }
  return [];
}

// Reads the critic's reply. Passes only when no score is below 3 and the total is at least 17 of 25.
export const CRITIC_KEYS = ["tests_understanding", "interesting", "clear", "distractors", "needs_material"] as const;
export function parseCritique(text: string): Critique | null {
  const s = text.indexOf("{"), e = text.lastIndexOf("}");
  if (s < 0 || e <= s) return null;
  try {
    const v = JSON.parse(text.slice(s, e + 1)) as Json;
    const scores: Record<string, number> = {};
    for (const k of CRITIC_KEYS) {
      const n = Number(obj(v.scores) ? v.scores[k] : NaN);
      if (!Number.isFinite(n)) return null;
      scores[k] = Math.max(1, Math.min(5, Math.round(n)));
    }
    const total = Object.values(scores).reduce((a, b) => a + b, 0);
    const pass = Math.min(...Object.values(scores)) >= 3 && total >= 17;
    return { scores, verdict: pass ? "pass" : "fail", note: String(v.note ?? "").slice(0, 300) };
  } catch {
    return null;
  }
}

// Reads the concept plan. Keeps only concepts with every field filled, and assignments that point at a real concept.
export function parsePlan(text: string): { concepts: Concept[]; assignments: Record<string, number> } | null {
  const s = text.indexOf("{"), e = text.lastIndexOf("}");
  if (s < 0 || e <= s) return null;
  try {
    const v = JSON.parse(text.slice(s, e + 1)) as Json;
    const raw = Array.isArray(v.concepts) ? (v.concepts as unknown[]) : [];
    const concepts: Concept[] = [];
    const remap = new Map<number, number>();
    raw.forEach((c, i) => {
      if (!obj(c)) return;
      const k: Concept = { name: String(c.name ?? "").trim(), rule: String(c.rule ?? "").trim(), misconception: String(c.misconception ?? "").trim(), hook: String(c.hook ?? "").trim(), evidence: String(c.evidence ?? "").trim() };
      if (Array.isArray(c.figure_ids)) k.figure_ids = c.figure_ids.map(String).slice(0, 4);
      if (k.name.length >= 5 && k.rule.length >= 10 && k.misconception.length >= 10 && k.evidence.length >= 25) {
        remap.set(i, concepts.length);
        concepts.push({ ...k, name: k.name.slice(0, 160), rule: k.rule.slice(0, 400), misconception: k.misconception.slice(0, 400), hook: k.hook.slice(0, 300), evidence: k.evidence.slice(0, 700), ...(k.figure_ids ? { figure_ids: k.figure_ids } : {}) });
      }
    });
    const assignments: Record<string, number> = {};
    if (obj(v.assignments)) for (const [fmt, i] of Object.entries(v.assignments)) {
      const j = remap.get(Number(i));
      if (j !== undefined) assignments[fmt] = j;
    }
    return concepts.length ? { concepts, assignments } : null;
  } catch {
    return null;
  }
}

// The part of the material around a quote, so a draft is written from the right place and not from the first pages.
export function windowAround(material: string, evidence: string, radius = 3000): string {
  const low = material.toLowerCase();
  const e = evidence.trim().toLowerCase().replace(/\s+/g, " ");
  let at = -1;
  for (const n of [40, 25, 15]) {
    at = low.indexOf(e.slice(0, n));
    if (at >= 0) break;
  }
  if (at < 0) return material.slice(0, radius * 2);
  return material.slice(Math.max(0, at - radius), Math.min(material.length, at + radius));
}
