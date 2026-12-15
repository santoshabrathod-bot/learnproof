import type { Metadata } from "next";
import { Card, PageTitle } from "@/components/ui";
import { createClient } from "@/lib/supabase/server";

export const metadata: Metadata = { title: "Cognitive Templates" };

type T = { code: string; parameter_code: string; name: string; summary: string; default_seconds: number; spec: { fields: string[] }; scoring: { rule: string } };

export default async function Page() {
  const supabase = await createClient();
  const { data } = await supabase.from("workout_templates").select("code, parameter_code, name, summary, default_seconds, spec, scoring").order("parameter_code").returns<T[]>();
  return (
    <>
      <PageTitle title="Cognitive Templates" subtitle="The six workout mechanics. Every one is marked by fixed rules, never by AI." />
      <div className="grid gap-4 lg:grid-cols-2">
        {(data ?? []).map((t) => (
          <Card key={t.code} title={`${t.parameter_code} · ${t.name}`}>
            <p className="text-sm">{t.summary}</p>
            <p className="mt-2 text-xs text-muted">About {Math.round(t.default_seconds / 60)} minutes. Content fields: {t.spec.fields.join(", ")}.</p>
            <p className="mt-2 rounded-lg bg-teal-50 p-2 text-xs text-teal-900">{t.scoring.rule}</p>
          </Card>
        ))}
      </div>
    </>
  );
}
