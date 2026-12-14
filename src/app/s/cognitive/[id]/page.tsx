import { notFound } from "next/navigation";
import type { Metadata } from "next";
import { CognitiveReport } from "@/components/cognitive-report";
import { getCogComparison, getCogReport } from "@/lib/cognitive-data";

export const metadata: Metadata = { title: "Cognitive diagnostic report" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const report = await getCogReport(id);
  if (!report) notFound();
  const comparison = await getCogComparison(id);
  return <CognitiveReport report={report} comparison={comparison} role="student" backHref="/s" crumbs={[{ href: "/s", label: "My performance" }]} />;
}
