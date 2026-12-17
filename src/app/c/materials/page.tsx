import type { Metadata } from "next";
import Link from "next/link";
import { Button, Card, PageTitle } from "@/components/ui";
import { addMaterial, decideMaterial, retireMaterial, submitMaterial } from "@/app/actions/materials";
import { createClient } from "@/lib/supabase/server";
import { getProfile } from "@/lib/auth";
import { getAttachments } from "@/lib/attachments";
import { AttachmentList, AttachmentPicker, CreateWithFiles } from "@/components/attachments";
import { svgDataUrl } from "@/lib/svg-safe";
import { FiguresPanel } from "@/components/figures";
import type { MaterialFigure } from "@/lib/figures";
import { DraftMaker } from "@/components/material-drafts";
import { decideMaterialDraft, publishMaterialDraft } from "@/app/actions/material-drafts";
import { FORMATS } from "@/lib/workout-formats";

type Draft = { with_students?: boolean; id: string; material_id: string; template: string; parameter: string; difficulty: string; title: string; status: string; note: string | null; body: { play?: { problem?: string; parts?: { t: string }[]; figure?: { svg: string; alt: string; label?: string } }; expected_answer?: string; quality?: { concept?: string; rule?: string; misconception?: string; evidence?: string; why_it_matters?: string; critic?: { scores?: Record<string, number>; note?: string } | null } }; rubric: { steps?: { id: string; text: string; marks: number; answer?: { type?: string; correct?: unknown; options?: { id: string; text: string }[] } }[] } };
const stepAnswer = (a: NonNullable<NonNullable<Draft["rubric"]["steps"]>[number]["answer"]>) =>
  a.options ? a.options.filter((o) => String(a.correct) === o.id).map((o) => o.text).join(", ") || "see options" : Array.isArray(a.correct) ? a.correct.join(", ") : String(a.correct ?? "");

export const metadata: Metadata = { title: "Study material" };
// AI drafting runs as one request per format; allow it time to answer.
export const maxDuration = 60;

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
  const { data: fg } = await supabase.rpc("material_figures_for", { p_materials: items.map((i) => i.id) });
  const figures = (fg as MaterialFigure[] | null) ?? [];
  const { data: dd } = await supabase.rpc("material_drafts_for", { p_materials: items.map((i) => i.id) });
  const drafts = (dd as Draft[] | null) ?? [];
  const { data: inst } = await supabase.from("institutions").select("ai_material_ok").eq("id", mem.institutions.id).maybeSingle();
  const aiOn = Boolean(inst?.ai_material_ok);
  return (
    <>
      <p className="mb-2 text-sm"><Link href="/c" className="text-accent underline">← Centre</Link></p>
      <PageTitle title="Study material" subtitle="Notes and syllabus text your centre teaches from. It stays inside your centre. Approved LearnProof material is shared with every centre." />
      <div className="grid gap-4 md:grid-cols-2">
        <Card title="Add material">
          <CreateWithFiles kind="material" action={addMaterial} buttonLabel="Save as draft">
            <input type="hidden" name="institutionId" value={mem.institutions.id} />
            <input name="title" required minLength={3} maxLength={120} placeholder="Title" aria-label="Title" className="rounded-lg border border-line px-3 py-2" />
            <select name="classLevel" aria-label="Class" defaultValue="7" className="rounded-lg border border-line px-3 py-2">
              {[5, 6, 7, 8, 9, 10, 11, 12].map((c) => <option key={c} value={c}>Class {c}</option>)}
            </select>
            <textarea name="body" rows={8} placeholder="Notes or syllabus text (optional if you attach a file)" aria-label="Material text" className="rounded-lg border border-line px-3 py-2" />
          </CreateWithFiles>
          <p className="mt-2 text-xs text-muted">Attach your syllabus or papers above, or add more later from the library. A draft is private to you. Send it for review; {isOwner ? "you approve it as the owner." : "the centre owner approves it."} Nothing is used for questions until it is approved.</p>
        </Card>
        <Card title="Library">
          {items.length === 0 ? <p className="text-sm text-muted">Nothing here yet.</p> : (
            <ul className="divide-y divide-line text-sm">
              {items.map((i) => (
                <li key={i.id} className="py-2">
                  <p className="font-medium">{i.title} <span className="text-xs font-normal text-muted">Class {i.class_level} · {SOURCE[i.source]}</span></p>
                  <p className="text-xs text-muted">{STATUS[i.status] ?? i.status} · {i.author}</p>
                  {i.excerpt ? <p className="text-xs">{i.excerpt}…</p> : null}
                  <AttachmentList files={files[i.id] ?? []} revalidate="/c/materials" reader aiOn={aiOn} />
                  {(i.source === "platform" ? false : isOwner || (i.mine && i.status === "draft")) ? <AttachmentPicker kind="material" parent={i.id} /> : null}
                  {i.source !== "platform" ? <FiguresPanel figures={figures.filter((f) => f.material_id === i.id)} files={files[i.id] ?? []} aiOn={Boolean(aiOn)} canEdit={isOwner || (i.mine && i.status === "draft")} /> : null}
                  {i.source !== "platform" ? (
                    <DraftMaker
                      materialId={i.id}
                      files={files[i.id] ?? []}
                      figureCount={figures.filter((f) => f.material_id === i.id).length}
                      blocked={i.status !== "approved" ? "Practice drafts open up once this material is approved." : !aiOn ? (isOwner ? "Switch outside AI on in the Centre page (\"Outside AI for your material\"), then this button works." : "The centre owner needs to switch outside AI on first.") : undefined}
                    />
                  ) : null}
                  {drafts.filter((d) => d.material_id === i.id).length > 0 ? (
                    <details className="mt-2 rounded-lg border border-line p-2" open>
                      <summary className="cursor-pointer text-xs font-semibold">Practice drafts ({drafts.filter((d) => d.material_id === i.id).length})</summary>
                      <ul className="mt-2 space-y-2">
                        {drafts.filter((d) => d.material_id === i.id).map((d) => {
                          const f = FORMATS.find((x) => x.code === d.template);
                          return (
                            <li key={d.id} className="text-xs">
                              <p className="font-medium">{d.title} <span className="font-normal text-muted">· {f?.name} trains {f?.skill} {f?.skillName}{d.body.play?.figure ? " · with a figure" : ""} · {d.status === "draft" ? "waiting for review" : d.status === "approved" ? (d.with_students ? "with your students" : "approved") : "rejected"}</span></p>
                              {d.body.quality?.concept ? (
                                <div className="mt-1 rounded-md bg-slate-50 p-2 text-muted">
                                  <p><b className="text-foreground">Tests:</b> {d.body.quality.concept}</p>
                                  {d.body.quality.misconception ? <p><b className="text-foreground">Wrong idea it catches:</b> {d.body.quality.misconception}</p> : null}
                                  {d.body.quality.evidence ? <p><b className="text-foreground">From your material:</b> &ldquo;{d.body.quality.evidence}&rdquo;</p> : null}
                                  {d.body.quality.why_it_matters ? <p><b className="text-foreground">Why it matters:</b> {d.body.quality.why_it_matters}</p> : null}
                                  {d.body.quality.critic?.scores ? <p><b className="text-foreground">AI reviewer:</b> {Object.values(d.body.quality.critic.scores).reduce((a, b) => a + b, 0)}/25{d.body.quality.critic.note ? ` · ${d.body.quality.critic.note}` : ""}</p> : null}
                                </div>
                              ) : <p className="mt-1 text-muted">Older draft, made before the quality checks. Look closely, or reject it.</p>}
                              <details><summary className="cursor-pointer text-accent underline">Check the answers</summary>
                                {d.body.play?.figure?.svg ? (
                                  // eslint-disable-next-line @next/next/no-img-element
                                  <img src={svgDataUrl(d.body.play.figure.svg)} alt={d.body.play.figure.alt} className="mt-1 h-32 rounded border border-line bg-white object-contain p-1" />
                                ) : null}
                                {d.body.play?.problem ? <p className="mt-1">{d.body.play.problem}</p> : null}
                                {d.body.play?.parts ? <p className="mt-1">{d.body.play.parts.map((p) => p.t).join(" ")}</p> : null}
                                <ol className="mt-1 list-decimal pl-4">
                                  {(d.rubric.steps ?? []).map((st) => <li key={st.id}>{st.text}{st.answer ? <> → <b>{stepAnswer(st.answer)}</b></> : null}</li>)}
                                </ol>
                              </details>
                              {isOwner && d.status === "draft" ? (
                                <div className="mt-1 flex gap-2">
                                  <form action={decideMaterialDraft}><input type="hidden" name="draftId" value={d.id} /><input type="hidden" name="decision" value="approve" /><Button type="submit">Approve</Button></form>
                                  <form action={decideMaterialDraft}><input type="hidden" name="draftId" value={d.id} /><input type="hidden" name="decision" value="reject" /><Button type="submit" variant="secondary">Reject</Button></form>
                                </div>
                              ) : null}
                              {isOwner && d.status === "approved" ? (
                                <form action={publishMaterialDraft} className="mt-1">
                                  <input type="hidden" name="draftId" value={d.id} />
                                  <input type="hidden" name="on" value={d.with_students ? "false" : "true"} />
                                  <Button type="submit" variant={d.with_students ? "secondary" : "primary"}>{d.with_students ? "Take back from students" : "Give to my students"}</Button>
                                </form>
                              ) : null}
                            </li>
                          );
                        })}
                      </ul>
                      <p className="mt-2 text-xs text-muted">Drafts are written by AI from this material and wait for the owner to check them. Approve a draft, then press &quot;Give to my students&quot;: children enrolled at your centre see it under Practice workouts. It never changes a child&apos;s six-skill profile. You can take it back any time.</p>
                    </details>
                  ) : null}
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
