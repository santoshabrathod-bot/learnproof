"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { aiConfigured, writeMaterialDraft } from "@/lib/ai";
import { GEN_PROMPT_VERSION, checkDraft, normalizeDraft, parseDraft } from "@/lib/content-check";
import { FORMATS } from "@/lib/workout-formats";

// One draft per call, so a slow model reply cannot time out a whole batch. The database decides whether the material
// may be sent (approved, own centre, outside AI switched on). Failed drafts are never saved.
export async function generateMaterialDraft(materialId: string, template: string, difficulty: string): Promise<{ ok: boolean; message: string }> {
  if (!FORMATS.some((f) => f.code === template) || !["foundation", "challenge", "mastery"].includes(difficulty)) return { ok: false, message: "Unknown format." };
  if (!aiConfigured()) return { ok: false, message: "The AI key is not set up on this site." };
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("material_for_ai", { p_material: materialId });
  if (error || !data) return { ok: false, message: error?.message && !error.message.includes("not allowed") ? error.message : "You cannot draft from this material." };
  const m = data as { title: string; class_level: number; text: string };
  let reply: { text: string; model: string };
  try {
    reply = await writeMaterialDraft({ template, classLevel: m.class_level, title: m.title, material: m.text, difficulty });
  } catch {
    return { ok: false, message: "The AI did not answer. Nothing was saved." };
  }
  const parsed = parseDraft(reply.text);
  if (!parsed) return { ok: false, message: "The reply could not be read. Nothing was saved." };
  const draft = normalizeDraft(parsed);
  const problems = checkDraft(template, draft);
  if (problems.length > 0) return { ok: false, message: `Did not pass the checks: ${problems.slice(0, 2).join("; ")}`.slice(0, 300) };
  const { error: e2 } = await supabase.rpc("material_draft_add", {
    p_material: materialId,
    p_template: template,
    p_difficulty: difficulty,
    p_title: String(draft.title).trim(),
    p_body: { play: draft.play, expected_answer: draft.expected_answer, prompt_version: GEN_PROMPT_VERSION },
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
