import { notFound, redirect } from "next/navigation";
import { AnswerForm, FinishForm } from "@/components/assessment";
import { Card, Notice, PageTitle } from "@/components/ui";
import type { NextQuestion } from "@/lib/assessment";
import { createClient } from "@/lib/supabase/server";

type AssessmentRow = {
  id: string;
  status: "in_progress" | "completed";
  uses_unreviewed: boolean;
  kind: "initial" | "followup";
  topics: { title: string };
};

// One question at a time. No answer is marked here and no feedback is shown:
// this measures what the student can do, it does not teach.
export async function AssessmentView({ id, base }: { id: string; base: string }) {
  const supabase = await createClient();
  const { data: a } = await supabase
    .from("assessments")
    .select("id, status, uses_unreviewed, kind, topics(title)")
    .eq("id", id)
    .maybeSingle<AssessmentRow>();
  if (!a) notFound();
  if (a.status === "completed") {
    if (a.kind === "followup") redirect(`${base}/followups/${id}`);
    const { data: r } = await supabase
      .from("assessment_results")
      .select("id")
      .eq("assessment_id", id)
      .maybeSingle<{ id: string }>();
    if (r) redirect(`${base}/reports/${r.id}`);
    notFound();
  }
  const { data, error } = await supabase.rpc("next_question", { p_assessment: id });
  const next = data as NextQuestion | null;
  if (error || !next) {
    return (
      <>
        <PageTitle title={a.topics.title} />
        <Notice tone="error">This assessment could not be loaded. Please go back and try again.</Notice>
      </>
    );
  }
  const pct = Math.round((next.answered / next.total) * 100);
  return (
    <>
      <PageTitle
        title={a.topics.title}
        subtitle={
          a.kind === "followup"
            ? "A short check on the gaps from the report. Answer on your own. This does not change the report or give a score."
            : "Answer on your own. You will not see right or wrong marks until the end."
        }
      />
      {a.uses_unreviewed ? (
        <div className="mb-4">
          <Notice tone="info">
            These questions are drafts that a teacher has not reviewed yet. Treat the result as a first
            indication, not a final grade.
          </Notice>
        </div>
      ) : null}
      <Card>
        <div className="mb-4">
          <p className="text-sm text-muted" id="progress-label">
            {next.done
              ? `All ${next.total} questions answered`
              : `Question ${next.answered + 1} of ${next.total}`}
          </p>
          <div
            role="progressbar"
            aria-labelledby="progress-label"
            aria-valuemin={0}
            aria-valuemax={next.total}
            aria-valuenow={next.answered}
            className="mt-1 h-2 overflow-hidden rounded-full bg-slate-100"
          >
            <div className="h-full bg-accent" style={{ width: `${pct}%` }} />
          </div>
        </div>
        {next.done ? (
          <div className="space-y-3">
            <p className="text-base">You have answered every question.</p>
            <FinishForm assessmentId={id} kind={a.kind} />
          </div>
        ) : (
          <AnswerForm
            key={next.question.id}
            assessmentId={id}
            question={next.question}
            answered={next.answered}
            total={next.total}
          />
        )}
      </Card>
    </>
  );
}
