import type { Metadata } from "next";
import { PageTitle } from "@/components/ui";
import { createClient } from "@/lib/supabase/server";

export const metadata: Metadata = { title: "Curriculum coverage" };

type Row = {
  id: string;
  classes: { level: number };
  subjects: { code: string; name: string; assessment_ready: boolean };
  topics: { id: string }[];
};

export default async function AdminHome() {
  const supabase = await createClient();
  const { data } = await supabase
    .from("chapters")
    .select(
      "id, classes!inner(level), subjects!inner(code, name, assessment_ready), topics(id)",
    )
    .returns<Row[]>();
  const groups = new Map<
    string,
    {
      level: number;
      subject: string;
      chapters: number;
      topics: number;
      ready: boolean;
    }
  >();
  for (const c of data ?? []) {
    const key = `${c.classes.level}-${c.subjects.code}`;
    const g = groups.get(key) ?? {
      level: c.classes.level,
      subject: c.subjects.name,
      chapters: 0,
      topics: 0,
      ready: c.subjects.assessment_ready,
    };
    g.chapters += 1;
    g.topics += c.topics.length;
    groups.set(key, g);
  }
  const rows = [...groups.values()].sort(
    (a, b) => a.level - b.level || a.subject.localeCompare(b.subject),
  );
  return (
    <>
      <PageTitle
        title="Curriculum coverage"
        subtitle="A subject appearing here does not mean it can be assessed. Readiness needs blueprints, rubrics and reviewed questions."
      />
      <div className="overflow-x-auto rounded-xl border border-line bg-white">
        <table className="w-full text-left text-sm">
          <caption className="sr-only">
            Chapters and topics loaded per class and subject
          </caption>
          <thead className="bg-slate-50 text-xs uppercase tracking-wide text-muted">
            <tr>
              <th scope="col" className="px-4 py-2">
                Class
              </th>
              <th scope="col" className="px-4 py-2">
                Subject
              </th>
              <th scope="col" className="px-4 py-2">
                Chapters
              </th>
              <th scope="col" className="px-4 py-2">
                Topics
              </th>
              <th scope="col" className="px-4 py-2">
                Assessment readiness
              </th>
            </tr>
          </thead>
          <tbody className="divide-y divide-line">
            {rows.map((r) => (
              <tr key={`${r.level}-${r.subject}`}>
                <td className="px-4 py-2">{r.level}</td>
                <td className="px-4 py-2">{r.subject}</td>
                <td className="px-4 py-2">{r.chapters}</td>
                <td className="px-4 py-2">{r.topics}</td>
                <td className="px-4 py-2">
                  {r.ready ? "Ready" : "Not ready: no question bank yet"}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </>
  );
}
