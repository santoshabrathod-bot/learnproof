import "server-only";
import { createClient } from "@/lib/supabase/server";
import type { WorkoutAvailable, WorkoutView } from "@/lib/workout-types";

export async function getAvailableWorkouts(studentId: string): Promise<WorkoutAvailable[]> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("wk_available", { p_student: studentId });
  return (data as WorkoutAvailable[] | null) ?? [];
}

export async function getWorkoutView(attemptId: string): Promise<WorkoutView | null> {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("wk_view", { p_attempt: attemptId });
  return error ? null : (data as WorkoutView);
}
