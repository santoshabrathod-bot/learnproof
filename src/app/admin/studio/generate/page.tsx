import type { Metadata } from "next";
import { generateContent, submitContent } from "@/app/actions/studio";
import { Button, Card, EmptyState, Notice, PageTitle, inputClass } from "@/components/ui";
import { aiConfigured } from "@/lib/ai";
import { createClient } from "@/lib/supabase/server";
import { getContent } from "@/lib/studio";

export const metadata: Metadata = { title: "AI Content Generator" };

type Topic = { id: string; title: string; chapters: { title: string; number: number; subjects: { name: string }; classes: { level: number } } };
const FORMATS: [string, string][] = [
  ["brain_dump", "P1 · 60-Second Brain Dump"],
  ["mythbuster", "P2 · MythBuster"],
  ["domino_chain", "P3 · Domino Chain"],
  ["mission_simulator", "P4 · Mission Simulator"],
  ["sniper_mode", "P5 · Sniper Mode"],
  ["unscaffold_ladder", "P6 · Un-Scaffold Ladder"],
];

export default async function Page({ searchParams }: { searchParams: Promise<{ error?: string; done?: string }> }) {
  const sp = await searchParams;
  const supabase = await createClient();
  const [{ data: topics }, content] = await Promise.all([
    supabase.from("topics").select("id, title, chapters!inner(title, number, subjects!inner(name), classes!inner(level))").limit(400).returns<Topic[]>(),
    getContent(),
  ]);
  const sorted = (topics ?? []).sort(
    (a, b) => a.chapters.classes.level - b.chapters.classes.level || a.chapters.subjects.name.localeCompare(b.chapters.subjects.name) || a.chapters.number - b.chapters.number,
  );
  const drafts = content.filter((c) => c.status === "draft");
  return (
    <>
      <PageTitle title="AI Content Generator" subtitle="The model writes a draft on the server. Automatic checks run before anything is saved. A person approves it before students see it." />
      {sp.error ? <div className="mb-4"><Notice tone="error">{sp.error}</Notice></div> : null}
      {sp.done ? <div className="mb-4"><Notice tone="info">{sp.done}</Notice></div> : null}
      {!aiConfigured() ? <div className="mb-4"><Notice tone="info">The AI key is not set on this site, so generating is switched off.</Notice></div> : null}
      <div className="grid gap-4 lg:grid-cols-2">
        <Card title="Generate one draft">
          <form action={generateContent} className="space-y-3">
            <label className="block text-sm">Workout format
              <select name="template" required className={`${inputClass} mt-1`}>
                {FORMATS.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
              </select>
            </label>
            <label className="block text-sm">Topic
              <select name="topicId" required className={`${inputClass} mt-1`}>
                {sorted.map((t) => (
                  <option key={t.id} value={t.id}>Class {t.chapters.classes.level} · {t.chapters.subjects.name} · {t.title}</option>
                ))}
              </select>
            </label>
            <label className="block text-sm">Difficulty
              <select name="difficulty" className={`${inputClass} mt-1`} defaultValue="foundation">
                <option value="foundation">Foundation</option>
                <option value="challenge">Challenge</option>
                <option value="mastery">Mastery</option>
              </select>
            </label>
            <Button type="submit" disabled={!aiConfigured()}>Generate and check</Button>
            <p className="text-xs text-muted">Only the topic name and format are sent to the model, never any student detail. A draft that fails a check is thrown away, not saved. Generating can take up to a minute.</p>
          </form>
        </Card>
        <Card title="Drafts waiting to be sent for review">
          {drafts.length === 0 ? (
            <EmptyState title="No drafts">Generated and hand-written drafts appear here.</EmptyState>
          ) : (
            <ul className="divide-y divide-line">
              {drafts.map((d) => (
                <li key={d.id} className="flex items-center justify-between gap-3 py-2 text-sm">
                  <span className="min-w-0">
                    <span className="font-medium">{d.title}</span>
                    <span className="block text-xs text-muted">{d.parameter_code} · {d.difficulty} · {d.topics.title}</span>
                  </span>
                  <form action={submitContent}>
                    <input type="hidden" name="contentId" value={d.id} />
                    <Button type="submit" variant="secondary">Send to review</Button>
                  </form>
                </li>
              ))}
            </ul>
          )}
        </Card>
      </div>
    </>
  );
}
