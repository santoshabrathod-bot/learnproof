"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { topicSchema } from "@/lib/validation";
import type { ActionState } from "./types";

export async function registerTopic(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const parsed = topicSchema.safeParse({
    studentId: formData.get("studentId"),
    topicId: formData.get("topicId") || undefined,
    chapterId: formData.get("chapterId") || undefined,
    customTitle: formData.get("customTitle") ?? "",
    source: formData.get("source"),
    learnedOn: formData.get("learnedOn"),
    confidence: formData.get("confidence") || undefined,
  });
  if (!parsed.success) {
    const fe: Record<string, string> = {};
    for (const i of parsed.error.issues)
      fe[String(i.path[0] ?? "topicId")] ??= i.message;
    return { error: parsed.error.issues[0].message, fieldErrors: fe };
  }
  const v = parsed.data;
  const supabase = await createClient();
  const { error } = v.topicId
    ? await supabase.rpc("register_topic", {
        p_student: v.studentId,
        p_topic: v.topicId,
        p_source: v.source,
        p_learned_on: v.learnedOn,
        p_confidence: v.confidence ?? null,
      })
    : await supabase.rpc("register_custom_topic", {
        p_student: v.studentId,
        p_chapter: v.chapterId!,
        p_title: v.customTitle,
        p_source: v.source,
        p_learned_on: v.learnedOn,
        p_confidence: v.confidence ?? null,
      });
  if (error) {
    const msg = error.message;
    if (msg.includes("consent"))
      return {
        error:
          "A parent needs to link this account and give consent before topics can be registered.",
      };
    if (msg.includes("date learned"))
      return {
        error:
          "The date learned must be in the last 3 years and not in the future.",
        fieldErrors: { learnedOn: "Check the date" },
      };
    return { error: "Could not save the topic. Please try again." };
  }
  revalidatePath("/s");
  revalidatePath("/p");
  revalidatePath("/p/children/[id]", "page");
  return {
    ok: true,
    message:
      "Topic registered. You can start an assessment when assessments open in the next release.",
  };
}
