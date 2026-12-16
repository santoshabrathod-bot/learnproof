"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";

type Kind = "material" | "paper";

// Step 1 of an upload. The database checks who the caller is, the file type and size, and gives back the path to upload to.
export async function registerAttachment(kind: Kind, parent: string, name: string, mime: string, size: number) {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("attachment_register", { p_kind: kind, p_parent: parent, p_name: name, p_mime: mime, p_size: size });
  if (error) return { ok: false as const, error: error.message === "not allowed" ? "You cannot attach files here." : error.message };
  const d = data as { id: string; path: string };
  return { ok: true as const, id: d.id, path: d.path };
}

export async function removeAttachment(id: string, path: string, revalidate: string) {
  const supabase = await createClient();
  await supabase.storage.from("centre-files").remove([path]);
  await supabase.rpc("attachment_remove", { p_id: id });
  revalidatePath(revalidate);
}
