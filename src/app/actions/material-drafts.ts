"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { aiConfigured, critiqueDraft, planConcepts, writeMaterialDraft } from "@/lib/ai";
import type { MaterialFigure } from "@/lib/figures";
import { cleanSvg } from "@/lib/svg-safe";
import { duplicateProblems, evidenceProblems, parseCritique, parsePlan, qualityProblems, type Concept, type Critique } from "@/lib/draft-quality";
import { GEN_PROMPT_VERSION, checkDraft, normalizeDraft, parseDraft } from "@/lib/content-check";
import { FORMATS } from "@/lib/workout-formats";

async function figuresOf(supabase: Awaited<ReturnType<typeof createClient>>, materialId: string): Promise<MaterialFigure[]> {
  const { data } = await supabase.rpc("material_figures_for", { p_materials: [materialId] });
  return (data as MaterialFigure[] | null) ?? [];
}

// Stage 1: picks the real concepts of the whole material (not just its first pages). Returns them with the concept each format should use.
export async function planMaterialConcepts(materialId: string): Promise<{ ok: boolean; message: string; concepts?: Concept[]; assignments?: Record<string, number> }> {
  if (!aiConfigured()) return { ok: false, message: "The AI key is not set up on this site." };
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("material_for_ai", { p_material: materialId });
  if (error || !data) return { ok: false, message: error?.message && !error.message.includes("not allowed") ? error.message : "You cannot draft from this material." };
  const m = data as { title: string; class_level: number; text: string };
  const figures = await figuresOf(supabase, materialId);
  let reply;
  try {
    reply = await planConcepts({ classLevel: m.class_level, title: m.title, material: m.text, figures: figures.map((f) => ({ id: f.id, label: f.label, caption: f.caption, page: f.page })) });
  } catch {
    return { ok: false, message: "The AI did not answer while choosing the ideas to test. Nothing was saved." };
  }
  const plan = parsePlan(reply.text);
  if (!plan) return { ok: false, message: "The AI could not pick clear ideas from this material. Check that the text reads well, then try again." };
  const good = plan.concepts.map((c) => evidenceProblems(c, m.text, {}).filter((x) => x.includes("not in the material") || x.includes("no evidence")).length === 0);
  const keep = plan.concepts.filter((_, i) => good[i]);
  if (keep.length === 0) return { ok: false, message: "The AI's ideas could not be matched to the text of this material, so nothing was drafted." };
  const remap = new Map<number, number>();
  plan.concepts.forEach((_, i) => { if (good[i]) remap.set(i, remap.size); });
  const assignments: Record<string, number> = {};
  for (const [f, i] of Object.entries(plan.assignments)) if (remap.has(i)) assignments[f] = remap.get(i)!;
  const known = new Set(figures.map((f) => f.id));
  for (const k of keep) if (k.figure_ids) k.figure_ids = k.figure_ids.filter((x) => known.has(x));
  return { ok: true, message: `${keep.length} ideas found.`, concepts: keep, assignments };
}

// Stage 2 and 3: writes one draft about one concept, then runs the checks, the quality gate and a strict second reviewer.
// Failed or weak drafts are never saved. Pass the reason back as `feedback` to try once more.
export async function generateMaterialDraft(materialId: string, template: string, difficulty: string, concept?: Concept, feedback?: string): Promise<{ ok: boolean; message: string; retry?: string }> {
  if (!FORMATS.some((f) => f.code === template) || !["foundation", "challenge", "mastery"].includes(difficulty)) return { ok: false, message: "Unknown format." };
  if (!aiConfigured()) return { ok: false, message: "The AI key is not set up on this site." };
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("material_for_ai", { p_material: materialId });
  if (error || !data) return { ok: false, message: error?.message && !error.message.includes("not allowed") ? error.message : "You cannot draft from this material." };
  const m = data as { title: string; class_level: number; text: string };
  const c: Concept | undefined = concept && typeof concept === "object"
    ? { name: String(concept.name ?? "").slice(0, 160), rule: String(concept.rule ?? "").slice(0, 400), misconception: String(concept.misconception ?? "").slice(0, 400), hook: String(concept.hook ?? "").slice(0, 300), evidence: String(concept.evidence ?? "").slice(0, 700), figure_ids: Array.isArray(concept.figure_ids) ? concept.figure_ids.map(String).slice(0, 4) : [] }
    : undefined;
  // Only figures of this material that the owner kept; the concept's own figures first, never more than four.
  const all = template === "brain_dump" ? [] : await figuresOf(supabase, materialId);
  const mine = c?.figure_ids ?? [];
  const offered = [...all.filter((f) => mine.includes(f.id)), ...(mine.length ? [] : all.slice(0, 4))].slice(0, 4);
  let reply: { text: string; model: string };
  try {
    reply = await writeMaterialDraft({ template, classLevel: m.class_level, title: m.title, material: m.text, difficulty, concept: c, figures: offered.map((f) => ({ id: f.id, label: f.label, caption: f.caption })), feedback: feedback?.slice(0, 400) });
  } catch {
    return { ok: false, message: "The AI did not answer. Nothing was saved." };
  }
  const parsed = parseDraft(reply.text);
  if (!parsed) return { ok: false, message: "The reply could not be read. Nothing was saved.", retry: "the reply was not valid JSON" };
  const whyMatters = typeof (parsed as { why_it_matters?: unknown }).why_it_matters === "string" ? String((parsed as { why_it_matters?: unknown }).why_it_matters).slice(0, 240) : "";
  const draft = normalizeDraft(parsed);
  // Attach the chosen figure (only one that was offered) inside the play section, so it travels with the item.
  const chosen = offered.find((f) => f.id === String((parsed as { figure_id?: unknown }).figure_id ?? ""));
  if (chosen) {
    const svg = cleanSvg(chosen.svg);
    if (svg && draft.play && typeof draft.play === "object") (draft.play as Record<string, unknown>).figure = { svg, alt: chosen.caption, label: chosen.label };
  }
  const problems = checkDraft(template, draft);
  if (problems.length > 0) return { ok: false, message: `Did not pass the checks: ${problems.slice(0, 2).join("; ")}`.slice(0, 300), retry: problems.slice(0, 3).join("; ") };

  // Quality gate: weak items are dropped, not saved.
  const weak = [...qualityProblems(template, draft)];
  if (c) weak.push(...evidenceProblems(c, m.text, draft));
  const { data: dd } = await supabase.rpc("material_drafts_for", { p_materials: [materialId] });
  const existing = ((dd as { title: string; template: string; status: string; body?: { play?: { problem?: string; parts?: { t: string }[] } } }[] | null) ?? [])
    .filter((x) => x.status !== "rejected")
    .map((x) => ({ title: x.title, text: `${x.body?.play?.problem ?? ""} ${(x.body?.play?.parts ?? []).map((p) => p.t).join(" ")}` }));
  weak.push(...duplicateProblems(draft, existing));
  if (weak.length > 0) return { ok: false, message: `Not good enough, so not saved: ${weak[0]}`.slice(0, 300), retry: weak.slice(0, 3).join("; ") };

  // A second, strict reviewer scores it.
  let critique: Critique | null = null;
  if (c) {
    try {
      critique = parseCritique(await critiqueDraft({ template, classLevel: m.class_level, figure: chosen?.caption, item: { title: draft.title, play: { ...(draft.play as Record<string, unknown>), figure: undefined }, steps: draft.steps, expected_answer: draft.expected_answer }, concept: c }));
    } catch {
      return { ok: false, message: "The AI reviewer did not answer. Nothing was saved." };
    }
    if (!critique) return { ok: false, message: "The review reply could not be read. Nothing was saved." };
    if (critique.verdict !== "pass") return { ok: false, message: `Rated too weak (${Object.values(critique.scores).reduce((a, b) => a + b, 0)}/25): ${critique.note}`.slice(0, 300), retry: critique.note };
  }
  const { error: e2 } = await supabase.rpc("material_draft_add", {
    p_material: materialId,
    p_template: template,
    p_difficulty: difficulty,
    p_title: String(draft.title).trim(),
    p_body: {
      play: draft.play,
      expected_answer: draft.expected_answer,
      prompt_version: GEN_PROMPT_VERSION,
      ...(c ? { quality: { concept: c.name, rule: c.rule, misconception: c.misconception, evidence: c.evidence, why_it_matters: whyMatters, critic: critique ? { scores: critique.scores, note: critique.note } : null } } : {}),
    },
    p_rubric: { steps: draft.steps, hint_ladder: draft.hint_ladder ?? [] },
    p_model: reply.model,
  });
  if (e2) return { ok: false, message: "Could not save the draft." };
  revalidatePath("/c/materials");
  return { ok: true, message: "Saved." };
}

export async function decideMaterialDraft(formData: FormData) {
  const supabase = await createClient();
  await supabase.rpc("material_draft_decide", {
    p_draft: String(formData.get("draftId") ?? ""),
    p_approve: String(formData.get("decision")) === "approve",
    p_note: String(formData.get("note") ?? "").trim() || null,
  });
  revalidatePath("/c/materials");
}

// The owner gives an approved draft to the centre's own enrolled students, or takes it back.
export async function publishMaterialDraft(formData: FormData) {
  const supabase = await createClient();
  await supabase.rpc("material_draft_publish", { p_draft: String(formData.get("draftId") ?? ""), p_on: String(formData.get("on")) === "true" });
  revalidatePath("/c/materials");
}
