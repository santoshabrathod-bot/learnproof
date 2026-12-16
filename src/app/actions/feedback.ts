"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { z } from "zod";
import { AI_MODEL, FEEDBACK_PROMPT_VERSION, aiConfigured, writeFeedback } from "@/lib/ai";
import { getFeedback, getReview } from "@/lib/assessment";
import { getProfile } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";
import type { ActionState } from "./types";

const schema = z.object({ assessmentId: z.string().uuid() });

// Only the student or their parent can ask for written feedback. Row-level security decides
// whether the review can be read at all, and the database function repeats the check on save.
export async function generateFeedback(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = schema.safeParse({ assessmentId: formData.get("assessmentId") });
  if (!parsed.success) return { error: "Something went wrong. Please try again." };
  const profile = await getProfile();
  if (!profile) redirect("/login");
  if (!aiConfigured()) return { error: "Written feedback is not switched on yet." };

  // The parent's choice is checked before anything is sent to the AI.
  const supabase = await createClient();
  const { data: allowed } = await supabase.rpc("ai_allowed_for_assessment", { p_assessment: parsed.data.assessmentId });
  if (allowed !== true) {
    return { error: "Written feedback is switched off for this child. A parent can switch it on under Privacy choices." };
  }

  const review = await getReview(parsed.data.assessmentId);
  if (!review) return { error: "This report has no question review to explain." };
  if (await getFeedback(parsed.data.assessmentId)) return { error: "Feedback has already been written for this report." };
  const wrong = review.items.filter((i) => i.status === "incorrect" && i.validation !== "needs_review");
  if (wrong.length === 0) return { error: "There are no wrong answers to explain." };

  let items;
  try {
    items = await writeFeedback(wrong);
  } catch (e) {
    // The reason holds no secrets: an HTTP status and the API's own error type and message.
    const why = e instanceof Error ? e.message : "unknown";
    console.error("feedback generation failed:", why);
    return { error: `We could not write the feedback just now (${why}). Please try again in a few minutes.` };
  }
  const { error } = await supabase.rpc("save_review_feedback", {
    p_assessment: parsed.data.assessmentId,
    p_items: items,
    p_model: AI_MODEL,
    p_prompt: FEEDBACK_PROMPT_VERSION,
  });
  if (error) return { error: "We could not save the feedback. Please try again." };
  revalidatePath("/", "layout");
  return { ok: true };
}
