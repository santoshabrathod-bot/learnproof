"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";

// A parent sets a gift that opens at a level. The database checks it is their child and that they are a confirmed adult.
export async function addGift(formData: FormData) {
  const student = String(formData.get("studentId") ?? "");
  const title = String(formData.get("title") ?? "").trim();
  const level = Number(formData.get("level"));
  if (!student || !title || title.length > 80 || !Number.isInteger(level)) return;
  const supabase = await createClient();
  await supabase.rpc("rw_gift_add", { p_student: student, p_title: title, p_level: level });
  revalidatePath("/p");
}

export async function removeGift(formData: FormData) {
  const gift = String(formData.get("giftId") ?? "");
  if (!gift) return;
  const supabase = await createClient();
  await supabase.rpc("rw_gift_remove", { p_gift: gift });
  revalidatePath("/p");
}

// The child opens a gift. The database checks the level, so a gift cannot be opened early.
export async function claimGift(formData: FormData) {
  const gift = String(formData.get("giftId") ?? "");
  if (!gift) return;
  const supabase = await createClient();
  await supabase.rpc("rw_gift_claim", { p_gift: gift });
  revalidatePath("/s");
}
