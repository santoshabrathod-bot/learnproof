import "server-only";
import type { ReviewItem } from "@/lib/assessment";
import { FEEDBACK_PROMPT_VERSION, checkFeedback } from "@/lib/feedback-check";
import { EXAMPLES } from "@/lib/draft-examples";
import { windowAround } from "@/lib/draft-quality";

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
    'play: {"parts":[{"t":"text"},{"t":"a number or phrase","pick":true},...],"units":["cups","litres","eggs"]}. Mark the details that are NOT needed (plausible decoys from the same scenario) as pick:true. steps: first {"id":"read","text":"Tap the parts that do not help, then pick the unit of the answer.","marks":2,"retry":true,"answer":{"type":"index_set","correct":[indexes of the noise parts],"unit":"<one of play.units>","feedback":{"right":"..","wrong":".."}}}, then {"id":"solve","marks":2,"requires":"read","answer":{"type":"fraction","correct":"a/b","feedback":{"right":"..","wrong":"..","reveal":".."}}}.',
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

// ---------- Practice items from a centre's approved material ----------
// Only the material text (or a window of it), the class and the format are sent: no names, no marks, no child's answer.
// Allowed only when the centre owner switched outside AI on (the database checks and logs it).
async function ask(system: string, user: unknown, maxTokens: number): Promise<string> {
  const key = process.env.ANTHROPIC_API_KEY;
  if (!key) throw new Error("not configured");
  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({ model: AI_MODEL, max_tokens: maxTokens, system, messages: [{ role: "user", content: typeof user === "string" ? user : JSON.stringify(user) }] }),
    signal: AbortSignal.timeout(55_000),
  });
  if (!res.ok) throw new Error(`model request failed (${res.status})`);
  const body = (await res.json()) as { content?: { type: string; text?: string }[] };
  const text = body.content?.find((c) => c.type === "text")?.text ?? "";
  if (!text) throw new Error("empty model reply");
  return text;
}

// What a good item is, per format. Each says what is tested, what the wrong answers must be, and gives a weak and a strong case.
const QUALITY: Record<string, string> = {
  brain_dump: "BRAIN DUMP (Recall). A good item asks for the key terms, facts and rules of ONE concept from the chapter, in a situation (\"You have 60 seconds: tell a friend everything about ...\"). The groups are the 6 ideas that really matter (rule words, names, symbols, conditions), each with synonyms a pupil might type. WEAK: a list of generic words of the whole chapter, or words like figure or page. STRONG: the 6 things you must say to explain this concept.",
  mythbuster: "MYTHBUSTER (Concept Clarity). The claim is the exact wrong idea a real pupil believes (the concept's misconception), written in a pupil's voice with a short reason that sounds convincing. The reason options must be believable: one correct, the others each a different tempting confusion. WEAK: an obviously silly claim, or a true statement. STRONG: a claim that is half right, so a pupil must find which part fails and why.",
  domino_chain: "DOMINO CHAIN (Logical Reasoning). The tiles are the steps of a real argument or procedure from the material, where each step causes the next and swapping two steps breaks the logic. WEAK: steps that can go in any order, or a story. STRONG: a proof-like chain a pupil can only order by understanding why each step follows.",
  mission_simulator: "MISSION SIMULATOR (Application). A real situation a 12-year-old knows (sport, cooking, cricket, tiles, phones, shopping, school), where they must USE the concept to decide. Each wrong option is a tempting wrong decision with a visible consequence. WEAK: a definition question wearing a costume. STRONG: a decision that needs the rule and fails without it.",
  sniper_mode: "SNIPER MODE (Comprehension). The passage is a short realistic scenario or paragraph with a clear question. The tappable parts are plausible-looking details from the SAME scenario that do not matter for the answer (a colour, a brand, a date, a measurement of something irrelevant). Never tap page numbers, figure numbers or labels of the book. The final question must depend on the details that stay. WEAK: noise that is obviously unrelated. STRONG: a detail that looks important but is not, while a detail that looks small is decisive.",
  unscaffold_ladder: "UN-SCAFFOLD LADDER (Independent problem solving). One genuine problem a pupil must solve alone, needing two or three ideas of the concept together. The guided rungs then break it down into smaller questions. WEAK: a one-step recall with the answer in the stem. STRONG: a problem where the first move is not given and wrong first moves are tempting."
};

const GOOD_BAD = "Every item must (1) test ONE real idea of the chapter that the chosen concept names, (2) be answerable only by someone who understands it: guessing, picking the longest option or copying the book's sentence must not work, (3) make every wrong option a believable misconception, (4) be interesting to a 12-year-old: a situation, a claim to challenge or a decision, not a bare definition, (5) be fully clear and correct from the material given. Never copy the book's worked example or numbers directly; make a new case. A title names the idea or situation in 3 to 8 words (good: \"Does covering one way prove congruent?\", weak: \"Congruence quiz\"). Do not use yes/no or true/false as the main question. Never use page numbers, figure numbers or exercise numbers as content.";

export type PlanReply = { text: string; model: string };

// Stage 1: reads a large part of the material and picks the substantive concepts, with the misconception, a real-life hook and a quote.
export async function planConcepts(r: { classLevel: number; title: string; material: string; figures?: { id: string; label: string; caption: string; page: number }[] }): Promise<PlanReply> {
  const text = await ask(
    "You are a senior CBSE teacher planning practice for a pupil. Read the material and choose up to 8 SUBSTANTIVE concepts: rules, conditions, relationships or procedures a pupil must understand (not headings, not page or figure labels, not trivia, not the chapter's introduction chatter). Spread them across the whole material, not only the beginning. For each concept give: name (the idea, 5 to 15 words), rule (the fact or rule in one sentence), misconception (the believable wrong idea a pupil often holds), hook (a real situation a 12-year-old knows where it matters), evidence (an exact quote of 1 to 2 sentences copied word for word from the material that states the rule), and figure_ids (ids from the figures list below that show or support this concept; [] if none or no list). Then assign each of the six formats to the concept that suits it best, using each concept at most twice: brain_dump (a concept with several key terms), mythbuster (a concept with a clear misconception), domino_chain (a concept with an ordered argument or procedure), mission_simulator (a concept that is used in real life), sniper_mode (a concept explained in a descriptive passage), unscaffold_ladder (a concept with multi-step use). Reply with one JSON object only: {\"concepts\":[{\"name\":\"\",\"rule\":\"\",\"misconception\":\"\",\"hook\":\"\",\"evidence\":\"\",\"figure_ids\":[]}],\"assignments\":{\"brain_dump\":0,\"mythbuster\":1,...}} where the numbers are positions in concepts.",
    { class: r.classLevel, title: r.title, material: r.material.slice(0, 60000), ...(r.figures?.length ? { figures: r.figures } : {}) },
    3500,
  );
  return { text, model: AI_MODEL };
}

export async function writeMaterialDraft(r: {
  template: string; classLevel: number; title: string; material: string; difficulty: string;
  concept?: { name: string; rule: string; misconception: string; hook: string; evidence: string };
  figures?: { id: string; label: string; caption: string }[];
  feedback?: string;
}): Promise<{ text: string; model: string }> {
  const shape = SHAPES[r.template];
  if (!shape) throw new Error("unknown template");
  const system =
    "You write one practice item for a CBSE school student from the teaching material given, for a teacher to review. Use only facts that the material states. Every answer must be correct and checkable from the material. Keep language simple and kind; never mention scores or grades. " + GOOD_BAD + " " + (QUALITY[r.template] ?? "") +
    " Reply with a single JSON object and nothing else, with these keys: title, expected_answer, play, steps, hint_ladder, why_it_matters (one sentence a pupil would find interesting about why this idea matters). Every step needs id (lowercase letters, digits or underscore), text, marks, answer. Answer feedback is {\"right\":\"..\",\"wrong\":\"..\",\"reveal\":\"..\"} unless the options carry their own feedback; feedback must explain WHY, not only say right or wrong. If the material is not about numbers, use an mcq step (2 to 4 options, a correct option id, feedback) wherever the format below shows a fraction step, except in sniper_mode and brain_dump. In sniper_mode the final step may be an mcq or text step instead of a fraction. Every step needs its own answer object with a type, and every answer needs a feedback object with right and wrong text (except mcq options that carry credit and feedback). expected_answer is required. hint_ladder entries each name a step id and give 1 to 3 short hints that never state the answer; use [] if unsure. Format rules: " + shape +
    (r.figures?.length ? " FIGURES: the pupil can be shown one of the figures listed in the request (each has an id, a label and a caption that states what it shows with its printed labels and measurements). Use one ONLY when the picture is needed to answer well: a question about shapes, a labelled diagram, a circuit, a graph. If you use one, add a top-level key figure_id with that id, refer to it as \"the figure\" in the question, and make every answer follow from the caption's facts and the printed labels and measurements, never from how the drawing looks. If no figure is needed, omit figure_id and do not mention a figure or diagram. Never use a figure for brain_dump." : "") + " Here is a complete correct reply for this format, only to show the exact structure (its topic is different, write new content from the material): " + JSON.stringify(EXAMPLES[r.template]);
  const material = r.concept ? windowAround(r.material, r.concept.evidence) : r.material.slice(0, 12000);
  const text = await ask(system, { class: r.classLevel, title: r.title, difficulty: r.difficulty, format: r.template, concept: r.concept, material, ...(r.figures?.length ? { figures: r.figures } : {}), ...(r.feedback ? { fix_this: "A reviewer rejected your previous attempt for this reason: " + r.feedback + ". Write a better, different item." } : {}) }, 3500);
  return { text, model: AI_MODEL };
}

// Stage 3: a second, strict reviewer scores the item. It sees the item and the quoted material, never any pupil data.
export async function critiqueDraft(r: { template: string; classLevel: number; item: unknown; figure?: string; concept: { name: string; rule: string; misconception: string; evidence: string } }): Promise<string> {
  return ask(
    "You are a strict, experienced CBSE teacher reviewing a practice item drafted by an assistant. Score each from 1 (poor) to 5 (excellent): tests_understanding (can it only be answered by understanding the concept, not by guessing or copying?), interesting (would a 12-year-old find it a real situation or a real puzzle, not a bare definition?), clear (is the wording clear and is every answer correct per the rule?), distractors (is each wrong option or tappable decoy a believable misconception rather than silly?), needs_material (does it truly test the quoted concept from the material rather than generic knowledge?). Be harsh: a trivial or generic item scores 1 or 2. Reply with one JSON object only: {\"scores\":{\"tests_understanding\":0,\"interesting\":0,\"clear\":0,\"distractors\":0,\"needs_material\":0},\"note\":\"one sentence saying what to fix, or what is strong\"}.",
    { class: r.classLevel, format: r.template, concept: r.concept, item: r.item, ...(r.figure ? { figure_shown_to_pupil: r.figure } : {}) },
    600,
  );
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

// ---------- Figures: look at the pages and redraw each diagram as a simple SVG ----------
// Same rules as reading a scan: only these pages, only if the owner switched outside AI on. The drawings are cleaned on our side
// (svg-safe) and the owner sees each one and can remove it. A figure that is too complex to redraw faithfully is skipped.
export async function findFiguresWithVision(file: { mime: string; base64: string }): Promise<string> {
  const key = process.env.ANTHROPIC_API_KEY;
  if (!key) throw new Error("not configured");
  const block = file.mime === "application/pdf"
    ? { type: "document", source: { type: "base64", media_type: "application/pdf", data: file.base64 } }
    : { type: "image", source: { type: "base64", media_type: file.mime, data: file.base64 } };
  const instruction =
    "These pages are from a school textbook or worksheet. Find every FIGURE that carries meaning for a question: geometry figures, labelled diagrams, circuit diagrams, number lines, graphs, charts, tables drawn as pictures, maps of ideas. Skip photographs, cartoons, decorations, logos and page borders. " +
    "Redraw each one as a clean, simple SVG that keeps what matters: the shapes, their relative sizes and positions, every printed label, letter, measurement and mark (tick marks, right-angle squares, arrows, units). Use only these elements: svg, g, line, polyline, polygon, rect, circle, ellipse, path, text. The svg must have viewBox=\"0 0 240 160\" (or another viewBox with similar proportions), black strokes (stroke-width 2) on a transparent background, fill=\"none\" unless a fill carries meaning, and text with font-size 12 or more. No scripts, no styles, no images. " +
    "Do not guess: if a figure is too complex or too unclear to redraw faithfully, leave it out. Do not invent labels or measurements that are not printed. " +
    "Reply with one JSON object only: {\"figures\":[{\"page\":1,\"label\":\"Fig. 12.4 (as printed, or a short name if unnumbered)\",\"caption\":\"one or two sentences saying what the figure shows, with its labels and measurements\",\"svg\":\"<svg ...>...</svg>\"}]} where page is 1 for the first page sent, 2 for the second. If there is no usable figure reply {\"figures\":[]}.";
  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({ model: AI_MODEL, max_tokens: 8000, messages: [{ role: "user", content: [block, { type: "text", text: instruction }] }] }),
    signal: AbortSignal.timeout(100_000),
  });
  if (!res.ok) {
    const detail = (await res.text().catch(() => "")).slice(0, 200);
    console.error("figure capture failed", res.status, detail);
    throw new Error(`The AI service answered with an error (${res.status}).${/credit/i.test(detail) ? " The AI account may be out of credit." : ""}`);
  }
  const body = (await res.json()) as { content?: { type: string; text?: string }[] };
  return body.content?.find((c) => c.type === "text")?.text ?? "";
}
