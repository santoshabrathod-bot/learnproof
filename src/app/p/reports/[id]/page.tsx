import { notFound } from "next/navigation";
import type { Metadata } from "next";
import { aiConfigured } from "@/lib/ai";
import { ReportView } from "@/components/report-view";
import { getFeedback, getResult, getReview } from "@/lib/assessment";

export const metadata: Metadata = { title: "Diagnostic report" };

export default async function ReportPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const r = await getResult(id);
  if (!r) notFound();
  const review = await getReview(r.assessment_id);
  const feedback = await getFeedback(r.assessment_id);
  const previous = r.previous_result ? await getResult(r.previous_result) : null;
  return <ReportView r={r} review={review} feedback={feedback} previous={previous} aiOn={aiConfigured()} role="parent" backHref={`/p/children/${r.student_id}`} crumbs={[{ href: "/p", label: "My children" }, { href: `/p/children/${r.student_id}`, label: r.students?.full_name ?? "Child" }]} />;
}
