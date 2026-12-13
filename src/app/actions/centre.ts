"use server";

import { revalidatePath } from "next/cache";
import { redirect } from "next/navigation";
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
