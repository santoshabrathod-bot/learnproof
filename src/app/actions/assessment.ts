"use server";

import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { z } from "zod";
import { getProfile } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";
import type { ActionState } from "./types";

const known: [string, string][] = [
  ["not enough questions", "This topic does not have enough questions yet. We are adding topics gradually."],
  ["register this topic first", "Register this topic first, then start the assessment."],
  ["must link and give consent", "A parent needs to link this account and give consent before an assessment can start."],
  ["enter a fraction", "Enter a fraction such as 3/4, or a whole number."],
  ["choose one of the options", "Choose one of the options."],
  ["already answered", "That question is already answered."],
  ["answer every question", "Answer every question before finishing."],
  ["already finished", "This assessment is already finished."],
  ["is finished", "This assessment is already finished."],
  ["answer every question first", "Answer every question before finishing."],
  ["no follow-up questions", "There are no follow-up questions for these gaps yet."],
];

function friendly(message: string) {
  return known.find(([k]) => message.includes(k))?.[1] ?? "Something went wrong. Please try again.";
}

function basePath(role: string) {
  return role === "parent" ? "/p" : "/s";
}

const startSchema = z.object({ studentId: z.string().uuid(), topicId: z.string().uuid() });

export async function startAssessment(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = startSchema.safeParse({
    studentId: formData.get("studentId"),
    topicId: formData.get("topicId"),
  });
  if (!parsed.success) return { error: "Something went wrong. Please try again." };
  const profile = await getProfile();
  if (!profile) redirect("/login");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("start_assessment", {
    p_student: parsed.data.studentId,
    p_topic: parsed.data.topicId,
  });
  if (error || !data) return { error: friendly(error?.message ?? "") };
  redirect(`${basePath(profile.role)}/assess/${data}`);
}

const answerSchema = z.object({
  assessmentId: z.string().uuid(),
  questionId: z.string().uuid(),
  answer: z.string().trim().min(1, "Choose or type an answer.").max(40),
});

export async function submitAnswer(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = answerSchema.safeParse({
    assessmentId: formData.get("assessmentId"),
    questionId: formData.get("questionId"),
    answer: formData.get("answer") ?? "",
  });
  if (!parsed.success) return { error: parsed.error.issues[0]?.message ?? "Check your answer." };
  const supabase = await createClient();
  const { error } = await supabase.rpc("submit_answer", {
    p_assessment: parsed.data.assessmentId,
    p_question: parsed.data.questionId,
    p_answer: parsed.data.answer,
  });
  if (error) return { error: friendly(error.message) };
  revalidatePath(`/s/assess/${parsed.data.assessmentId}`);
  revalidatePath(`/p/assess/${parsed.data.assessmentId}`);
  return { ok: true };
}

export async function finishAssessment(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = z.object({ assessmentId: z.string().uuid() }).safeParse({
    assessmentId: formData.get("assessmentId"),
  });
  if (!parsed.success) return { error: "Something went wrong. Please try again." };
  const profile = await getProfile();
  if (!profile) redirect("/login");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("finish_assessment", {
    p_assessment: parsed.data.assessmentId,
  });
  if (error || !data) return { error: friendly(error?.message ?? "") };
  revalidatePath("/s");
  revalidatePath("/p");
  redirect(`${basePath(profile.role)}/reports/${data}`);
}

export async function startFollowup(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = z.object({ resultId: z.string().uuid() }).safeParse({ resultId: formData.get("resultId") });
  if (!parsed.success) return { error: "Something went wrong. Please try again." };
  const profile = await getProfile();
  if (!profile) redirect("/login");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("start_followup", { p_result: parsed.data.resultId });
  if (error || !data) return { error: friendly(error?.message ?? "") };
  redirect(`${basePath(profile.role)}/assess/${data}`);
}

export async function finishFollowup(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = z.object({ assessmentId: z.string().uuid() }).safeParse({ assessmentId: formData.get("assessmentId") });
  if (!parsed.success) return { error: "Something went wrong. Please try again." };
  const profile = await getProfile();
  if (!profile) redirect("/login");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("finish_followup", { p_assessment: parsed.data.assessmentId });
  if (error || !data) return { error: friendly(error?.message ?? "") };
  revalidatePath("/s");
  revalidatePath("/p");
  redirect(`${basePath(profile.role)}/followups/${data}`);
}

export async function startCognitive(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = startSchema.safeParse({ studentId: formData.get("studentId"), topicId: formData.get("topicId") });
  if (!parsed.success) return { error: "Something went wrong. Please try again." };
  const profile = await getProfile();
  if (!profile) redirect("/login");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("cog_start", {
    p_student: parsed.data.studentId,
    p_topic: parsed.data.topicId,
  });
  if (error || !data) return { error: friendly(error?.message ?? "") };
  redirect(`${basePath(profile.role)}/cogassess/${data}`);
}

export async function submitCognitive(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = z
    .object({ assessmentId: z.string().uuid(), questionId: z.string().uuid() })
    .safeParse({ assessmentId: formData.get("assessmentId"), questionId: formData.get("questionId") });
  if (!parsed.success) return { error: "Something went wrong. Please try again." };
  // Each part arrives as a field named "step:<id>".
  const answers: Record<string, string> = {};
  for (const [k, v] of formData.entries()) {
    if (k.startsWith("step:") && typeof v === "string") answers[k.slice(5, 45)] = v.trim().slice(0, 40);
  }
  const supabase = await createClient();
  const { error } = await supabase.rpc("cog_submit", {
    p_assessment: parsed.data.assessmentId,
    p_question: parsed.data.questionId,
    p_answers: answers,
  });
  if (error) return { error: friendly(error.message) };
  revalidatePath(`/s/cogassess/${parsed.data.assessmentId}`);
  revalidatePath(`/p/cogassess/${parsed.data.assessmentId}`);
  return { ok: true };
}

export async function finishCognitive(_: ActionState, formData: FormData): Promise<ActionState> {
  const parsed = z.object({ assessmentId: z.string().uuid() }).safeParse({ assessmentId: formData.get("assessmentId") });
  if (!parsed.success) return { error: "Something went wrong. Please try again." };
  const profile = await getProfile();
  if (!profile) redirect("/login");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("cog_finish", { p_assessment: parsed.data.assessmentId });
  if (error || !data) return { error: friendly(error?.message ?? "") };
  // A repeat check is compared with the previous one. The comparison decides whether the two are comparable.
  await supabase.rpc("cog_compare_latest", { p_result: data as string });
  revalidatePath("/s");
  revalidatePath("/p");
  redirect(`${basePath(profile.role)}/cognitive/${data}`);
}
