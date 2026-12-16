"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
import { z } from "zod";
import { createClient } from "@/lib/supabase/server";
import { batchSchema, centreSchema, codeSchema } from "@/lib/validation";
import type { ActionState } from "./types";

export async function createCentre(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const parsed = centreSchema.safeParse({
    name: formData.get("name"),
    city: formData.get("city") ?? "",
  });
  if (!parsed.success) {
    const fe: Record<string, string> = {};
    for (const i of parsed.error.issues) fe[String(i.path[0])] ??= i.message;
    return { error: "Please fix the highlighted fields.", fieldErrors: fe };
  }
  const supabase = await createClient();
  const { error } = await supabase.rpc("create_institution", {
    p_name: parsed.data.name,
    p_city: parsed.data.city,
  });
  if (error) return { error: "Could not create the centre. Please try again." };
  redirect("/c");
}

export async function joinCentre(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const parsed = codeSchema.safeParse({ code: formData.get("code") });
  if (!parsed.success)
    return {
      error: parsed.error.issues[0].message,
      fieldErrors: { code: parsed.error.issues[0].message },
    };
  const supabase = await createClient();
  const { error } = await supabase.rpc("redeem_teacher_invite", {
    p_code: parsed.data.code,
  });
  if (error) return { error: "That code is not valid or has expired." };
  redirect("/c");
}

export async function createBatch(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const parsed = batchSchema.safeParse({
    name: formData.get("name"),
    classLevel: formData.get("classLevel") || undefined,
  });
  if (!parsed.success)
    return {
      error: parsed.error.issues[0].message,
      fieldErrors: { name: parsed.error.issues[0].message },
    };
  const supabase = await createClient();
  const { error } = await supabase.from("batches").insert({
    institution_id: String(formData.get("institutionId")),
    name: parsed.data.name,
    class_level: parsed.data.classLevel ?? null,
  });
  if (error)
    return {
      error:
        error.code === "23505"
          ? "You already have a batch with that name."
          : "Could not create the batch.",
    };
  revalidatePath("/c");
  return { ok: true, message: "Batch created." };
}

export async function createInvite(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const kind = String(formData.get("kind"));
  const batch = String(formData.get("batchId") ?? "") || null;
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("create_institution_invite", {
    p_institution: String(formData.get("institutionId")),
    p_kind: kind,
    p_batch: batch,
    p_max_uses: kind === "student" ? 50 : 1,
  });
  if (error)
    return {
      error: error.message.includes("only the centre owner")
        ? "Only the centre owner can invite teachers."
        : "Could not create the code.",
    };
  return {
    ok: true,
    code: String(data),
    message:
      kind === "teacher"
        ? "Give this code to your teacher. It works once."
        : "Give this code to parents. Each parent enters it to enrol their child and agree to share results.",
  };
}

const profileSchema = z.object({
  institutionId: z.string().uuid(),
  name: z.string().trim().min(2, "Enter the name").max(120),
  city: z.string().trim().max(80).optional().default(""),
  kind: z.enum(["school", "tuition_centre"]),
  tagline: z.string().trim().max(120, "Keep it under 120 characters").optional().default(""),
  accent: z
    .string()
    .trim()
    .regex(/^(#[0-9a-fA-F]{6})?$/, "Use a colour like #0D9488")
    .optional()
    .default(""),
});

// Only the owner can change the profile; the database function checks that again.
export async function updateCentreProfile(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = profileSchema.safeParse({
    institutionId: formData.get("institutionId"),
    name: formData.get("name"),
    city: formData.get("city") ?? "",
    kind: formData.get("kind"),
    tagline: formData.get("tagline") ?? "",
    accent: formData.get("accent") ?? "",
  });
  if (!parsed.success) {
    const fe: Record<string, string> = {};
    for (const i of parsed.error.issues) fe[String(i.path[0])] ??= i.message;
    return { error: "Please fix the highlighted fields.", fieldErrors: fe };
  }
  const supabase = await createClient();
  const { error } = await supabase.rpc("update_institution_profile", {
    p_institution: parsed.data.institutionId,
    p_name: parsed.data.name,
    p_city: parsed.data.city,
    p_kind: parsed.data.kind,
    p_tagline: parsed.data.tagline,
    p_accent: parsed.data.accent,
  });
  if (error) return { error: "Only the owner can change this, or the values are not valid." };
  revalidatePath("/c");
  return { ok: true, message: "Saved." };
}

export async function assignBatchTeacher(formData: FormData) {
  const batch = String(formData.get("batchId") ?? "");
  const profile = String(formData.get("profileId") ?? "");
  if (!batch || !profile) return;
  const supabase = await createClient();
  await supabase.rpc("assign_batch_teacher", { p_batch: batch, p_profile: profile });
  revalidatePath("/c");
}

export async function removeBatchTeacher(formData: FormData) {
  const batch = String(formData.get("batchId") ?? "");
  const profile = String(formData.get("profileId") ?? "");
  if (!batch || !profile) return;
  const supabase = await createClient();
  await supabase.rpc("unassign_batch_teacher", { p_batch: batch, p_profile: profile });
  revalidatePath("/c");
}

// Notice board. The database decides who may post where: owners anywhere, teachers only to their own batches.
export async function postNotice(formData: FormData) {
  const inst = String(formData.get("institutionId") ?? "");
  const batch = String(formData.get("batchId") ?? "") || null;
  const title = String(formData.get("title") ?? "").trim();
  const body = String(formData.get("body") ?? "").trim();
  if (!inst || !title || !body || title.length > 80 || body.length > 500) return;
  const supabase = await createClient();
  await supabase.rpc("notice_post", { p_institution: inst, p_batch: batch, p_title: title, p_body: body });
  revalidatePath("/c");
}

export async function removeNotice(formData: FormData) {
  const id = String(formData.get("noticeId") ?? "");
  if (!id) return;
  const supabase = await createClient();
  await supabase.rpc("notice_remove", { p_notice: id });
  revalidatePath("/c");
}

// A teacher writes a short note about one child. It goes to the parent first.
export async function sendTeacherNote(formData: FormData) {
  const student = String(formData.get("studentId") ?? "");
  const body = String(formData.get("body") ?? "").trim();
  if (!student || !body || body.length > 500) return;
  const supabase = await createClient();
  await supabase.rpc("teacher_note_add", { p_student: student, p_body: body });
  revalidatePath("/c");
}
