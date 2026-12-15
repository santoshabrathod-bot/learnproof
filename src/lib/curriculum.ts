import "server-only";
import { createClient } from "@/lib/supabase/server";
import type { CurriculumChapter } from "@/components/forms";

type ChapterRow = {
  id: string;
  number: number;
  title: string;
  classes: { level: number };
  subjects: { code: string; name: string };
  topics: { id: string; title: string; sort_order: number; status: string }[];
};

export async function getCurriculum(): Promise<CurriculumChapter[]> {
  const supabase = await createClient();
  const { data, error } = await supabase
    .from("chapters")
    .select(
      "id, number, title, classes!inner(level), subjects!inner(code, name), topics(id, title, sort_order, status)",
    )
    .order("number")
    .returns<ChapterRow[]>();
  if (error) throw new Error("Could not load the curriculum");
  return data.map((c) => ({
    id: c.id,
    number: c.number,
    title: c.title,
    classLevel: c.classes.level,
    subjectCode: c.subjects.code,
    subjectName: c.subjects.name,
    topics: c.topics
      .filter((t) => t.status === "active")
      .sort((a, b) => a.sort_order - b.sort_order)
      .map((t) => ({ id: t.id, title: t.title })),
  }));
}

export async function getPolicyVersion(): Promise<string> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("current_policy_version");
  return String(data ?? "");
}

export type Student = {
  id: string;
  full_name: string;
  class_level: number;
  consent_status: "pending" | "granted" | "withdrawn";
  profile_id: string | null;
};

export async function getVisibleStudents(): Promise<Student[]> {
  const supabase = await createClient();
  const { data } = await supabase
    .from("students")
    .select("id, full_name, class_level, consent_status, profile_id")
    .order("full_name")
    .returns<Student[]>();
  return data ?? [];
}

export type RegisteredTopic = {
  id: string;
  student_id: string;
  topic_id: string;
  learning_source: string;
  learned_on: string;
  confidence: number | null;
  created_at: string;
  topics: {
    title: string;
    status: string;
    chapters: {
      number: number;
      title: string;
      classes: { level: number };
      subjects: { name: string };
    };
  };
};

export async function getRegisteredTopics(
  studentId?: string,
): Promise<RegisteredTopic[]> {
  const supabase = await createClient();
  let q = supabase
    .from("student_topics")
    .select(
      "id, student_id, topic_id, learning_source, learned_on, confidence, created_at, topics!inner(title, status, chapters!inner(number, title, classes!inner(level), subjects!inner(name)))",
    )
    .order("created_at", { ascending: false });
  if (studentId) q = q.eq("student_id", studentId);
  const { data } = await q.returns<RegisteredTopic[]>();
  return data ?? [];
}

export type SiblingTopic = { id: string; title: string; chapterTitle: string };

// Other topics in the chapters a student has registered, so the home page can offer
// an assessment without making the family pick the topic again.
export async function getSiblingTopics(
  registeredTopicIds: string[],
): Promise<SiblingTopic[]> {
  if (registeredTopicIds.length === 0) return [];
  const supabase = await createClient();
  const { data: mine } = await supabase
    .from("topics")
    .select("chapter_id")
    .in("id", registeredTopicIds)
    .returns<{ chapter_id: string }[]>();
  const chapterIds = [...new Set((mine ?? []).map((t) => t.chapter_id))];
  if (chapterIds.length === 0) return [];
  const { data } = await supabase
    .from("topics")
    .select("id, title, sort_order, chapters!inner(title)")
    .in("chapter_id", chapterIds)
    .eq("status", "active")
    .order("sort_order")
    .returns<{ id: string; title: string; sort_order: number; chapters: { title: string } }[]>();
  return (data ?? [])
    .filter((t) => !registeredTopicIds.includes(t.id) && t.title !== "Whole chapter")
    .map((t) => ({ id: t.id, title: t.title, chapterTitle: t.chapters.title }));
}
