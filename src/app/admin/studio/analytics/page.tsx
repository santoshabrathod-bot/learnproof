import type { Metadata } from "next";
import { EmptyState, PageTitle } from "@/components/ui";
import { getContentStats } from "@/lib/workout";

export const metadata: Metadata = { title: "Content Analytics" };

function flags(started: number, steps: { answered: number; first_try_correct: number }[], hints: number | null): string[] {
  const out: string[] = [];
  for (const s of steps) {
    if (s.answered >= 5 && s.first_try_correct / s.answered >= 0.95) out.push("a step looks too easy");
    if (s.answered >= 5 && s.first_try_correct / s.answered <= 0.2) out.push("a step looks too hard");
  }
  if (started >= 5 && (hints ?? 0) >= 2) out.push("hint-heavy");
  return [...new Set(out)];
}

export default async function Page() {
  const stats = await getContentStats();
  return (
    <>
      <PageTitle title="Content Analytics" subtitle="How each item behaves in practice. Flags need at least 5 answers on a step, so early numbers are only a hint." />
      {stats.length === 0 ? (
        <EmptyState title="No content yet">Items appear here once they exist.</EmptyState>
      ) : (
        <div className="overflow-x-auto rounded-xl border border-line bg-white">
          <table className="w-full text-left text-sm">
            <thead className="bg-slate-50 text-xs uppercase tracking-wide text-muted">
              <tr>
                <th className="px-3 py-2">Item</th><th className="px-3 py-2">Skill</th><th className="px-3 py-2">Started</th>
                <th className="px-3 py-2">Finished</th><th className="px-3 py-2">Avg %</th><th className="px-3 py-2">No-hint %</th>
                <th className="px-3 py-2">Avg hints</th><th className="px-3 py-2">First-try correct by step</th><th className="px-3 py-2">Flags</th>
              </tr>
            </thead>
            <tbody>
              {stats.map((s) => (
                <tr key={s.content_id} className="border-t border-line align-top">
                  <td className="px-3 py-2"><span className="font-medium">{s.title}</span><span className="block text-xs text-muted">{s.template} · {s.status}</span></td>
                  <td className="px-3 py-2">{s.parameter}</td>
                  <td className="px-3 py-2">{s.started}</td>
                  <td className="px-3 py-2">{s.completed}</td>
                  <td className="px-3 py-2">{s.avg_percent ?? "-"}</td>
                  <td className="px-3 py-2">{s.avg_independent_percent ?? "-"}</td>
                  <td className="px-3 py-2">{s.avg_hints ?? "-"}</td>
                  <td className="px-3 py-2 text-xs">
                    {s.steps.length === 0 ? "-" : s.steps.map((x) => `${x.step}: ${x.first_try_correct}/${x.answered}`).join(" · ")}
                  </td>
                  <td className="px-3 py-2 text-xs text-amber-800">{flags(s.started, s.steps, s.avg_hints).join(", ") || "-"}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </>
  );
}
