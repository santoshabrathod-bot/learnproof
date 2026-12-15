import type { Metadata } from "next";
import { Card, PageTitle } from "@/components/ui";

export const metadata: Metadata = { title: "AI Content Generator" };

export default function Page() {
  return (
    <>
      <PageTitle title="AI Content Generator" subtitle="Arrives in milestone M5, after the six workouts can be played." />
      <Card title="What will happen here">
        <ol className="list-decimal space-y-1 pl-5 text-sm">
          <li>Choose curriculum, class, subject, chapter, topic and learning outcome.</li>
          <li>Choose the cognitive parameter, workout format and difficulty.</li>
          <li>Generate on the server. The key never reaches the browser.</li>
          <li>Automatic checks recompute answers and check rubrics, parameters and duplicates.</li>
          <li>The item goes to the approval route you set on the dashboard.</li>
        </ol>
        <p className="mt-3 text-sm text-muted">The review screen and approval rules are already live. See the clickable prototype at /p/prototype for the planned look.</p>
      </Card>
    </>
  );
}
