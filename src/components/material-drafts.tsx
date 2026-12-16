"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { generateMaterialDraft } from "@/app/actions/material-drafts";
import { FORMATS } from "@/lib/workout-formats";

// Asks for one draft in each of the six formats, one after another, and reports how many passed the automatic checks.
export function DraftMaker({ materialId }: { materialId: string }) {
  const router = useRouter();
  const [busy, setBusy] = useState(false);
  const [log, setLog] = useState<string[]>([]);
  async function run() {
    setBusy(true);
    setLog([]);
    let ok = 0;
    for (const f of FORMATS) {
      setLog((l) => [...l.filter((x) => !x.startsWith("…")), `… ${f.name} (${f.skill})`]);
      const r = await generateMaterialDraft(materialId, f.code, "foundation");
      if (r.ok) ok++;
      setLog((l) => [...l.filter((x) => !x.startsWith("…")), `${r.ok ? "✓" : "✗"} ${f.name}: ${r.ok ? "draft saved" : r.message}`]);
      if (!r.ok && /switched off|approved|no readable|key/i.test(r.message)) break;
    }
    setLog((l) => [...l, `${ok} of ${FORMATS.length} drafts passed the checks and wait for review.`]);
    setBusy(false);
    router.refresh();
  }
  return (
    <div className="mt-2 text-xs">
      <button type="button" disabled={busy} onClick={run} className="inline-flex min-h-9 items-center rounded-lg border border-line bg-white px-3 py-1 font-semibold hover:bg-slate-50 disabled:opacity-60">
        {busy ? "Drafting…" : "Draft practice items with AI (all six skills)"}
      </button>
      {log.length ? <ul className="mt-1 space-y-0.5" role="status">{log.map((l, i) => <li key={i}>{l}</li>)}</ul> : null}
    </div>
  );
}
