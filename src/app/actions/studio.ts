"use server";

import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { z } from "zod";
import { requireRole } from "@/lib/auth";
import { aiConfigured, writeContentDraft } from "@/lib/ai";
import { GEN_PROMPT_VERSION, checkDraft, parseDraft } from "@/lib/content-check";
import { createClient } from "@/lib/supabase/server";

const known: [string, string][] = [
  ["checks have not passed", "The checks have not passed, so this cannot be approved yet."],
  ["say why it is rejected", "Please say why it is rejected."],
  ["needs its assigned external reviewer", "This item needs its assigned external reviewer."],
  ["only the current version", "Only the current version that is in review can be decided."],
  ["cannot use the real-time route", "Content that feeds a score cannot use the real-time route."],
  ["not allowed", "You are not allowed to do that."],
];

function friendly(message: string) {
  return known.find(([k]) => message.includes(k))?.[1] ?? "Something went wrong. Please try again.";
}

function back(path: string, kind: "error" | "done", text: string): never {
  redirect(`${path}?${kind}=${encodeURIComponent(text)}`);
}

export async function decideContent(formData: FormData): Promise<void> {
  await requireRole("admin");
  const parsed = z
    .object({
      contentId: z.string().uuid(),
      version: z.coerce.number().int().positive(),
      decision: z.enum(["approve", "reject"]),
      note: z.string().trim().max(500).optional(),
    })
    .safeParse({
      contentId: formData.get("contentId"),
      version: formData.get("version"),
      decision: formData.get("decision"),
      note: formData.get("note") ?? undefined,
    });
  if (!parsed.success) back("/admin/studio/review", "error", "Check the form and try again.");
  const supabase = await createClient();
  const { error } = await supabase.rpc("content_decide", {
    p_content: parsed.data.contentId,
    p_version: parsed.data.version,
    p_decision: parsed.data.decision,
    p_note: parsed.data.note || null,
  });
  if (error) back("/admin/studio/review", "error", friendly(error.message));
  revalidatePath("/admin/studio", "layout");
  back("/admin/studio/review", "done", parsed.data.decision === "approve" ? "Approved and stored in the library." : "Rejected.");
}

export async function setRoutePolicy(formData: FormData): Promise<void> {
  await requireRole("admin");
  const parsed = z
    .object({
      key: z.enum(["content.route_default", "content.route_feeds_score"]),
      value: z.enum(["admin", "external", "realtime"]),
    })
    .safeParse({ key: formData.get("key"), value: formData.get("value") });
  if (!parsed.success) back("/admin/studio", "error", "Check the form and try again.");
  const supabase = await createClient();
  const { error } = await supabase.rpc("content_route_policy_set", { p_key: parsed.data.key, p_value: parsed.data.value });
  if (error) back("/admin/studio", "error", friendly(error.message));
  revalidatePath("/admin/studio", "layout");
  back("/admin/studio", "done", "Approval route saved.");
}

const genSchema = z.object({
  template: z.enum(["brain_dump", "mythbuster", "domino_chain", "mission_simulator", "sniper_mode", "unscaffold_ladder"]),
  topicId: z.string().uuid(),
  difficulty: z.enum(["foundation", "challenge", "mastery"]),
});

// Writes one draft with the model, runs the deterministic checks, and stores it only if they pass.
// Stored drafts go to the approval route in the admin's settings. Nothing here reaches a student.
export async function generateContent(formData: FormData): Promise<void> {
  await requireRole("admin");
  const parsed = genSchema.safeParse({
    template: formData.get("template"),
    topicId: formData.get("topicId"),
    difficulty: formData.get("difficulty"),
  });
  if (!parsed.success) back("/admin/studio/generate", "error", "Choose a format, a topic and a difficulty.");
  if (!aiConfigured()) back("/admin/studio/generate", "error", "The AI key is not set up on this site.");
  const supabase = await createClient();
  const { data: t } = await supabase
    .from("topics")
    .select("id, title, chapters!inner(title, subjects!inner(name), classes!inner(level))")
    .eq("id", parsed.data.topicId)
    .maybeSingle<{ id: string; title: string; chapters: { title: string; subjects: { name: string }; classes: { level: number } } }>();
  if (!t) back("/admin/studio/generate", "error", "That topic was not found.");
  let reply: { text: string; model: string };
  try {
    reply = await writeContentDraft({
      template: parsed.data.template,
      classLevel: t.chapters.classes.level,
      subject: t.chapters.subjects.name,
      chapter: t.chapters.title,
      topic: t.title,
      difficulty: parsed.data.difficulty,
    });
  } catch {
    back("/admin/studio/generate", "error", "The AI service did not answer. Nothing was saved. Please try again.");
  }
  const draft = parseDraft(reply.text);
  if (!draft) back("/admin/studio/generate", "error", "The AI reply could not be read. Nothing was saved. Please try again.");
  const problems = checkDraft(parsed.data.template, draft);
  if (problems.length > 0) {
    back("/admin/studio/generate", "error", `The draft failed the checks and was not saved: ${problems.slice(0, 4).join("; ")}.`.slice(0, 600));
  }
  const { error } = await supabase.rpc("content_create", {
    p_template: parsed.data.template,
    p_topic: parsed.data.topicId,
    p_outcome: null,
    p_difficulty: parsed.data.difficulty,
    p_title: String(draft.title).trim(),
    p_body: { play: draft.play, expected_answer: draft.expected_answer, prompt_version: GEN_PROMPT_VERSION },
    p_rubric: { steps: draft.steps, hint_ladder: draft.hint_ladder ?? [] },
    p_feeds_score: false,
    p_source: "ai",
    p_model: reply.model,
  });
  if (error) back("/admin/studio/generate", "error", friendly(error.message));
  revalidatePath("/admin/studio", "layout");
  back("/admin/studio/generate", "done", "Draft saved. It passed the automatic checks. Find it in the review queue and library.");
}

export async function submitContent(formData: FormData): Promise<void> {
  await requireRole("admin");
  const parsed = z.object({ contentId: z.string().uuid() }).safeParse({ contentId: formData.get("contentId") });
  if (!parsed.success) back("/admin/studio/generate", "error", "Something went wrong. Please try again.");
  const supabase = await createClient();
  const { error } = await supabase.rpc("content_submit", { p_content: parsed.data.contentId });
  if (error) back("/admin/studio/generate", "error", friendly(error.message));
  revalidatePath("/admin/studio", "layout");
  back("/admin/studio/generate", "done", "Sent to the review queue.");
}
