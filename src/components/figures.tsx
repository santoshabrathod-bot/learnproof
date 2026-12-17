"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { captureFiguresChunk, removeFigure } from "@/app/actions/attachments";
import { SCAN_MAX_PAGES, SCAN_PAGES_PER_CALL, type AttachedFile } from "@/lib/attachments";
import type { MaterialFigure } from "@/lib/figures";
import { svgDataUrl } from "@/lib/svg-safe";

export const canHoldFigures = (f: AttachedFile) => f.mime === "application/pdf" || f.mime === "image/png" || f.mime === "image/jpeg";

// Searches one file page group by page group. Returns how many figures were saved, and a message if it stopped early.
export async function captureFigures(file: AttachedFile, say: (m: string) => void): Promise<{ found: number; stopped?: string }> {
  let from = 1;
  let pages = 0;
  let found = 0;
  try {
    for (;;) {
      say(pages ? `Looking at pages ${from} to ${Math.min(from + SCAN_PAGES_PER_CALL - 1, pages, SCAN_MAX_PAGES)} of ${pages} in ${file.name}…` : `Looking at the first pages of ${file.name}…`);
      const r = await captureFiguresChunk(file.id, from);
      found += r.found;
      if (!r.ok) return { found, stopped: r.message ?? "Could not search this file." };
      pages = r.pages;
      from += SCAN_PAGES_PER_CALL;
      if (from > Math.min(pages, SCAN_MAX_PAGES)) break;
    }
  } catch {
    return { found, stopped: "The server stopped before it finished (a slow reply). Press the button again." };
  }
  try { localStorage.setItem(`figs:${file.id}`, "1"); } catch { /* ignore */ }
  return { found, stopped: pages > SCAN_MAX_PAGES ? `Only the first ${SCAN_MAX_PAGES} pages are searched at a time.` : undefined };
}

export function hasCheckedFigures(file: AttachedFile): boolean {
  try { return localStorage.getItem(`figs:${file.id}`) === "1"; } catch { return false; }
}

// The figures found in a material's files, drawn so the owner can check each one and remove any that is wrong.
export function FiguresPanel({ figures, files, aiOn, canEdit }: { figures: MaterialFigure[]; files: AttachedFile[]; aiOn: boolean; canEdit: boolean }) {
  const router = useRouter();
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState<string | null>(null);
  const searchable = files.filter(canHoldFigures);
  if (figures.length === 0 && (!canEdit || searchable.length === 0)) return null;
  async function run() {
    setBusy(true);
    let total = 0;
    let stop: string | undefined;
    for (const f of searchable) {
      const r = await captureFigures(f, setMsg);
      total += r.found;
      if (r.stopped) { stop = r.stopped; if (!/first \d+ pages/.test(r.stopped)) break; }
    }
    setMsg(`${total} figure${total === 1 ? "" : "s"} found and saved.${total === 0 ? " Nothing here could be redrawn faithfully." : " Check each drawing against your page, and remove any that is wrong."}${stop ? " " + stop : ""}`);
    setBusy(false);
    router.refresh();
  }
  return (
    <details className="mt-2 rounded-lg border border-line p-2" open={figures.length > 0}>
      <summary className="cursor-pointer text-xs font-semibold">Figures and diagrams ({figures.length})</summary>
      <div className="mt-2 text-xs">
        {canEdit && searchable.length > 0 ? (
          aiOn ? (
            <button type="button" disabled={busy} onClick={run} className="inline-flex min-h-9 items-center rounded-lg border border-line bg-white px-3 py-1 font-semibold hover:bg-slate-50 disabled:opacity-60">
              {busy ? "Looking…" : figures.length ? "Search my files for figures again" : "Find figures and diagrams in my files"}
            </button>
          ) : <p className="text-muted">Switch outside AI on in the Centre page to capture figures from your files.</p>
        ) : null}
        {msg ? <p role="status" className="mt-1 text-muted">{msg}</p> : null}
        {figures.length > 0 ? (
          <ul className="mt-2 grid gap-2 sm:grid-cols-2">
            {figures.map((f) => (
              <li key={f.id} className="rounded-lg border border-line p-2">
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src={svgDataUrl(f.svg)} alt={f.caption} className="h-36 w-full rounded bg-white object-contain" />
                <p className="mt-1 font-medium">{f.label} <span className="font-normal text-muted">· page {f.page}</span></p>
                <p className="text-muted">{f.caption}</p>
                {canEdit ? <button type="button" className="mt-1 text-red-700 underline" onClick={async () => { await removeFigure(f.id); router.refresh(); }}>Remove</button> : null}
              </li>
            ))}
          </ul>
        ) : null}
        <p className="mt-2 text-muted">These are redrawn by AI from your pages so questions can show them. Compare each with your page; remove any that is not right. Questions only use figures you keep.</p>
      </div>
    </details>
  );
}
