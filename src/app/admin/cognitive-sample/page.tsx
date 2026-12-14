import type { Metadata } from "next";
import { CognitiveReport } from "@/components/cognitive-report";
import { SAMPLE_COMPARISON, SAMPLE_REPORT } from "@/lib/cognitive-sample";

export const metadata: Metadata = { title: "Cognitive report sample" };

export default function Page() {
  return <CognitiveReport report={SAMPLE_REPORT} comparison={SAMPLE_COMPARISON} role="parent" sample backHref="/admin" crumbs={[{ href: "/admin", label: "Admin" }]} />;
}
