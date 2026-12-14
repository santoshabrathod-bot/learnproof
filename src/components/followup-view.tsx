import Link from "next/link";
import { ReviewSection, type ReportRole } from "@/components/review-section";
import { Card } from "@/components/ui";
import type { FollowupGap, FollowupRow } from "@/lib/assessment";

function outcome(g: FollowupGap): { text: string; cls: string } {
  if (g.again > 0) {
    return {
      text: `The same pattern showed up in ${g.again} of ${g.asked} answers. It may need more practice.`,
      cls: "text-amber-800",
    };
  }
  if (g.correct === g.asked) {
    return {
      text: `All ${g.asked} questions on this were correct. That is encouraging, but only a full re-assessment can confirm an improvement.`,
      cls: "text-emerald-800",
    };
  }
  return { text: `${g.correct} of ${g.asked} correct. The result is mixed.`, cls: "text-slate-700" };
}

export function FollowupView({ f, role, reportHref }: { f: FollowupRow; role: ReportRole; reportHref: string }) {
  const date = new Date(f.created_at).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });
  return (
    <div className="space-y-5">
      <header>
        <h1 className="text-2xl font-bold tracking-tight">Follow-up check: {f.topics.title}</h1>
        <p className="mt-1 text-sm text-muted">
          {f.students ? `${f.students.full_name} · ` : ""}
          {date} · {f.items.length} questions
        </p>
      </header>
      <Card>
        <p className="rounded-lg bg-slate-50 px-3 py-2 text-sm text-slate-700">
          This is a short check on the gaps the report suspected. It <strong>does not change the report or give a
          score</strong>. To find out whether things have improved, take a full assessment again on the dates in the
          plan.
          {f.uses_unreviewed ? " It used draft questions that a teacher has not reviewed yet." : ""}
        </p>
      </Card>
      <Card title="What the check showed">
        {f.gaps.length === 0 ? (
          <p className="text-sm text-muted">None of the original gaps were covered by these questions.</p>
        ) : (
          <ul className="divide-y divide-line">
            {f.gaps.map((g) => {
              const o = outcome(g);
              return (
                <li key={g.code} className="py-3 text-sm">
                  <p className="font-medium">{g.suspected ?? g.title}</p>
                  <p className={`mt-1 ${o.cls}`}>{o.text}</p>
                </li>
              );
            })}
          </ul>
        )}
      </Card>
      <ReviewSection
        review={{ assessment_id: f.assessment_id, items: f.items, rubric_version: 1, generator: "deterministic-v1", validation_status: "validated", generated_at: f.created_at }}
        role={role}
        feedback={null}
        aiOn={false}
      />
      <Link href={reportHref} className="inline-block text-sm font-medium text-accent underline print:hidden">
        Back to the report
      </Link>
    </div>
  );
}
