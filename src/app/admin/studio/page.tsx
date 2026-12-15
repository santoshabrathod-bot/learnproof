import type { Metadata } from "next";
import { Card, Notice, PageTitle } from "@/components/ui";
import { setRoutePolicy } from "@/app/actions/studio";
import { createClient } from "@/lib/supabase/server";
import { getContent, ROUTE_LABEL, STATUS_LABEL } from "@/lib/studio";

export const metadata: Metadata = { title: "Content Dashboard" };

const PARAMS = [
  ["P1", "Recall"], ["P2", "Concept Clarity"], ["P3", "Logical Reasoning"],
  ["P4", "Application"], ["P5", "Comprehension"], ["P6", "Independent Solving"],
];

export default async function Page({ searchParams }: { searchParams: Promise<{ error?: string; done?: string }> }) {
  const sp = await searchParams;
  const items = await getContent();
  const supabase = await createClient();
  const { data: cfg } = await supabase
    .from("app_config_current")
    .select("key, value")
    .in("key", ["content.route_default", "content.route_feeds_score"])
    .returns<{ key: string; value: string }[]>();
  const route = (k: string) => cfg?.find((c) => c.key === k)?.value ?? "admin";
  const count = (s: string) => items.filter((i) => i.status === s).length;
  const max = Math.max(1, ...PARAMS.map(([c]) => items.filter((i) => i.parameter_code === c).length));
  return (
    <>
      <PageTitle title="Content Dashboard" subtitle="Where the content stands today. Nothing here is shown to students yet." />
      {sp.error ? <div className="mb-4"><Notice tone="error">{sp.error}</Notice></div> : null}
      {sp.done ? <div className="mb-4"><Notice tone="info">{sp.done}</Notice></div> : null}
      <div className="mb-6 grid grid-cols-2 gap-3 lg:grid-cols-4">
        {(["draft", "in_review", "approved", "rejected"] as const).map((s) => (
          <div key={s} className="rounded-2xl border border-slate-200 bg-white p-4">
            <p className="text-3xl font-semibold text-[#14213d]">{count(s)}</p>
            <p className="text-sm text-slate-600">{STATUS_LABEL[s]}</p>
          </div>
        ))}
      </div>
      <div className="grid gap-4 lg:grid-cols-2">
        <Card title="Content by cognitive parameter">
          <ul className="space-y-2 text-sm">
            {PARAMS.map(([code, name]) => {
              const n = items.filter((i) => i.parameter_code === code).length;
              return (
                <li key={code} className="grid grid-cols-[8rem_1fr_2rem] items-center gap-2">
                  <span>{code} {name}</span>
                  <span className="h-3 rounded-full bg-slate-100"><span className="block h-3 rounded-full bg-teal-500" style={{ width: `${(n / max) * 100}%` }} /></span>
                  <span className="text-right text-slate-600">{n}</span>
                </li>
              );
            })}
          </ul>
        </Card>
        <Card title="Approval routes">
          <p className="mb-3 text-sm text-muted">Who approves new content. Each item can still be changed on its own. Content that feeds a score can never be real-time.</p>
          {([["content.route_default", "Practice content"], ["content.route_feeds_score", "Content that feeds a score"]] as const).map(([key, label]) => (
            <form key={key} action={setRoutePolicy} className="mb-3 flex flex-wrap items-end gap-2">
              <input type="hidden" name="key" value={key} />
              <label className="text-sm">{label}
                <select name="value" defaultValue={route(key)} className="mt-1 block min-h-11 rounded-lg border border-line bg-white px-3">
                  {Object.entries(ROUTE_LABEL).filter(([v]) => key === "content.route_default" || v !== "realtime").map(([v, l]) => <option key={v} value={v}>{l}</option>)}
                </select>
              </label>
              <button type="submit" className="min-h-11 rounded-lg border border-violet-600 px-4 text-sm font-semibold text-violet-700 hover:bg-violet-50">Save</button>
            </form>
          ))}
        </Card>
      </div>
    </>
  );
}
