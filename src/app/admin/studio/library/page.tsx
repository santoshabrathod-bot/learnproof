import type { Metadata } from "next";
import { EmptyState, PageTitle } from "@/components/ui";
import { getContent, ROUTE_LABEL } from "@/lib/studio";

export const metadata: Metadata = { title: "Approved Content Library" };

export default async function Page() {
  const items = (await getContent()).filter((i) => i.status === "approved");
  return (
    <>
      <PageTitle title="Approved Content Library" subtitle="Reusable content. Students will only ever be given the approved version." />
      {items.length === 0 ? (
        <EmptyState title="No approved content yet">Approved items appear here with their version.</EmptyState>
      ) : (
        <div className="overflow-x-auto rounded-xl border border-line bg-white">
          <table className="w-full text-left text-sm">
            <thead className="bg-slate-50 text-xs uppercase tracking-wide text-muted">
              <tr><th className="px-3 py-2">Title</th><th className="px-3 py-2">Topic</th><th className="px-3 py-2">Parameter</th><th className="px-3 py-2">Difficulty</th><th className="px-3 py-2">Approved version</th><th className="px-3 py-2">Route</th></tr>
            </thead>
            <tbody>
              {items.map((i) => (
                <tr key={i.id} className="border-t border-line">
                  <td className="px-3 py-2">{i.title}</td><td className="px-3 py-2">{i.topics.title}</td><td className="px-3 py-2">{i.parameter_code}</td>
                  <td className="px-3 py-2">{i.difficulty}</td><td className="px-3 py-2">v{i.approved_version}{i.current_version !== i.approved_version ? ` (v${i.current_version} in progress)` : ""}</td>
                  <td className="px-3 py-2">{ROUTE_LABEL[i.approval_route]}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </>
  );
}
