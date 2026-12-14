import "server-only";
import { createClient } from "@/lib/supabase/server";
import type { DimensionScore } from "@/lib/report";

export type ResultRow = {
  id: string;
  assessment_id: string;
  student_id: string;
  topic_id: string;
  items_answered: number;
  overall_score: number;
  overall_low: number;
  overall_high: number;
  band: string;
  band_low: string;
  band_high: string;
  evidence: "insufficient" | "initial";
  dimension_scores: Record<string, DimensionScore>;
  misconceptions: { code: string; title: string; description: string; times: number }[];
  uses_unreviewed: boolean;
  attempt_no: number;
  previous_result: string | null;
  created_at: string;
  topics: {
    title: string;
    chapters: { title: string; subjects: { name: string }; classes: { level: number } };
  };
  students: { full_name: string; class_level: number } | null;
};

const RESULT_COLUMNS =
  "id, assessment_id, student_id, topic_id, items_answered, overall_score, overall_low, overall_high, band, band_low, band_high, evidence, dimension_scores, misconceptions, uses_unreviewed, attempt_no, previous_result, created_at, topics(title, chapters(title, subjects(name), classes(level))), students(full_name, class_level)";

export async function getResults(studentId?: string): Promise<ResultRow[]> {
  const supabase = await createClient();
  let q = supabase
    .from("assessment_results")
    .select(RESULT_COLUMNS)
    .eq("scoring_version", "prototype-v1")
    .order("created_at", { ascending: false });
  if (studentId) q = q.eq("student_id", studentId);
  const { data } = await q.returns<ResultRow[]>();
  return data ?? [];
}

export async function getResult(id: string): Promise<ResultRow | null> {
  const supabase = await createClient();
  const { data } = await supabase
    .from("assessment_results")
    .select(RESULT_COLUMNS)
    .eq("id", id)
    .maybeSingle<ResultRow>();
  return data ?? null;
}

// Topic ids that have enough questions to assess today.
export async function getAssessableTopics(topicIds: string[]): Promise<Set<string>> {
  if (topicIds.length === 0) return new Set();
  const supabase = await createClient();
  const { data } = await supabase.rpc("assessable_topics", { p_topics: topicIds });
  return new Set((data as string[] | null) ?? []);
}

// Topic ids with an assessment started but not finished, mapped to its id.
export async function getOpenAssessments(studentId?: string): Promise<Map<string, string>> {
  const supabase = await createClient();
  let q = supabase.from("assessments").select("id, topic_id").eq("status", "in_progress").eq("kind", "initial");
  if (studentId) q = q.eq("student_id", studentId);
  const { data } = await q.returns<{ id: string; topic_id: string }[]>();
  return new Map((data ?? []).map((a) => [a.topic_id, a.id]));
}

export type NextQuestion =
  | { done: true; answered: number; total: number }
  | {
      done: false;
      answered: number;
      total: number;
      question: {
        id: string;
        prompt: string;
        qtype: "mcq" | "fraction";
        options: { id: string; text: string }[] | null;
      };
    };

export type ReviewItem = {
  n: number;
  question_id: string;
  prompt: string;
  qtype: "mcq" | "fraction";
  options: { id: string; text: string }[] | null;
  dimension: string;
  difficulty: number | null;
  student_answer: string | null;
  correct_answer: string | null;
  status: "correct" | "incorrect";
  evidence: string;
  steps: { title: string; text: string }[];
  explanation: string | null;
  mistake: string | null;
  misconception: { code: string; title: string; suspected: string | null } | null;
  validation: "validated" | "authored" | "needs_review";
  rubric_version: number;
};

export type ReviewRow = {
  assessment_id: string;
  items: ReviewItem[];
  rubric_version: number;
  generator: string;
  validation_status: "validated" | "needs_review";
  generated_at: string;
};

// The frozen question-by-question review. Row-level security decides who may read it.
export async function getReview(assessmentId: string): Promise<ReviewRow | null> {
  const supabase = await createClient();
  const { data } = await supabase
    .from("assessment_reviews")
    .select("assessment_id, items, rubric_version, generator, validation_status, generated_at")
    .eq("assessment_id", assessmentId)
    .maybeSingle<ReviewRow>();
  return data ?? null;
}

export type FeedbackRow = {
  assessment_id: string;
  items: { n: number; question_id: string; text: string; status: "validated" | "needs_review" }[];
  model: string;
  prompt_version: string;
  validation_status: "validated" | "needs_review";
};

export async function getFeedback(assessmentId: string): Promise<FeedbackRow | null> {
  const supabase = await createClient();
  const { data } = await supabase
    .from("review_feedback")
    .select("assessment_id, items, model, prompt_version, validation_status")
    .eq("assessment_id", assessmentId)
    .maybeSingle<FeedbackRow>();
  return data ?? null;
}

export type FollowupGap = { code: string; title: string; suspected: string | null; asked: number; correct: number; again: number };

export type FollowupRow = {
  assessment_id: string;
  source_result: string;
  student_id: string;
  items: ReviewItem[];
  gaps: FollowupGap[];
  uses_unreviewed: boolean;
  created_at: string;
  topics: { title: string };
  students: { full_name: string } | null;
};

export async function getFollowup(assessmentId: string): Promise<FollowupRow | null> {
  const supabase = await createClient();
  const { data } = await supabase
    .from("followup_results")
    .select("assessment_id, source_result, student_id, items, gaps, uses_unreviewed, created_at, topics(title), students(full_name)")
    .eq("assessment_id", assessmentId)
    .maybeSingle<FollowupRow>();
  return data ?? null;
}

// Framework (cognitive) form: topics with a form ready, open attempts, and finished reports.
export async function getCogReadyTopics(topicIds: string[]): Promise<Set<string>> {
  if (topicIds.length === 0) return new Set();
  const supabase = await createClient();
  const { data } = await supabase.rpc("cog_topics_ready", { p_topics: topicIds });
  return new Set((data as string[] | null) ?? []);
}

export async function getOpenCog(studentId?: string): Promise<Map<string, string>> {
  const supabase = await createClient();
  let q = supabase.from("assessments").select("id, topic_id").eq("status", "in_progress").eq("kind", "cognitive");
  if (studentId) q = q.eq("student_id", studentId);
  const { data } = await q.returns<{ id: string; topic_id: string }[]>();
  return new Map((data ?? []).map((a) => [a.topic_id, a.id]));
}

export async function getCogResults(studentId?: string): Promise<{ id: string; topic_id: string }[]> {
  const supabase = await createClient();
  let q = supabase
    .from("assessment_results")
    .select("id, topic_id")
    .neq("scoring_version", "prototype-v1")
    .order("created_at", { ascending: false });
  if (studentId) q = q.eq("student_id", studentId);
  const { data } = await q.returns<{ id: string; topic_id: string }[]>();
  return data ?? [];
}

export type CogNext =
  | { done: true; answered: number; total: number }
  | {
      done: false;
      answered: number;
      total: number;
      question: {
        id: string;
        prompt: string;
        section: string | null;
        steps: { id: string; text: string; type: "mcq" | "fraction" | "text"; options: { id: string; text: string }[] | null }[];
      };
    };
