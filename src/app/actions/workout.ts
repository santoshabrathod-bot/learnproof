"use server";

import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { z } from "zod";
import { getProfile } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";
import type { StepResult, WorkoutSummary, WorkoutView } from "@/lib/workout-types";
import type { ActionState } from "./types";

const known: [string, string][] = [
  ["register this topic first", "Register this topic first, then start the workout."],
  ["must link and give consent", "A parent needs to link this account and give consent first."],
  ["not available", "This workout is not available right now."],
  ["not open yet", "Finish the earlier step first."],
  ["already answered", "That step is already answered."],
  ["no more hints", "There are no more hints for this step."],
  ["no hint here", "There is no hint for this step."],
  ["answer every step", "Answer every step before finishing."],
  ["is finished", "This workout is already finished."],
  ["take a cognitive check first", "Take a cognitive check first, so the sprint can focus on what matters."],
  ["sprint is not over yet", "The sprint is not over yet. You can stop it early instead."],
  ["sprint is finished", "This sprint is already finished."],
];
const friendly = (m: string) => known.find(([k]) => m.includes(k))?.[1] ?? "Something went wrong. Please try again.";

export async function startWorkout(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = z
    .object({ studentId: z.string().uuid(), contentId: z.string().uuid() })
    .safeParse({ studentId: formData.get("studentId"), contentId: formData.get("contentId") });
  if (!parsed.success) return { error: "Something went wrong. Please try again." };
  const profile = await getProfile();
  if (!profile) redirect("/login");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("wk_start", { p_student: parsed.data.studentId, p_content: parsed.data.contentId });
  if (error || !data) return { error: friendly(error?.message ?? "") };
  redirect(`${profile.role === "parent" ? "/p" : "/s"}/workout/${data}`);
}

const answerSchema = z.object({
  attemptId: z.string().uuid(),
  stepId: z.string().min(1).max(40),
  answer: z.object({
    v: z.string().max(400).optional(),
    order: z.array(z.string().max(20)).max(20).optional(),
    idx: z.union([z.number().int().min(0).max(200), z.array(z.number().int().min(0).max(200)).max(60)]).optional(),
    unit: z.string().max(30).optional(),
  }),
});

type Reply<T> = ({ ok: true; view: WorkoutView } & T) | { ok: false; error: string };

async function view(supabase: Awaited<ReturnType<typeof createClient>>, id: string) {
  const { data } = await supabase.rpc("wk_view", { p_attempt: id });
  return data as WorkoutView | null;
}

export async function answerStep(input: z.input<typeof answerSchema>): Promise<Reply<{ result: StepResult }>> {
  const parsed = answerSchema.safeParse(input);
  if (!parsed.success) return { ok: false, error: "Check your answer and try again." };
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("wk_answer", {
    p_attempt: parsed.data.attemptId,
    p_step: parsed.data.stepId,
    p_answer: parsed.data.answer,
  });
  if (error) return { ok: false, error: friendly(error.message) };
  const v = await view(supabase, parsed.data.attemptId);
  if (!v) return { ok: false, error: "Something went wrong. Please reload." };
  return { ok: true, view: v, result: data as StepResult };
}

export async function openHint(attemptId: string, stepId: string): Promise<Reply<object>> {
  const ids = z.object({ a: z.string().uuid(), s: z.string().min(1).max(40) }).safeParse({ a: attemptId, s: stepId });
  if (!ids.success) return { ok: false, error: "Something went wrong." };
  const supabase = await createClient();
  const { error } = await supabase.rpc("wk_hint", { p_attempt: ids.data.a, p_step: ids.data.s });
  if (error) return { ok: false, error: friendly(error.message) };
  const v = await view(supabase, ids.data.a);
  return v ? { ok: true, view: v } : { ok: false, error: "Something went wrong. Please reload." };
}

export async function finishWorkout(attemptId: string): Promise<Reply<{ summary: WorkoutSummary }>> {
  const id = z.string().uuid().safeParse(attemptId);
  if (!id.success) return { ok: false, error: "Something went wrong." };
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("wk_finish", { p_attempt: id.data });
  if (error) return { ok: false, error: friendly(error.message) };
  const v = await view(supabase, id.data);
  return v ? { ok: true, view: v, summary: data as WorkoutSummary } : { ok: false, error: "Something went wrong. Please reload." };
}

export async function startSprint(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = z.object({ studentId: z.string().uuid() }).safeParse({ studentId: formData.get("studentId") });
  if (!parsed.success) return { error: "Something went wrong. Please try again." };
  const supabase = await createClient();
  const { error } = await supabase.rpc("wk_sprint_start", { p_student: parsed.data.studentId });
  if (error) return { error: friendly(error.message) };
  revalidatePath("/", "layout");
  return { ok: true };
}

export async function closeSprint(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = z
    .object({ sprintId: z.string().uuid(), status: z.enum(["completed", "abandoned"]) })
    .safeParse({ sprintId: formData.get("sprintId"), status: formData.get("status") });
  if (!parsed.success) return { error: "Something went wrong. Please try again." };
  const supabase = await createClient();
  const { error } = await supabase.rpc("wk_sprint_close", { p_sprint: parsed.data.sprintId, p_status: parsed.data.status });
  if (error) return { error: friendly(error.message) };
  revalidatePath("/", "layout");
  return { ok: true };
}
