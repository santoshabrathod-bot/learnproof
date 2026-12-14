import type { Metadata } from "next";
import { CognitiveReport } from "@/components/cognitive-report";
import { SAMPLE_REPORT } from "@/lib/cognitive-sample";

export const metadata: Metadata = { title: "Cognitive report sample" };

export default function Page() {
  return <CognitiveReport report={SAMPLE_REPORT} role="parent" sample backHref="/admin" crumbs={[{ href: "/admin", label: "Admin" }]} />;
}
