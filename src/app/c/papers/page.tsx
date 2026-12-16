import type { Metadata } from "next";
import Link from "next/link";
import { Card, PageTitle } from "@/components/ui";
import { createPaper } from "@/app/actions/materials";
import { createClient } from "@/lib/supabase/server";
import { getProfile } from "@/lib/auth";
import { CreateWithFiles } from "@/components/attachments";

export const metadata: Metadata = { title: "Papers" };

export default async function Papers() {
  const profile = await getProfile();
  const supabase = await createClient();
  const { data: m } = await supabase
    .from("institution_members").select("role, institutions(id, name)")
    .eq("profile_id", profile!.id).eq("status", "active").returns<{ role: string; institutions: { id: string; name: string } }[]>();
  const mem = m?.[0];
  if (!mem) return <PageTitle title="Papers" subtitle="Join or create a centre first." />;
  const [{ data: papers }, { data: batches }] = await Promise.all([
    supabase.rpc("papers_for_centre", { p_institution: mem.institutions.id }),
    supabase.from("batches").select("id, name").eq("institution_id", mem.institutions.id).order("name"),
  ]);
  const list = (papers as { id: string; title: string; class_level: number; batch: string | null; created_at: string }[] | null) ?? [];
  return (
    <>
      <p className="mb-2 text-sm"><Link href="/c" className="text-accent underline">← Centre</Link></p>
      <PageTitle title="Papers" subtitle="Use your own question paper and mark it your own way. You enter the marks; LearnProof adds the basic analysis." />
      <div className="grid gap-4 md:grid-cols-2">
        <Card title="New paper">
          <CreateWithFiles kind="paper" action={createPaper} buttonLabel="Create paper">
            <input type="hidden" name="institutionId" value={mem.institutions.id} />
            <input name="title" required minLength={3} maxLength={120} placeholder="Paper title" aria-label="Paper title" className="rounded-lg border border-line px-3 py-2" />
            <div className="flex gap-2">
              <select name="classLevel" aria-label="Class" defaultValue="7" className="rounded-lg border border-line px-3 py-2">
                {[5, 6, 7, 8, 9, 10, 11, 12].map((c) => <option key={c} value={c}>Class {c}</option>)}
              </select>
              <select name="batchId" aria-label="Batch" className="flex-1 rounded-lg border border-line px-3 py-2">
                {mem.role === "owner" ? <option value="">Whole centre</option> : null}
                {(batches ?? []).map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
              </select>
            </div>
            <textarea name="questions" required rows={8} aria-label="Questions" placeholder={"One question per line, then | and the marks\nDefine a closed circuit. | 2\nWhy does rubber stop current? | 3"} className="rounded-lg border border-line px-3 py-2" />
          </CreateWithFiles>
        </Card>
        <Card title="Your papers">
          {list.length === 0 ? <p className="text-sm text-muted">No papers yet.</p> : (
            <ul className="divide-y divide-line text-sm">
              {list.map((p) => (
                <li key={p.id} className="py-2">
                  <Link href={`/c/papers/${p.id}`} className="font-medium text-accent underline">{p.title}</Link>
                  <span className="text-xs text-muted"> · Class {p.class_level} · {p.batch ?? "Whole centre"}</span>
                </li>
              ))}
            </ul>
          )}
        </Card>
      </div>
    </>
  );
}
