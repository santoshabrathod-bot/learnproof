import { notFound } from "next/navigation";
import type { Metadata } from "next";
import { aiConfigured } from "@/lib/ai";
import { ReportView } from "@/components/report-view";
import { getFeedback, getResult, getReview } from "@/lib/assessment";

export const metadata: Metadata = { title: "Diagnostic report" };

// Row-level security lets a teacher open a report only for a student who is enrolled
// with them and whose parent agreed to share results. Anything else is "not found".
export default async function ReportPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const r = await getResult(id);
  if (!r) notFound();
  const review = await getReview(r.assessment_id);
  const feedback = await getFeedback(r.assessment_id);
  const previous = r.previous_result ? await getResult(r.previous_result) : null;
  return <ReportView r={r} review={review} feedback={feedback} previous={previous} aiOn={aiConfigured()} role="teacher" backHref="/c" crumbs={[{ href: "/c", label: "My centre" }]} />;
}
