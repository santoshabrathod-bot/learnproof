import { notFound } from "next/navigation";
import type { Metadata } from "next";
import { CognitiveReport } from "@/components/cognitive-report";
import { getCogReport } from "@/lib/cognitive-data";

export const metadata: Metadata = { title: "Cognitive diagnostic report" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const report = await getCogReport(id);
  if (!report) notFound();
  return <CognitiveReport report={report} role="student" backHref="/s" crumbs={[{ href: "/s", label: "My performance" }]} />;
}
