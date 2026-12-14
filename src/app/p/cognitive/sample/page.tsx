import type { Metadata } from "next";
import { CognitiveReport } from "@/components/cognitive-report";
import { SAMPLE_REPORT } from "@/lib/cognitive-sample";

export const metadata: Metadata = { title: "Cognitive report sample" };

// Fixed sample data, so any signed-in parent can preview the new report. No student data is read.
export default function Page() {
  return <CognitiveReport report={SAMPLE_REPORT} role="parent" sample backHref="/p" crumbs={[{ href: "/p", label: "My children" }]} />;
}
