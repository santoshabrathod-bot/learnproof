import { notFound, redirect } from "next/navigation";
import { CognitiveAnswerForm, CognitiveFinishForm } from "@/components/cognitive-assessment";
import { Card, Notice, PageTitle } from "@/components/ui";
import type { CogNext } from "@/lib/assessment";
import { createClient } from "@/lib/supabase/server";

type Row = { id: string; status: "in_progress" | "completed"; uses_unreviewed: boolean; topics: { title: string } };

// One question at a time, all its parts together. Nothing is marked or explained here.
export async function CognitiveAssessmentView({ id, base }: { id: string; base: string }) {
  const supabase = await createClient();
  const { data: a } = await supabase
    .from("assessments")
    .select("id, status, uses_unreviewed, topics(title)")
    .eq("id", id)
    .eq("kind", "cognitive")
    .maybeSingle<Row>();
  if (!a) notFound();
  if (a.status === "completed") {
    const { data: r } = await supabase.from("assessment_results").select("id").eq("assessment_id", id).maybeSingle<{ id: string }>();
    if (r) redirect(`${base}/cognitive/${r.id}`);
    notFound();
  }
  const { data, error } = await supabase.rpc("cog_next", { p_assessment: id });
  const next = data as CogNext | null;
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
        subtitle="Answer on your own. You will not see right or wrong marks until the report."
      />
      {a.uses_unreviewed ? (
        <div className="mb-4">
          <Notice tone="info">
            These questions are drafts that a teacher has not reviewed yet. Treat the result as a first indication, not a final grade.
          </Notice>
        </div>
      ) : null}
      <Card>
        <div className="mb-4">
          <p className="text-sm text-muted" id="progress-label">
            {next.done
              ? `All ${next.total} questions answered`
              : `Question ${next.answered + 1} of ${next.total}${next.question.section ? ` · ${next.question.section}` : ""}`}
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
            <CognitiveFinishForm assessmentId={id} />
          </div>
        ) : (
          <CognitiveAnswerForm
            key={next.question.id}
            assessmentId={id}
            question={next.question}
            isLast={next.answered + 1 === next.total}
          />
        )}
      </Card>
    </>
  );
}
