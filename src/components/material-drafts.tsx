"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { generateMaterialDraft, planMaterialConcepts } from "@/app/actions/material-drafts";
import { readMaterialFiles } from "@/app/actions/attachments";
import { FORMATS } from "@/lib/workout-formats";
import { canHoldFigures, captureFigures, hasCheckedFigures } from "@/components/figures";
import type { AttachedFile } from "@/lib/attachments";

// Asks for one draft in each of the six formats, one after another, and reports how many passed the automatic checks.
export function DraftMaker({ materialId, blocked, files = [], figureCount = 0 }: { materialId: string; blocked?: string; files?: AttachedFile[]; figureCount?: number }) {
  const router = useRouter();
  const [busy, setBusy] = useState(false);
  const [log, setLog] = useState<string[]>([]);
  async function run() {
    setBusy(true);
    setLog([]);
    let ok = 0;
    const readRes = await readMaterialFiles(materialId);
    if (readRes.note && readRes.read === 0) setLog([readRes.note]);
    // Figures first: if this material has PDFs or photos that were never searched for figures, do that now so questions can use them.
    const toSearch = figureCount === 0 ? files.filter((f) => canHoldFigures(f) && !hasCheckedFigures(f)) : [];
    if (toSearch.length) {
      let total = 0;
      for (const f of toSearch) {
        const r = await captureFigures(f, (m) => setLog((l) => [...l.filter((x) => !x.startsWith("…")), `… ${m}`]));
        total += r.found;
        if (r.stopped && !/first \d+ pages/.test(r.stopped)) { setLog((l) => [...l.filter((x) => !x.startsWith("…")), `✗ Figures: ${r.stopped}`]); break; }
      }
      setLog((l) => [...l.filter((x) => !x.startsWith("…")), `${total ? "✓" : "–"} ${total} figure${total === 1 ? "" : "s"} found in your files${total ? " (check them under Figures and diagrams)" : ""}.`]);
    }
    setLog((l) => [...l, "… Reading the whole material and choosing the ideas worth testing"]);
    const plan = await planMaterialConcepts(materialId);
    setLog((l) => l.filter((x) => !x.startsWith("…")));
    if (!plan.ok || !plan.concepts?.length) {
      setLog((l) => [...l, `✗ ${plan.message}`, "0 drafts were made."]);
      setBusy(false);
      return;
    }
    setLog((l) => [...l, `Ideas chosen: ${plan.concepts!.map((c) => c.name).join(" · ")}`]);
    let spare = 0;
    for (const f of FORMATS) {
      const idx = plan.assignments?.[f.code] ?? spare++ % plan.concepts.length;
      const concept = plan.concepts[idx];
      setLog((l) => [...l.filter((x) => !x.startsWith("…")), `… ${f.name} (${f.skill}) on "${concept.name}"`]);
      let r = await generateMaterialDraft(materialId, f.code, "foundation", concept);
      if (!r.ok && r.retry) {
        setLog((l) => [...l.filter((x) => !x.startsWith("…")), `… ${f.name}: trying once more`]);
        r = await generateMaterialDraft(materialId, f.code, "foundation", concept, r.retry);
      }
      if (r.ok) ok++;
      const why = r.message.includes("no readable text") ? 'This material has no text yet. Under its file, press "Read this scan with AI", check the text, then try again.' : r.message;
      setLog((l) => [...l.filter((x) => !x.startsWith("…")), `${r.ok ? "✓" : "✗"} ${f.name}: ${r.ok ? "strong draft saved" : why}`]);
      if (!r.ok && /switched off|approved|no readable|key|Use "Read|Read this scan/i.test(r.message)) break;
    }
    setLog((l) => [...l, `${ok} of ${FORMATS.length} strong drafts saved for your review. Weak ones were dropped on purpose.`]);
    setBusy(false);
    router.refresh();
  }
  return (
    <div className="mt-2 text-xs">
      <button type="button" disabled={busy || Boolean(blocked)} onClick={run} className="inline-flex min-h-9 items-center rounded-lg border border-line bg-white px-3 py-1 font-semibold hover:bg-slate-50 disabled:opacity-60">
        {busy ? "Drafting…" : "Draft quality practice items with AI (up to six skills)"}
      </button>
      {blocked ? <p className="mt-1 text-muted">{blocked}</p> : null}
      {log.length ? <ul className="mt-1 space-y-0.5" role="status">{log.map((l, i) => <li key={i}>{l}</li>)}</ul> : null}
    </div>
  );
}
