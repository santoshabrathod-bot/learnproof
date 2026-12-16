import type { SupabaseClient } from "@supabase/supabase-js";

export const ATTACH_TYPES = [
  "application/pdf",
  "image/png",
  "image/jpeg",
  "text/plain",
  "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
];
export const ATTACH_ACCEPT = ".pdf,.docx,.txt,.png,.jpg,.jpeg";
export const ATTACH_MAX_BYTES = 10 * 1024 * 1024;
export const SCAN_MAX_PAGES = 30; // pages read per scanned PDF in one run
export const SCAN_PAGES_PER_CALL = 2;

export type AttachedFile = { id: string; parent: string; name: string; mime: string; size: number; path: string; can_remove: boolean; text_chars: number; url: string | null };

// Files the caller may open, each with a link that works for an hour. The database decides which files come back.
export async function getAttachments(supabase: SupabaseClient, kind: "material" | "paper", parents: string[]): Promise<Record<string, AttachedFile[]>> {
  if (parents.length === 0) return {};
  const { data } = await supabase.rpc("attachments_list", { p_kind: kind, p_parents: parents });
  const rows = ((data as Omit<AttachedFile, "url">[] | null) ?? []);
  const out: Record<string, AttachedFile[]> = {};
  if (rows.length === 0) return out;
  const { data: signed } = await supabase.storage.from("centre-files").createSignedUrls(rows.map((r) => r.path), 3600);
  const urls = new Map((signed ?? []).map((s) => [s.path, s.signedUrl]));
  for (const r of rows) (out[r.parent] ??= []).push({ ...r, url: urls.get(r.path) ?? null });
  return out;
}
