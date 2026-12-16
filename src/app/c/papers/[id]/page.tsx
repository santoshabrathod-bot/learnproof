import { notFound } from "next/navigation";
import type { Metadata } from "next";
import Link from "next/link";
import { Button, Card, PageTitle } from "@/components/ui";
import { approveSolution, enterPaperMarks, generateSolutions, saveSolution } from "@/app/actions/materials";
import { createClient } from "@/lib/supabase/server";
import { aiConfigured } from "@/lib/ai";
import { getAttachments } from "@/lib/attachments";
import { AttachmentList, AttachmentPicker } from "@/components/attachments";

export const metadata: Metadata = { title: "Paper" };

type Q = { id: string; position: number; prompt: string; max_marks: number; solution: string | null; solution_source: string | null; solution_reviewed: boolean; answered: number; avg_percent: number | null };
type S = { student_id: string; name: string; marks: number | null; out_of: number | null; entered: number; marks_by_question: Record<string, number> | null };

export default async function PaperPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("paper_summary", { p_paper: id });
  if (error || !data) notFound();
  const d = data as { paper: { title: string; class_level: number; institution_id: string }; questions: Q[]; students: S[] };
  const { data: inst } = await supabase.from("institutions").select("ai_material_ok").eq("id", d.paper.institution_id).maybeSingle();
  const aiOn = Boolean(inst?.ai_material_ok) && aiConfigured();
  const files = (await getAttachments(supabase, "paper", [id]))[id] ?? [];
  const total = d.questions.reduce((a, q) => a + Number(q.max_marks), 0);
  const weak = d.questions.filter((q) => q.avg_percent !== null && q.avg_percent < 40);
  return (
    <>
      <p className="mb-2 text-sm"><Link href="/c/papers" className="text-accent underline">← Papers</Link></p>
      <PageTitle title={d.paper.title} subtitle={`Class ${d.paper.class_level} · ${total} marks. Marks are yours; this does not change any child's six-skill profile.`} />
      <div className="grid gap-4 lg:grid-cols-2">
        <Card title="Basic analysis">
          <ul className="space-y-1 text-sm">
            {d.questions.map((q) => (
              <li key={q.id}>Q{q.position} ({q.max_marks}): {q.avg_percent === null ? "no marks yet" : `${q.avg_percent}% of marks on average, ${q.answered} ${q.answered === 1 ? "child" : "children"}`}</li>
            ))}
          </ul>
          {weak.length > 0 ? <p className="mt-2 text-sm font-medium">Most marks were lost on: {weak.map((q) => `Q${q.position}`).join(", ")}. Worth re-teaching.</p> : null}
          <p className="mt-2 text-xs text-muted">Worked out by fixed rules from the marks you enter.</p>
        </Card>
        <Card title="Question paper and files" className="lg:col-span-2">
          <p className="text-xs text-muted">Attach the paper, a marking scheme or scanned answer sheets. Only the centre owner and the teachers of this paper&apos;s batch can open them.</p>
          <AttachmentList files={files} revalidate={`/c/papers/${id}`} />
          <AttachmentPicker kind="paper" parent={id} />
        </Card>
        <Card title="Enter marks">
          {d.students.length === 0 ? <p className="text-sm text-muted">No children you may see are enrolled for this paper.</p> : (
            <ul className="divide-y divide-line text-sm">
              {d.students.map((s) => (
                <li key={s.student_id} className="py-2">
                  <details>
                    <summary className="cursor-pointer font-medium">{s.name} <span className="text-xs font-normal text-muted">{s.marks === null ? "not marked" : `${s.marks} / ${s.out_of}`}</span></summary>
                    <form action={enterPaperMarks} className="mt-2 grid gap-1">
                      <input type="hidden" name="paperId" value={id} />
                      <input type="hidden" name="studentId" value={s.student_id} />
                      {d.questions.map((q) => (
                        <label key={q.id} className="flex items-center justify-between gap-2 text-xs">
                          <span>Q{q.position} (out of {q.max_marks})</span>
                          <input name={`m_${q.id}`} type="number" step="0.5" min="0" max={q.max_marks} defaultValue={s.marks_by_question?.[q.id] ?? ""} className="w-20 rounded border border-line px-2 py-1" />
                        </label>
                      ))}
                      <Button type="submit" variant="secondary">Save marks</Button>
                    </form>
                  </details>
                </li>
              ))}
            </ul>
          )}
        </Card>
        <Card title="Solved answers" className="lg:col-span-2">
          {aiOn ? (
            <form action={generateSolutions} className="mb-3">
              <input type="hidden" name="paperId" value={id} />
              <Button type="submit" variant="secondary">Draft solved answers with AI</Button>
              <p className="mt-1 text-xs text-muted">Only the wording of the questions is sent, no names or marks. Drafts stay hidden from parents until you approve each one.</p>
            </form>
          ) : <p className="mb-3 text-xs text-muted">AI drafts are switched off for your centre. You can write each solution yourself. The owner can switch AI on from the centre page.</p>}
          <ul className="space-y-3 text-sm">
            {d.questions.map((q) => (
              <li key={q.id} className="rounded-lg border border-line p-3">
                <p className="font-medium">Q{q.position}. {q.prompt}</p>
                <form action={saveSolution} className="mt-2 flex flex-col gap-1">
                  <input type="hidden" name="paperId" value={id} />
                  <input type="hidden" name="questionId" value={q.id} />
                  <textarea name="solution" rows={2} maxLength={2000} defaultValue={q.solution ?? ""} aria-label={`Solution for question ${q.position}`} className="rounded-lg border border-line px-2 py-1 text-sm" placeholder="Model answer" />
                  <div className="flex flex-wrap items-center gap-2">
                    <Button type="submit" variant="secondary">Save as my answer</Button>
                    <span className="text-xs text-muted">
                      {q.solution === null ? "No solution yet" : q.solution_reviewed ? "Reviewed. Parents can see it." : q.solution_source === "ai_draft" ? "AI draft, not yet reviewed" : "Draft"}
                    </span>
                  </div>
                </form>
                {q.solution && !q.solution_reviewed ? (
                  <form action={approveSolution} className="mt-1"><input type="hidden" name="paperId" value={id} /><input type="hidden" name="questionId" value={q.id} /><Button type="submit">Approve this answer</Button></form>
                ) : null}
              </li>
            ))}
          </ul>
        </Card>
      </div>
    </>
  );
}
