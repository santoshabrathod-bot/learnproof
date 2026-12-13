import { notFound } from "next/navigation";
import type { Metadata } from "next";
import { ReportView } from "@/components/report-view";
import { getResult } from "@/lib/assessment";

export const metadata: Metadata = { title: "Diagnostic report" };

export default async function ReportPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const r = await getResult(id);
  if (!r) notFound();
  return <ReportView r={r} backHref={"/s"} crumbs={[{ href: "/s", label: "My performance" }]} />;
}
