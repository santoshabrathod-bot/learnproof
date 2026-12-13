import type { Metadata } from "next";
import { AssessmentView } from "@/components/assessment-view";

export const metadata: Metadata = { title: "Assessment" };

export default async function AssessPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  return <AssessmentView id={id} base="/s" />;
}
