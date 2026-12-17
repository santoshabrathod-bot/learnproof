import { cleanSvg } from "@/lib/svg-safe";

export type MaterialFigure = { id: string; material_id: string; attachment_id: string; page: number; label: string; caption: string; svg: string };
export type FoundFigure = { page: number; label: string; caption: string; svg: string };

const obj = (v: unknown): v is Record<string, unknown> => typeof v === "object" && v !== null && !Array.isArray(v);

// Reads the vision model's reply for one group of pages. `firstPage` is the page number of the first page sent.
// Every drawing is cleaned; one that cannot be cleaned is dropped, never repaired. Labels must be present, captions must say something.
export function parseFigures(text: string, firstPage: number, pagesSent: number): FoundFigure[] {
  const s = text.indexOf("{"), e = text.lastIndexOf("}");
  if (s < 0 || e <= s) return [];
  let v: unknown;
  try { v = JSON.parse(text.slice(s, e + 1)); } catch { return []; }
  const list = obj(v) && Array.isArray(v.figures) ? v.figures : [];
  const out: FoundFigure[] = [];
  const seen = new Set<string>();
  for (const f of list) {
    if (!obj(f)) continue;
    const svg = cleanSvg(String(f.svg ?? ""));
    const caption = String(f.caption ?? "").replace(/\s+/g, " ").trim();
    const label = String(f.label ?? "").replace(/\s+/g, " ").trim().slice(0, 80) || "Figure";
    if (!svg || caption.length < 5) continue;
    const rel = Number(f.page);
    const page = firstPage + (Number.isInteger(rel) && rel >= 1 && rel <= pagesSent ? rel - 1 : 0);
    const key = `${page}|${label.toLowerCase()}`;
    if (seen.has(key)) continue;
    seen.add(key);
    out.push({ page, label, caption: caption.slice(0, 600), svg });
    if (out.length >= 10) break;
  }
  return out;
}
