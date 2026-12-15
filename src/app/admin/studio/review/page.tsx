import type { Metadata } from "next";
import { decideContent } from "@/app/actions/studio";
import { Card, EmptyState, Notice, PageTitle } from "@/components/ui";
import { createClient } from "@/lib/supabase/server";
import { getContent, ROUTE_LABEL } from "@/lib/studio";

export const metadata: Metadata = { title: "Academic Review" };

type Version = { content_id: string; version: number; body: Record<string, unknown>; source: string };
type Rubric = { content_id: string; version: number; steps: unknown; hint_ladder: unknown };

export default async function Page({ searchParams }: { searchParams: Promise<{ error?: string; done?: string }> }) {
  const sp = await searchParams;
  const queue = (await getContent()).filter((i) => i.status === "in_review");
  const supabase = await createClient();
  const { data: versions } = queue.length
    ? await supabase.from("content_versions").select("content_id, version, body, source").in("content_id", queue.map((q) => q.id)).returns<Version[]>()
    : { data: [] as Version[] };
  const { data: rubrics } = queue.length
    ? await supabase.from("content_rubrics").select("content_id, version, steps, hint_ladder").in("content_id", queue.map((q) => q.id)).returns<Rubric[]>()
    : { data: [] as Rubric[] };
  return (
    <>
      <PageTitle title="Academic Review" subtitle="Approve or reject the current version. Approval runs the automatic checks first." />
      {sp.error ? <div className="mb-4"><Notice tone="error">{sp.error}</Notice></div> : null}
      {sp.done ? <div className="mb-4"><Notice tone="info">{sp.done}</Notice></div> : null}
      {queue.length === 0 ? (
        <EmptyState title="Nothing waiting for review">Items appear here once someone submits a draft.</EmptyState>
      ) : (
        <div className="space-y-4">
          {queue.map((q) => {
            const v = versions?.find((x) => x.content_id === q.id && x.version === q.current_version);
            const r = rubrics?.find((x) => x.content_id === q.id && x.version === q.current_version);
            return (
              <Card key={q.id} title={q.title}>
                <p className="text-xs text-muted">
                  {q.parameter_code} · {q.difficulty} · {q.topics.title} · version {q.current_version} ({v?.source === "ai" ? "AI draft" : "written by a person"}) · {ROUTE_LABEL[q.approval_route]}
                </p>
                <pre className="mt-3 max-h-96 overflow-auto rounded-lg bg-slate-50 p-3 text-xs">{JSON.stringify({ ...(v?.body ?? {}), steps: r?.steps, hint_ladder: r?.hint_ladder }, null, 2)}</pre>
                <form action={decideContent} className="mt-3 space-y-2">
                  <input type="hidden" name="contentId" value={q.id} />
                  <input type="hidden" name="version" value={q.current_version} />
                  <label className="block text-sm">Note (needed to reject)
                    <input name="note" maxLength={500} className="mt-1 block min-h-11 w-full rounded-lg border border-line px-3" />
                  </label>
                  <div className="flex gap-2">
                    <button name="decision" value="approve" type="submit" className="min-h-11 rounded-lg bg-violet-700 px-4 text-sm font-semibold text-white hover:bg-violet-800">Approve</button>
                    <button name="decision" value="reject" type="submit" className="min-h-11 rounded-lg border border-rose-300 px-4 text-sm font-semibold text-rose-700 hover:bg-rose-50">Reject</button>
                  </div>
                </form>
              </Card>
            );
          })}
        </div>
      )}
    </>
  );
}
