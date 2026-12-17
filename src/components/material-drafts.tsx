"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { generateMaterialDraft, planMaterialConcepts } from "@/app/actions/material-drafts";
import { readMaterialFiles } from "@/app/actions/attachments";
import { FORMATS } from "@/lib/workout-formats";

// Asks for one draft in each of the six formats, one after another, and reports how many passed the automatic checks.
export function DraftMaker({ materialId, blocked }: { materialId: string; blocked?: string }) {
  const router = useRouter();
  const [busy, setBusy] = useState(false);
  const [log, setLog] = useState<string[]>([]);
  async function run() {
    setBusy(true);
    setLog([]);
    let ok = 0;
    const files = await readMaterialFiles(materialId);
    if (files.note && files.read === 0) setLog([files.note]);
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
