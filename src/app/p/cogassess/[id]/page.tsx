import type { Metadata } from "next";
import { CognitiveAssessmentView } from "@/components/cognitive-assessment-view";

export const metadata: Metadata = { title: "Assessment" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  return <CognitiveAssessmentView id={id} base="/p" />;
}
