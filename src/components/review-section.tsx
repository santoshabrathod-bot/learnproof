import { FeedbackForm } from "@/components/feedback-form";
import type { FeedbackRow, ReviewItem, ReviewRow } from "@/lib/assessment";
import { dimensionLabel, questionWord } from "@/lib/report";

export type ReportRole = "student" | "parent" | "teacher";

const VALIDATION: Record<ReviewItem["validation"], { label: string; cls: string }> = {
  validated: { label: "Calculation checked", cls: "border-emerald-200 bg-emerald-50 text-emerald-800" },
  authored: { label: "Solution drafted · teacher review pending", cls: "border-amber-200 bg-amber-50 text-amber-800" },
  needs_review: { label: "Needs manual review", cls: "border-rose-200 bg-rose-50 text-rose-800" },
};

function Pill({ cls, children }: { cls: string; children: React.ReactNode }) {
  return (
    <span className={`inline-flex items-center whitespace-nowrap rounded-full border px-2.5 py-0.5 text-xs font-medium ${cls}`}>
      {children}
    </span>
  );
}

const WHO: Record<ReportRole, string> = {
  student: "your",
  parent: "your child's",
  teacher: "the student's",
};

export function ReviewSection({
  review,
  role,
  feedback,
  aiOn,
}: {
  review: ReviewRow | null;
  role: ReportRole;
  feedback: FeedbackRow | null;
  aiOn: boolean;
}) {
  if (!review || review.items.length === 0) {
    return (
      <section aria-labelledby="review-h" className="rounded-xl border border-line bg-white p-5">
        <h2 id="review-h" className="text-lg font-semibold">Review all assessment questions</h2>
        <p className="mt-2 text-sm text-muted">
          The question-by-question review is not available for this report. It is saved when a report is generated, and
          reports made earlier may not have one. Nothing about the score above is affected.
        </p>
      </section>
    );
  }
  const items = review.items;
  const correct = items.filter((i) => i.status === "correct").length;
  const incorrect = items.length - correct;
  const manual = items.some((i) => i.validation === "needs_review");
  return (
    <section aria-labelledby="review-h" className="rounded-xl border border-line bg-white p-5 print:break-before-page">
      <h2 id="review-h" className="text-lg font-semibold">Review all assessment questions</h2>
      <p className="mt-1 text-sm text-muted">
        Every question from {WHO[role]} assessment, in the order it was asked, with the answer given and a worked solution.
        This is a record of the report as it was generated.
      </p>
      <dl className="mt-3 grid grid-cols-3 gap-2 text-center">
        <div className="rounded-lg bg-slate-50 p-2"><dt className="text-xs text-muted">Total</dt><dd className="text-xl font-bold">{items.length}</dd></div>
        <div className="rounded-lg bg-emerald-50 p-2"><dt className="text-xs text-emerald-800">Correct</dt><dd className="text-xl font-bold text-emerald-800">{correct}</dd></div>
        <div className="rounded-lg bg-rose-50 p-2"><dt className="text-xs text-rose-800">Incorrect</dt><dd className="text-xl font-bold text-rose-800">{incorrect}</dd></div>
      </dl>
      {!feedback && aiOn && role !== "teacher" && incorrect > 0 && (
        <div className="mt-3 print:hidden">
          <FeedbackForm assessmentId={review.assessment_id} />
        </div>
      )}
      {manual && (
        <p className="mt-3 rounded-lg bg-rose-50 px-3 py-2 text-sm text-rose-900">
          For some questions the worked solution could not be checked against the approved answer, so it is hidden until a
          teacher reviews it.
        </p>
      )}
      <ol className="mt-4 space-y-2">
        {items.map((q) => {
          const v = VALIDATION[q.validation];
          return (
            <li key={q.question_id}>
              <details className="group rounded-lg border border-line open:bg-slate-50/50">
                <summary className="flex cursor-pointer list-none flex-wrap items-center justify-between gap-2 p-3">
                  <span className="font-medium">
                    <span className="mr-2 text-muted">Q{q.n}.</span>
                    {q.prompt}
                  </span>
                  <Pill cls={q.status === "correct" ? "border-emerald-200 bg-emerald-50 text-emerald-800" : "border-rose-200 bg-rose-50 text-rose-800"}>
                    {q.status === "correct" ? "Correct" : "Incorrect"}
                  </Pill>
                </summary>
                <div className="space-y-3 border-t border-line p-3 text-sm print:block">
                  <p className="text-xs text-muted">Skill: {dimensionLabel(q.dimension)}</p>
                  <div className="grid gap-2 sm:grid-cols-2">
                    <p><span className="block text-xs text-muted">Answer given</span>{q.student_answer ?? "No answer"}</p>
                    <p><span className="block text-xs text-muted">Approved answer</span>{q.correct_answer}</p>
                  </div>
                  <Pill cls={v.cls}>{v.label}</Pill>
                  {q.steps.length > 0 ? (
                    <div>
                      <p className="font-medium">Step-by-step solution</p>
                      <ol className="mt-1 list-decimal space-y-1 pl-5">
                        {q.steps.map((s, i) => (
                          <li key={i}><span className="font-medium">{s.title}.</span> {s.text}</li>
                        ))}
                      </ol>
                    </div>
                  ) : (
                    <p className="text-muted">The worked solution is waiting for a teacher to review it.</p>
                  )}
                  {feedback?.items.find((f) => f.question_id === q.question_id && f.status === "validated") && (
                    <p className="rounded-lg bg-sky-50 px-3 py-2 text-sky-900">
                      <span className="font-medium">Written feedback (AI, checked against the answer key).</span>{" "}
                      {feedback.items.find((f) => f.question_id === q.question_id)?.text}
                    </p>
                  )}
                  {feedback?.items.some((f) => f.question_id === q.question_id && f.status === "needs_review") && (
                    <p className="text-muted">Written feedback for this question failed our check and is hidden until reviewed.</p>
                  )}
                  {q.explanation && q.validation !== "needs_review" && (
                    <p><span className="font-medium">Why this works.</span> {q.explanation}</p>
                  )}
                  {q.status === "incorrect" && q.mistake && (
                    <p className="rounded-lg bg-amber-50 px-3 py-2 text-amber-900">
                      <span className="font-medium">A likely slip.</span> {q.mistake}
                    </p>
                  )}
                </div>
              </details>
            </li>
          );
        })}
      </ol>
      <p className="mt-3 text-xs text-muted">
        {questionWord(items.length)} · rubric version {review.rubric_version} · generated by {review.generator}{feedback ? ` · feedback by ${feedback.model}, prompt ${feedback.prompt_version}` : ""}
      </p>
    </section>
  );
}
