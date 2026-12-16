import { notFound } from "next/navigation";
import Link from "next/link";
import type { Metadata } from "next";
import { Card, PageTitle } from "@/components/ui";
import { createClient } from "@/lib/supabase/server";
import { BAND_LABEL, BAND_STYLE, type BandCode } from "@/lib/cognitive";

export const metadata: Metadata = { title: "Batch heatmap" };

type Heat = {
  students: number;
  with_results: number;
  min_group: number;
  parameters: { code: string; name: string; n: number; shown: boolean; bands: Record<string, number> | null }[];
};
const ORDER: BandCode[] = ["priority_focus", "emerging", "developing", "mastered"];

export default async function BatchHeatmap({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const supabase = await createClient();
  const { data: batch } = await supabase.from("batches").select("id, name, class_level").eq("id", id).maybeSingle();
  if (!batch) notFound();
  const { data } = await supabase.rpc("batch_heatmap", { p_batch: id });
  const heat = data as Heat | null;
  if (!heat) notFound();
  return (
    <>
      <p className="mb-2 text-sm"><Link href="/c" className="text-accent underline">← Centre</Link></p>
      <PageTitle title={`${batch.name}: skill heatmap`} subtitle={`${heat.with_results} of ${heat.students} students have a cognitive check result you may see.`} />
      <Card title="How the batch is doing on each skill">
        <ul className="space-y-3">
          {heat.parameters.map((p) => (
            <li key={p.code}>
              <p className="text-sm font-medium">{p.code} · {p.name} <span className="text-xs font-normal text-muted">({p.n} students)</span></p>
              {p.shown && p.bands ? (
                <div className="mt-1 flex h-6 overflow-hidden rounded-lg border border-line text-xs font-medium" role="img" aria-label={ORDER.map((b) => `${BAND_LABEL[b]} ${p.bands?.[b] ?? 0}`).join(", ")}>
                  {ORDER.filter((b) => (p.bands?.[b] ?? 0) > 0).map((b) => (
                    <span key={b} className={`grid place-items-center text-white ${BAND_STYLE[b].bar}`} style={{ width: `${(100 * (p.bands?.[b] ?? 0)) / p.n}%` }}>
                      {p.bands?.[b]}
                    </span>
                  ))}
                </div>
              ) : (
                <p className="mt-1 text-xs text-muted">Hidden until at least {heat.min_group} students have a result, so no one can be picked out.</p>
              )}
            </li>
          ))}
        </ul>
        <p className="mt-3 flex flex-wrap gap-3 text-xs">
          {ORDER.map((b) => <span key={b} className={`rounded border px-2 py-0.5 ${BAND_STYLE[b].chip}`}>{BAND_LABEL[b]}</span>)}
        </p>
        <p className="mt-3 text-xs text-muted">
          Counts only, no names. It shows each student&apos;s latest check, only for students whose parents shared results with your centre.
          It describes the batch, not individuals, and is not a ranking.
        </p>
      </Card>
    </>
  );
}
