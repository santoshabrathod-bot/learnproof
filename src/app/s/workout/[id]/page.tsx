import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { PageTitle } from "@/components/ui";
import { WorkoutPlayer } from "@/components/workout-player";
import { getWorkoutView } from "@/lib/workout";

export const metadata: Metadata = { title: "Workout" };

export default async function Page({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const view = await getWorkoutView(id);
  if (!view) notFound();
  return (
    <>
      <PageTitle title={view.title} subtitle="Practice only. It does not change your measured profile." />
      <WorkoutPlayer initial={view} base="/s" />
    </>
  );
}
