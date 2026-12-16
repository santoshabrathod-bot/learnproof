import type { Metadata } from "next";
import { PageTitle } from "@/components/ui";
import { createClient } from "@/lib/supabase/server";

export const metadata: Metadata = { title: "Cognitive framework" };

type Param = { code: string; name: string; sort_order: number };
type Rule = { code: string; version: number; name: string; meaning: string; active: boolean };
type Template = {
  code: string;
  parameter_code: string;
  title: string;
  duration_days: number;
  frequency: string;
  source: string;
  review_status: string;
  draft_fields: string[];
};
type Blueprint = {
  id: string;
  name: string;
  status: string;
  total_marks: number | null;
  time_minutes: number | null;
};
type Mapping = {
  blueprint_id: string;
  position: number;
  section: string | null;
  questions: { prompt: string; archetype_code: string | null; max_marks: number | null };
};
type Cfg = { key: string; version: number; value: unknown };

function Section({ title, note, children }: { title: string; note?: string; children: React.ReactNode }) {
  return (
    <section className="mb-8">
      <h2 className="text-lg font-semibold text-ink">{title}</h2>
      {note ? <p className="mb-2 text-sm text-muted">{note}</p> : null}
      <div className="overflow-x-auto rounded-xl border border-line bg-white">{children}</div>
    </section>
  );
}

const th = "px-3 py-2 text-xs uppercase tracking-wide text-muted";
const td = "px-3 py-2 align-top text-sm";

export default async function FrameworkAdmin() {
  const supabase = await createClient();
  const { data: flagData } = await supabase.rpc("question_flags");
  const flags = (flagData as { question_id: string; attempts: number; percent_full_marks: number; flag: string }[] | null) ?? [];
  const [params, rules, templates, blueprints, mappings, cfg] = await Promise.all([
    supabase.from("cognitive_parameters").select("code, name, sort_order").order("sort_order").returns<Param[]>(),
    supabase.from("diagnostic_rules").select("code, version, name, meaning, active").order("code").returns<Rule[]>(),
    supabase
      .from("remediation_templates")
      .select("code, parameter_code, title, duration_days, frequency, source, review_status, draft_fields")
      .order("parameter_code")
      .returns<Template[]>(),
    supabase
      .from("assessment_blueprints")
      .select("id, name, status, total_marks, time_minutes")
      .returns<Blueprint[]>(),
    supabase
      .from("assessment_question_mappings")
      .select("blueprint_id, position, section, questions(prompt, archetype_code, max_marks)")
      .order("position")
      .returns<Mapping[]>(),
    supabase
      .from("app_config_current")
      .select("key, version, value")
      .or("key.like.scoring.%,key.like.comparison.%,key.like.retention.%")
      .order("key")
      .returns<Cfg[]>(),
  ]);

  return (
    <>
      <PageTitle
        title="Cognitive framework"
        subtitle="Read-only view of the settings that drive scoring, rules, remediation and the pilot form. Changes are made through reviewed database migrations, not on this page."
      />

      <Section title="Parameters" note="Fixed order P1 to P6 everywhere.">
        <table className="w-full text-left">
          <thead className="bg-slate-50"><tr><th className={th}>Code</th><th className={th}>Name</th></tr></thead>
          <tbody>
            {(params.data ?? []).map((p) => (
              <tr key={p.code} className="border-t border-line"><td className={td}>{p.code}</td><td className={td}>{p.name}</td></tr>
            ))}
          </tbody>
        </table>
      </Section>

      <Section title="Scoring and comparison settings" note="Comparison thresholds are proposals until you confirm them.">
        <table className="w-full text-left">
          <thead className="bg-slate-50"><tr><th className={th}>Key</th><th className={th}>Version</th><th className={th}>Value</th></tr></thead>
          <tbody>
            {(cfg.data ?? []).map((c) => (
              <tr key={c.key} className="border-t border-line">
                <td className={td}>{c.key}</td>
                <td className={td}>{c.version}</td>
                <td className={`${td} font-mono text-xs`}>{JSON.stringify(c.value)}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </Section>

      <Section title="Diagnostic rules" note="Priority and confidence are not defined by the blueprint and stay empty.">
        <table className="w-full text-left">
          <thead className="bg-slate-50"><tr><th className={th}>Rule</th><th className={th}>Name</th><th className={th}>Meaning</th><th className={th}>Active</th></tr></thead>
          <tbody>
            {(rules.data ?? []).map((r) => (
              <tr key={`${r.code}-${r.version}`} className="border-t border-line">
                <td className={td}>{r.code} v{r.version}</td>
                <td className={td}>{r.name}</td>
                <td className={td}>{r.meaning}</td>
                <td className={td}>{r.active ? "Yes" : "No"}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </Section>

      <Section title="Remediation library" note="Durations, frequency and success criteria marked draft need expert review.">
        <table className="w-full text-left">
          <thead className="bg-slate-50"><tr><th className={th}>Parameter</th><th className={th}>Activity</th><th className={th}>Days</th><th className={th}>Frequency</th><th className={th}>Review</th><th className={th}>Draft fields</th></tr></thead>
          <tbody>
            {(templates.data ?? []).map((t) => (
              <tr key={t.code} className="border-t border-line">
                <td className={td}>{t.parameter_code}</td>
                <td className={td}>{t.title}</td>
                <td className={td}>{t.duration_days}</td>
                <td className={td}>{t.frequency}</td>
                <td className={td}>{t.review_status}</td>
                <td className={td}>{t.draft_fields.join(", ") || "none"}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </Section>

      {(blueprints.data ?? []).map((b) => (
        <Section
          key={b.id}
          title={b.name}
          note={`Status: ${b.status}. ${b.total_marks ?? "?"} marks, ${b.time_minutes ?? "?"} minutes. Draft questions are not shown to students.`}
        >
          <table className="w-full text-left">
            <thead className="bg-slate-50"><tr><th className={th}>#</th><th className={th}>Section</th><th className={th}>Archetype</th><th className={th}>Marks</th><th className={th}>Question</th></tr></thead>
            <tbody>
              {(mappings.data ?? [])
                .filter((m) => m.blueprint_id === b.id)
                .map((m) => (
                  <tr key={m.position} className="border-t border-line">
                    <td className={td}>{m.position}</td>
                    <td className={td}>{m.section}</td>
                    <td className={td}>{m.questions.archetype_code}</td>
                    <td className={td}>{m.questions.max_marks}</td>
                    <td className={td}>{m.questions.prompt}</td>
                  </tr>
                ))}
            </tbody>
          </table>
        </Section>
      ))}
      <Section title="Question flags">
        {flags.length === 0 ? (
          <p className="text-sm text-muted">No flags. A question is flagged only after 30 or more answers, when nearly everyone gets it right or nearly no one does. A flag only asks for a review. It never changes a question.</p>
        ) : (
          <ul className="text-sm">
            {flags.map((f) => (
              <li key={f.question_id} className="border-b border-line py-1.5">
                {f.question_id.slice(0, 8)} · {f.flag === "very_easy" ? "very easy" : "very hard"} · {f.percent_full_marks}% got full marks · {f.attempts} answers
              </li>
            ))}
          </ul>
        )}
      </Section>
    </>
  );
}
