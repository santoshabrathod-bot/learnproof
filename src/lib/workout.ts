import "server-only";
import { createClient } from "@/lib/supabase/server";
import type { Award, ContentStat, Digest, EducatorPracticeRow, SprintOverview, WorkoutAvailable, WorkoutRecommendation, WorkoutView } from "@/lib/workout-types";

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

export async function getRecommendedWorkouts(studentId: string): Promise<WorkoutRecommendation[]> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("wk_recommend", { p_student: studentId });
  return (data as WorkoutRecommendation[] | null) ?? [];
}

export async function getSprint(studentId: string): Promise<SprintOverview | null> {
  const supabase = await createClient();
  const { data: id } = await supabase.rpc("wk_sprint_current", { p_student: studentId });
  if (!id) return null;
  const { data } = await supabase.rpc("wk_sprint_today", { p_sprint: id as string });
  return (data as SprintOverview | null) ?? null;
}

export async function getAwards(studentId: string): Promise<Award[]> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("wk_awards", { p_student: studentId });
  return (data as Award[] | null) ?? [];
}

export async function getDigest(studentId: string): Promise<Digest | null> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("wk_digest", { p_student: studentId, p_days: 7 });
  return (data as Digest | null) ?? null;
}

export async function getEducatorPractice(): Promise<EducatorPracticeRow[]> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("wk_educator_practice", { p_days: 14 });
  return (data as EducatorPracticeRow[] | null) ?? [];
}

export async function getContentStats(): Promise<ContentStat[]> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("wk_content_analytics");
  return (data as ContentStat[] | null) ?? [];
}
