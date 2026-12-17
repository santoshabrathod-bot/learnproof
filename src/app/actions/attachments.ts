"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { extractPdfText } from "@/lib/pdf-text";
import { pdfPageCount, pdfSlice } from "@/lib/pdf-pages";
import { findFiguresWithVision, readPagesWithVision } from "@/lib/ai";
import { parseFigures } from "@/lib/figures";
import { SCAN_MAX_PAGES, SCAN_PAGES_PER_CALL } from "@/lib/attachments";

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

// After an upload: read the words out of a PDF or text file so the AI drafting step can use them. Done here, nothing leaves the site.
export async function extractAttachmentText(id: string, path: string, mime: string): Promise<{ ok: boolean; note: string }> {
  if (mime.startsWith("image/")) return { ok: false, note: "Use Read this scan with AI under the file to turn the photo into text." };
  if (mime !== "application/pdf" && mime !== "text/plain") return { ok: false, note: "Word files are kept for your team but their text is not read. Paste the key notes into the material." };
  const supabase = await createClient();
  const { data, error } = await supabase.storage.from("centre-files").download(path);
  if (error || !data) return { ok: false, note: "Could not read the file." };
  let text = "";
  try {
    const bytes = new Uint8Array(await data.arrayBuffer());
    text = mime === "text/plain" ? new TextDecoder().decode(bytes) : await extractPdfText(bytes);
  } catch {
    return { ok: false, note: "Could not read the words in this file." };
  }
  if (text.trim().length < 40) return { ok: false, note: "This PDF is a scan. Use Read this scan with AI under the file to turn it into text." };
  const { error: e2 } = await supabase.rpc("attachment_set_text", { p_id: id, p_text: text });
  return e2 ? { ok: false, note: "Could not save the text." } : { ok: true, note: `Read ${Math.round(text.length / 1000) || 1}k characters of text.` };
}

// Reads (or re-reads) the text of every PDF and text file on a material, so older uploads work too.
export async function readMaterialFiles(materialId: string): Promise<{ read: number; note: string | null }> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("attachments_list", { p_kind: "material", p_parents: [materialId] });
  const files = (data as { id: string; path: string; mime: string; text_chars: number }[] | null) ?? [];
  let read = files.filter((f) => f.text_chars > 0).length; // text already saved (typed, read by AI, or corrected) is kept as it is
  let note: string | null = null;
  for (const f of files) {
    if (f.text_chars > 0 || (f.mime !== "application/pdf" && f.mime !== "text/plain")) continue;
    const r = await extractAttachmentText(f.id, f.path, f.mime);
    if (r.ok) read++;
    else note = r.note;
  }
  return { read, note };
}


// Reads a few pages of a scanned PDF (or one photo) with the AI. The database checks the caller and the centre's AI switch
// and logs the send. Returns the text of those pages and the total page count.
export async function readScanChunk(id: string, from: number): Promise<{ ok: boolean; text: string; pages: number; message?: string }> {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("attachment_ai_read", { p_id: id });
  if (error || !data) {
    return { ok: false, text: "", pages: 0, message: error?.message && !error.message.includes("not allowed") ? error.message : "You cannot read this file with AI." };
  }
  const f = data as { path: string; mime: string };
  const { data: blob, error: e2 } = await supabase.storage.from("centre-files").download(f.path);
  if (e2 || !blob) return { ok: false, text: "", pages: 0, message: "Could not open the file." };
  let bytes: Uint8Array = new Uint8Array(await blob.arrayBuffer());
  let pages = 1;
  try {
    if (f.mime === "application/pdf") {
      pages = await pdfPageCount(bytes);
      bytes = await pdfSlice(bytes, from, Math.min(from + SCAN_PAGES_PER_CALL - 1, SCAN_MAX_PAGES));
    } else if (f.mime !== "image/png" && f.mime !== "image/jpeg") {
      return { ok: false, text: "", pages: 0, message: "Only PDFs and photos can be read this way." };
    }
    const text = await readPagesWithVision({ mime: f.mime, base64: Buffer.from(bytes).toString("base64") });
    return { ok: true, text, pages };
  } catch (e) {
    console.error("readScanChunk failed", e instanceof Error ? e.message : e);
    return { ok: false, text: "", pages, message: e instanceof Error && e.message.startsWith("The AI service") ? e.message : "These pages could not be read. The PDF may be damaged or protected." };
  }
}

export async function getAttachmentText(id: string): Promise<string> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("attachment_text_get", { p_id: id });
  return (data as string | null) ?? "";
}

export async function saveAttachmentText(id: string, text: string): Promise<boolean> {
  const supabase = await createClient();
  const { error } = await supabase.rpc("attachment_set_text", { p_id: id, p_text: text });
  revalidatePath("/c/materials");
  return !error;
}

// Looks at a few pages of a PDF or photo and saves the figures found, redrawn as safe drawings the owner can check.
// The database checks the caller and the centre's AI switch and logs the send. `from` is the first page of this group.
export async function captureFiguresChunk(id: string, from: number): Promise<{ ok: boolean; found: number; pages: number; message?: string }> {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("attachment_ai_read", { p_id: id });
  if (error || !data) {
    return { ok: false, found: 0, pages: 0, message: error?.message && !error.message.includes("not allowed") ? error.message : "You cannot read this file with AI." };
  }
  const f = data as { path: string; mime: string };
  const { data: blob, error: e2 } = await supabase.storage.from("centre-files").download(f.path);
  if (e2 || !blob) return { ok: false, found: 0, pages: 0, message: "Could not open the file." };
  let bytes: Uint8Array = new Uint8Array(await blob.arrayBuffer());
  let pages = 1;
  let sent = 1;
  try {
    if (f.mime === "application/pdf") {
      pages = await pdfPageCount(bytes);
      const to = Math.min(from + SCAN_PAGES_PER_CALL - 1, SCAN_MAX_PAGES, pages);
      sent = to - from + 1;
      bytes = await pdfSlice(bytes, from, to);
    } else if (f.mime !== "image/png" && f.mime !== "image/jpeg") {
      return { ok: false, found: 0, pages: 0, message: "Only PDFs and photos can be searched for figures." };
    }
    if (from === 1) await supabase.rpc("material_figures_reset", { p_attachment: id });
    const reply = await findFiguresWithVision({ mime: f.mime, base64: Buffer.from(bytes).toString("base64") });
    const figs = parseFigures(reply, from, sent);
    let saved = 0;
    for (const g of figs) {
      const { error: e3 } = await supabase.rpc("material_figure_add", { p_attachment: id, p_page: g.page, p_label: g.label, p_caption: g.caption, p_svg: g.svg });
      if (e3) {
        if (/60 figures/.test(e3.message)) return { ok: false, found: saved, pages, message: e3.message };
        continue;
      }
      saved++;
    }
    revalidatePath("/c/materials");
    return { ok: true, found: saved, pages };
  } catch (e) {
    console.error("captureFiguresChunk failed", e instanceof Error ? e.message : e);
    return { ok: false, found: 0, pages, message: e instanceof Error && e.message.startsWith("The AI service") ? e.message : "These pages could not be searched for figures." };
  }
}

export async function removeFigure(id: string) {
  const supabase = await createClient();
  await supabase.rpc("material_figure_remove", { p_id: id });
  revalidatePath("/c/materials");
}
