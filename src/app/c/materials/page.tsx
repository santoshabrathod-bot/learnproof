import type { Metadata } from "next";
import Link from "next/link";
import { Button, Card, PageTitle } from "@/components/ui";
import { addMaterial, decideMaterial, retireMaterial, submitMaterial } from "@/app/actions/materials";
import { createClient } from "@/lib/supabase/server";
import { getProfile } from "@/lib/auth";
import { getAttachments } from "@/lib/attachments";
import { AttachmentList, AttachmentPicker } from "@/components/attachments";

export const metadata: Metadata = { title: "Study material" };

type Item = { id: string; source: string; title: string; class_level: number; status: string; mine: boolean; author: string; excerpt: string };
const SOURCE: Record<string, string> = { school: "School", tuition: "Tuition centre", platform: "LearnProof team" };
const STATUS: Record<string, string> = { draft: "Draft", in_review: "Waiting for review", approved: "Approved" };

export default async function Materials() {
  const profile = await getProfile();
  const supabase = await createClient();
  const { data: m } = await supabase
    .from("institution_members").select("role, institutions(id, name)")
    .eq("profile_id", profile!.id).eq("status", "active").returns<{ role: string; institutions: { id: string; name: string } }[]>();
  const mem = m?.[0];
  if (!mem) return <PageTitle title="Study material" subtitle="Join or create a centre first." />;
  const isOwner = mem.role === "owner";
  const { data } = await supabase.rpc("materials_for_centre", { p_institution: mem.institutions.id });
  const items = (data as Item[] | null) ?? [];
  const files = await getAttachments(supabase, "material", items.map((i) => i.id));
  return (
    <>
      <p className="mb-2 text-sm"><Link href="/c" className="text-accent underline">← Centre</Link></p>
      <PageTitle title="Study material" subtitle="Notes and syllabus text your centre teaches from. It stays inside your centre. Approved LearnProof material is shared with every centre." />
      <div className="grid gap-4 md:grid-cols-2">
        <Card title="Add material">
          <form action={addMaterial} className="flex flex-col gap-2 text-sm">
            <input type="hidden" name="institutionId" value={mem.institutions.id} />
            <input name="title" required minLength={3} maxLength={120} placeholder="Title" aria-label="Title" className="rounded-lg border border-line px-3 py-2" />
            <select name="classLevel" aria-label="Class" defaultValue="7" className="rounded-lg border border-line px-3 py-2">
              {[5, 6, 7, 8, 9, 10, 11, 12].map((c) => <option key={c} value={c}>Class {c}</option>)}
            </select>
            <textarea name="body" required minLength={20} maxLength={20000} rows={8} placeholder="Paste the notes or syllabus text (you can attach files after saving)" aria-label="Material text" className="rounded-lg border border-line px-3 py-2" />
            <Button type="submit">Save as draft</Button>
          </form>
          <p className="mt-2 text-xs text-muted">Save first, then attach your syllabus or papers to it from the library. A draft is private to you. Send it for review; {isOwner ? "you approve it as the owner." : "the centre owner approves it."} Nothing is used for questions until it is approved.</p>
        </Card>
        <Card title="Library">
          {items.length === 0 ? <p className="text-sm text-muted">Nothing here yet.</p> : (
            <ul className="divide-y divide-line text-sm">
              {items.map((i) => (
                <li key={i.id} className="py-2">
                  <p className="font-medium">{i.title} <span className="text-xs font-normal text-muted">Class {i.class_level} · {SOURCE[i.source]}</span></p>
                  <p className="text-xs text-muted">{STATUS[i.status] ?? i.status} · {i.author}</p>
                  <p className="text-xs">{i.excerpt}…</p>
                  <AttachmentList files={files[i.id] ?? []} revalidate="/c/materials" />
                  {(i.source === "platform" ? false : isOwner || (i.mine && i.status === "draft")) ? <AttachmentPicker kind="material" parent={i.id} /> : null}
                  <div className="mt-1 flex flex-wrap gap-2">
                    {i.mine && i.status === "draft" ? (
                      <form action={submitMaterial}><input type="hidden" name="materialId" value={i.id} /><Button type="submit" variant="secondary">Send for review</Button></form>
                    ) : null}
                    {isOwner && i.status === "in_review" && i.source !== "platform" ? (
                      <>
                        <form action={decideMaterial}><input type="hidden" name="materialId" value={i.id} /><input type="hidden" name="decision" value="approve" /><Button type="submit">Approve</Button></form>
                        <form action={decideMaterial}><input type="hidden" name="materialId" value={i.id} /><input type="hidden" name="decision" value="back" /><Button type="submit" variant="secondary">Send back</Button></form>
                      </>
                    ) : null}
                    {i.source !== "platform" && (i.mine || isOwner) ? (
                      <form action={retireMaterial}><input type="hidden" name="materialId" value={i.id} /><Button type="submit" variant="secondary">Remove</Button></form>
                    ) : null}
                  </div>
                </li>
              ))}
            </ul>
          )}
        </Card>
      </div>
    </>
  );
}
