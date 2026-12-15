import type { Metadata } from "next";
import { Card, PageTitle } from "@/components/ui";

export const metadata: Metadata = { title: "Content Analytics" };

export default function Page() {
  return (
    <>
      <PageTitle title="Content Analytics" subtitle="Needs real attempts, so it arrives after students can play the workouts." />
      <Card>
        <p className="text-sm">Planned: completion, hint use, how well each item separates strong from weak performance, and later the outcome after reassessment, item by item.</p>
      </Card>
    </>
  );
}
