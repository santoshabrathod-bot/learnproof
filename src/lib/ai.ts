import "server-only";
import type { ReviewItem } from "@/lib/assessment";
import { FEEDBACK_PROMPT_VERSION, checkFeedback } from "@/lib/feedback-check";
import { EXAMPLES } from "@/lib/draft-examples";

export const AI_MODEL = process.env.AI_MODEL || "claude-sonnet-5-5";

export function aiConfigured(): boolean {
  return Boolean(process.env.ANTHROPIC_API_KEY);
}

export type FeedbackItem = { n: number; question_id: string; text: string; status: "validated" | "needs_review" };

function sourceOf(i: ReviewItem): string[] {
  return [i.prompt, i.student_answer ?? "", i.correct_answer ?? "", i.explanation ?? "", i.mistake ?? "",
    ...i.steps.flatMap((s) => [s.title, s.text]), ...(i.options ?? []).map((o) => o.text)];
}

// Asks the model for a short, kind explanation of each wrong answer. No names or personal
// details are sent: only the question, the two answers and the stored solution.
export async function writeFeedback(wrong: ReviewItem[]): Promise<FeedbackItem[]> {
  const key = process.env.ANTHROPIC_API_KEY;
  if (!key) throw new Error("not configured");
  const payload = wrong.map((i) => ({
    n: i.n,
    question: i.prompt,
    answer_given: i.student_answer,
    approved_answer: i.correct_answer,
    solution_steps: i.steps.map((s) => `${s.title}: ${s.text}`),
    likely_slip: i.mistake,
  }));
  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({
      model: AI_MODEL,
      max_tokens: 3000,
      system:
        "You help a school child understand mistakes in a maths check. For each question write 2 or 3 short, kind sentences for a Class 7 child: say what the answer given probably shows, then how to get the approved answer. Use only the numbers that appear in the question, the answers and the solution steps. Never mention scores, grades, marks or percentages. Never say the child is weak. Reply with one line per question and nothing else, in exactly this form: Q<n>: <feedback on a single line>. For example: Q3: You may have added instead of multiplying. Try again with the rule from the steps.",
      messages: [{ role: "user", content: JSON.stringify(payload) }],
    }),
    signal: AbortSignal.timeout(45_000),
  });
  if (!res.ok) {
    let kind = "";
    try {
      const e = (await res.json()) as { error?: { type?: string; message?: string } };
      kind = [e.error?.type, e.error?.message].filter(Boolean).join(": ").slice(0, 160);
    } catch {}
    throw new Error(`model request failed (${res.status}${kind ? `, ${kind}` : ""})`);
  }
  const body = (await res.json()) as { content?: { type: string; text?: string }[] };
  const text = body.content?.find((c) => c.type === "text")?.text ?? "";
  const found = new Map<number, string>();
  for (const m of text.matchAll(/^\s*Q(\d+)\s*[:.)-]\s*(.+?)\s*$/gm)) found.set(Number(m[1]), m[2]);
  if (found.size === 0) throw new Error("unreadable model reply");
  return wrong.map((i) => {
    const f = found.get(i.n);
    const ok = typeof f === "string" && checkFeedback(f, sourceOf(i)).ok;
    return { n: i.n, question_id: i.question_id, text: ok ? (f as string) : "", status: ok ? "validated" : "needs_review" };
  });
}

export { FEEDBACK_PROMPT_VERSION };

// ---------- Content Studio: draft workout content ----------
// The model writes a draft only. It never marks, scores or decides what a student sees.
// Nothing about any student is sent: only the curriculum topic and the format.
const SHAPES: Record<string, string> = {
  sniper_mode:
    'play: {"parts":[{"t":"text"},{"t":"a number or phrase","pick":true},...],"units":["cups","litres","eggs"]}. Mark the numbers that are NOT needed (noise) as pick:true. steps: first {"id":"read","text":"Tap the parts that do not help, then pick the unit of the answer.","marks":2,"retry":true,"answer":{"type":"index_set","correct":[indexes of the noise parts],"unit":"<one of play.units>","feedback":{"right":"..","wrong":".."}}}, then {"id":"solve","marks":2,"requires":"read","answer":{"type":"fraction","correct":"a/b","feedback":{"right":"..","wrong":"..","reveal":".."}}}.',
  mythbuster:
    'play: {"parts":[{"t":"..."},{"t":"the faulty phrase","pick":true},{"t":"..."}]} (a pupil\'s wrong claim split into parts, only the claim phrases are pick:true). steps: "phrase" {"type":"span","correct":<index of faulty part>}, "reason" {"type":"mcq","options":[{"id":"a","text":".."},...3 options],"correct":"a"} requires phrase, and "patch" {"type":"fraction","correct":"a/b"} requires reason. Every step has retry:true except patch.',
  domino_chain:
    'play: {"problem":"..."}. steps: "chain" {"type":"order","options":[4 to 6 tiles {"id":"t1","text":".."} listed in a SHUFFLED order],"correct":[ids in the right order],"feedback":{..}} marks 3 retry true, then "why" {"type":"mcq","options":[..],"correct":"a"} marks 1 requires chain retry true.',
  mission_simulator:
    'play: {"problem":"a short real-world scenario"}. steps: "plan" mcq with 3 options each {"id":"a","credit":0 or 1,"text":"..","feedback":"the visible consequence of choosing it"} (exactly one credit 1), marks 2; "calc" {"type":"fraction"} with show_if {"step":"plan","chose":"<id of the credit 1 option>"} marks 2; "sense" mcq (options with credit and feedback) with show_if {"step":"plan","chose":[ids of the other options]} retry true marks 1; "calc2" fraction with the same show_if, requires sense, marks 1.',
  brain_dump:
    'play: {"problem":"You have 60 seconds ... type every word or fact you remember about <topic>. Separate them with commas."}. steps: one step {"id":"dump","text":"Type what you remember. Use commas between items.","marks":4,"answer":{"type":"recall","pass":0.6,"groups":[["term","synonym"],... 6 groups, each term at least 3 letters],"feedback":{..}}}.',
  unscaffold_ladder:
    'play: {"problem":"a multi-step word problem"}. steps: "final" {"type":"fraction","correct":"a/b"} marks 3 (tried alone), then 3 guided steps a, b, c, each fraction, show_if {"step":"final","correct":false}, b requires a, c requires b, marks 1, 0.5, 0.5. hint_ladder: [{"step":"final","levels":[2 hints]},{"step":"a","levels":[..]},...]. Hints must never state an answer.',
};

export type DraftRequest = { template: string; classLevel: number; subject: string; chapter: string; topic: string; difficulty: string };

export async function writeContentDraft(r: DraftRequest): Promise<{ text: string; model: string }> {
  const key = process.env.ANTHROPIC_API_KEY;
  if (!key) throw new Error("not configured");
  const shape = SHAPES[r.template];
  if (!shape) throw new Error("unknown template");
  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({
      model: AI_MODEL,
      max_tokens: 3000,
      system:
        "You write one short practice item for a CBSE school student, for teachers to review. Use only the topic given. Every number and every answer must be correct and checkable by hand. Keep language simple and kind; never mention scores or grades. Reply with a single JSON object and nothing else, with these keys: title, expected_answer, play, steps, hint_ladder. Every step needs id (lowercase letters, digits or underscore), text, marks, answer. Answer feedback is {\"right\":\"..\",\"wrong\":\"..\",\"reveal\":\"..\"} unless the options carry their own feedback. Format rules: " + shape,
      messages: [{ role: "user", content: JSON.stringify({ class: r.classLevel, subject: r.subject, chapter: r.chapter, topic: r.topic, difficulty: r.difficulty, format: r.template }) }],
    }),
    signal: AbortSignal.timeout(60_000),
  });
  if (!res.ok) throw new Error(`model request failed (${res.status})`);
  const body = (await res.json()) as { content?: { type: string; text?: string }[] };
  const text = body.content?.find((c) => c.type === "text")?.text ?? "";
  if (!text) throw new Error("empty model reply");
  return { text, model: AI_MODEL };
}

// Draft one practice item from a centre's approved material. Only the material text, the class and the format are sent:
// no names, no marks, no child's answer. Allowed only when the centre owner switched outside AI on (the database checks).
export async function writeMaterialDraft(r: { template: string; classLevel: number; title: string; material: string; difficulty: string }): Promise<{ text: string; model: string }> {
  const key = process.env.ANTHROPIC_API_KEY;
  if (!key) throw new Error("not configured");
  const shape = SHAPES[r.template];
  if (!shape) throw new Error("unknown template");
  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({
      model: AI_MODEL,
      max_tokens: 3000,
      system:
        "You write one short practice item for a CBSE school student from the teaching material given, for a teacher to review. Use only facts that the material states. Every answer must be correct and checkable from the material. Keep language simple and kind; never mention scores or grades. Reply with a single JSON object and nothing else, with these keys: title, expected_answer, play, steps, hint_ladder. Every step needs id (lowercase letters, digits or underscore), text, marks, answer. Answer feedback is {\"right\":\"..\",\"wrong\":\"..\",\"reveal\":\"..\"} unless the options carry their own feedback. If the material is not about numbers, use an mcq step (2 to 4 options, a correct option id, feedback) wherever the format below shows a fraction step, except in sniper_mode and brain_dump. Every step needs its own answer object with a type, and every answer needs a feedback object with right and wrong text (except mcq options that carry credit and feedback). expected_answer is required. hint_ladder entries each name a step id and give 1 to 3 short hints that never state the answer; use [] if unsure. Format rules: " + shape + " Here is a complete correct reply for this format about another topic. Use the same keys and the same structure exactly, but write new content from the material: " + JSON.stringify(EXAMPLES[r.template]),
      messages: [{ role: "user", content: JSON.stringify({ class: r.classLevel, title: r.title, difficulty: r.difficulty, format: r.template, material: r.material.slice(0, 12000) }) }],
    }),
    signal: AbortSignal.timeout(60_000),
  });
  if (!res.ok) throw new Error(`model request failed (${res.status})`);
  const body = (await res.json()) as { content?: { type: string; text?: string }[] };
  const text = body.content?.find((c) => c.type === "text")?.text ?? "";
  if (!text) throw new Error("empty model reply");
  return { text, model: AI_MODEL };
}

// ---------- Papers: draft solved answers ----------
// Only the wording of a centre's own questions is sent, and only if the owner switched outside AI on.
// Never a name, a mark or a child's answer. The reply is a draft: a teacher reviews it before a parent sees it.
export async function writeSolutions(classLevel: number, questions: { n: number; prompt: string; marks: number }[]): Promise<Map<number, string>> {
  const key = process.env.ANTHROPIC_API_KEY;
  if (!key) throw new Error("not configured");
  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({
      model: AI_MODEL,
      max_tokens: 4000,
      system:
        `You write model answers for a CBSE Class ${classLevel} question paper. For each question write a short, correct, step by step solution in plain words a pupil can follow. Do not mention marks. If a question is unclear, say so in the solution instead of guessing. Reply with one line per question and nothing else, in exactly this form: Q<n>: <solution on a single line, steps separated by semicolons>.`,
      messages: [{ role: "user", content: JSON.stringify(questions) }],
    }),
    signal: AbortSignal.timeout(60_000),
  });
  if (!res.ok) throw new Error(`model request failed (${res.status})`);
  const body = (await res.json()) as { content?: { type: string; text?: string }[] };
  const text = body.content?.find((c) => c.type === "text")?.text ?? "";
  const found = new Map<number, string>();
  for (const m of text.matchAll(/^\s*Q(\d+)\s*[:.)-]\s*(.+?)\s*$/gm)) found.set(Number(m[1]), m[2].slice(0, 1900));
  if (found.size === 0) throw new Error("unreadable model reply");
  return found;
}

// ---------- Scanned files: read the text with the AI's vision ----------
// Only the pages of one uploaded file are sent, and only if the centre owner switched outside AI on (the database checks and logs it).
// The text found is shown to the owner for correction before it is used for anything.
export async function readPagesWithVision(file: { mime: string; base64: string }): Promise<string> {
  const key = process.env.ANTHROPIC_API_KEY;
  if (!key) throw new Error("not configured");
  const block = file.mime === "application/pdf"
    ? { type: "document", source: { type: "base64", media_type: "application/pdf", data: file.base64 } }
    : { type: "image", source: { type: "base64", media_type: file.mime, data: file.base64 } };
  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({
      model: AI_MODEL,
      max_tokens: 4000,
      messages: [{ role: "user", content: [block, { type: "text", text: "Copy out all the text on these pages exactly as written, in reading order, as plain text. Write maths in plain characters (for example 3/4 x 2/5). Where there is a diagram or picture, write [diagram: a few words saying what it shows]. Do not summarise, explain or add anything. If a page has no text, write [blank page]." }] }],
    }),
    signal: AbortSignal.timeout(90_000),
  });
  if (!res.ok) {
    const detail = (await res.text().catch(() => "")).slice(0, 200);
    console.error("vision read failed", res.status, detail);
    throw new Error(`The AI service answered with an error (${res.status}).${/credit/i.test(detail) ? " The AI account may be out of credit." : ""}`);
  }
  const body = (await res.json()) as { content?: { type: string; text?: string }[] };
  return body.content?.find((c) => c.type === "text")?.text ?? "";
}
