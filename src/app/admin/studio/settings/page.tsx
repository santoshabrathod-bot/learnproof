import type { Metadata } from "next";
import { PageTitle } from "@/components/ui";
import { createClient } from "@/lib/supabase/server";

export const metadata: Metadata = { title: "Pilot settings" };

type Cfg = { key: string; version: number; value: unknown };

const NOTES: Record<string, string> = {
  "workout.hint_credit": "Share of marks kept after 0, 1, 2 and 3 hints.",
  "workout.allow_unreviewed": "When true, draft content is playable with a banner. Turn off before real pupils use it.",
  "workout.recommend": "Weights for the daily recommendation.",
  "workout.sprint": "Length and daily minutes of the 7-day sprint.",
  "content.route_default": "Default approval route for new content.",
  "content.route_feeds_score": "Approval route for content that feeds a score.",
  "assessment.allow_unreviewed_questions": "When true, draft assessment questions can be delivered. Turn off before launch.",
};

export default async function PilotSettings() {
  const supabase = await createClient();
  const { data } = await supabase
    .from("app_config_current")
    .select("key, version, value")
    .or("key.like.workout.%,key.like.content.%,key.like.assessment.%")
    .order("key")
    .returns<Cfg[]>();
  const rows = data ?? [];
  return (
    <>
      <PageTitle
        title="Pilot settings"
        subtitle="Read-only. Every practice, content and assessment setting in one place. Changes are made through reviewed database migrations, so each change has a version."
      />
      <div className="overflow-x-auto rounded-xl border border-slate-200 bg-white">
        <table className="w-full text-left">
          <thead className="bg-slate-50">
            <tr>
              <th className="px-3 py-2 text-xs uppercase tracking-wide text-slate-500">Setting</th>
              <th className="px-3 py-2 text-xs uppercase tracking-wide text-slate-500">Version</th>
              <th className="px-3 py-2 text-xs uppercase tracking-wide text-slate-500">Value</th>
              <th className="px-3 py-2 text-xs uppercase tracking-wide text-slate-500">What it does</th>
            </tr>
          </thead>
          <tbody>
            {rows.length === 0 ? (
              <tr><td colSpan={4} className="px-3 py-3 text-sm text-slate-500">No settings found.</td></tr>
            ) : (
              rows.map((c) => (
                <tr key={c.key} className="border-t border-slate-200">
                  <td className="px-3 py-2 align-top text-sm">{c.key}</td>
                  <td className="px-3 py-2 align-top text-sm">{c.version}</td>
                  <td className="px-3 py-2 align-top font-mono text-xs">{JSON.stringify(c.value)}</td>
                  <td className="px-3 py-2 align-top text-sm text-slate-600">{NOTES[c.key] ?? ""}</td>
                </tr>
              ))
            )}
          </tbody>
        </table>
      </div>
    </>
  );
}
