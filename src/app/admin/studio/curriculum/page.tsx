import type { Metadata } from "next";
import { PageTitle } from "@/components/ui";
import { createClient } from "@/lib/supabase/server";
import { getContent } from "@/lib/studio";

export const metadata: Metadata = { title: "Curriculum Mapping" };

type Row = { id: string; title: string; chapters: { title: string; number: number; subjects: { name: string }; classes: { level: number } } };

export default async function Page() {
  const supabase = await createClient();
  const [{ data: topics }, content, { data: outcomes }] = await Promise.all([
    supabase.from("topics").select("id, title, chapters!inner(title, number, subjects!inner(name), classes!inner(level))").limit(400).returns<Row[]>(),
    getContent(),
    supabase.from("learning_outcomes").select("topic_id").returns<{ topic_id: string }[]>(),
  ]);
  const rows = (topics ?? [])
    .map((t) => ({ ...t, n: content.filter((c) => c.topic_id === t.id).length }))
    .sort((a, b) => a.chapters.classes.level - b.chapters.classes.level || a.chapters.subjects.name.localeCompare(b.chapters.subjects.name) || a.chapters.number - b.chapters.number);
  const outcomeCount = (id: string) => (outcomes ?? []).filter((o) => o.topic_id === id).length;
  return (
    <>
      <PageTitle title="Curriculum Mapping" subtitle="CBSE / NCERT topics and the content mapped to each. Topics without learning outcomes cannot map content to an outcome yet." />
      <div className="overflow-x-auto rounded-xl border border-line bg-white">
        <table className="w-full text-left text-sm">
          <thead className="bg-slate-50 text-xs uppercase tracking-wide text-muted">
            <tr><th className="px-3 py-2">Class</th><th className="px-3 py-2">Subject</th><th className="px-3 py-2">Chapter</th><th className="px-3 py-2">Topic</th><th className="px-3 py-2">Outcomes</th><th className="px-3 py-2">Content</th></tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={r.id} className="border-t border-line">
                <td className="px-3 py-2">{r.chapters.classes.level}</td><td className="px-3 py-2">{r.chapters.subjects.name}</td>
                <td className="px-3 py-2">{r.chapters.number}. {r.chapters.title}</td><td className="px-3 py-2">{r.title}</td>
                <td className="px-3 py-2">{outcomeCount(r.id)}</td><td className="px-3 py-2">{r.n}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </>
  );
}
