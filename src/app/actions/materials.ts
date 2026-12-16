"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { aiConfigured, writeSolutions } from "@/lib/ai";

const s = (f: FormData, k: string) => String(f.get(k) ?? "").trim();

// The database decides who may do each of these. A failed call simply changes nothing.
export async function addMaterial(formData: FormData) {
  const inst = s(formData, "institutionId") || null;
  const supabase = await createClient();
  const { data } = await supabase.rpc("material_add", {
    p_institution: inst, p_class: Number(formData.get("classLevel")), p_topic: null, p_title: s(formData, "title"), p_body: s(formData, "body"),
  });
  revalidatePath("/c/materials");
  return { id: (data as string | null) ?? null };
}
export async function submitMaterial(formData: FormData) {
  const supabase = await createClient();
  await supabase.rpc("material_submit", { p_material: s(formData, "materialId") });
  revalidatePath("/c/materials");
}
export async function decideMaterial(formData: FormData) {
  const supabase = await createClient();
  await supabase.rpc("material_decide", { p_material: s(formData, "materialId"), p_approve: s(formData, "decision") === "approve" });
  revalidatePath("/c/materials");
}
export async function retireMaterial(formData: FormData) {
  const supabase = await createClient();
  await supabase.rpc("material_retire", { p_material: s(formData, "materialId") });
  revalidatePath("/c/materials");
}
export async function setCentreAi(formData: FormData) {
  const supabase = await createClient();
  await supabase.rpc("set_institution_ai", { p_institution: s(formData, "institutionId"), p_on: s(formData, "on") === "true" });
  revalidatePath("/c");
}

// One question per line: "question text | marks".
export async function createPaper(formData: FormData) {
  const lines = s(formData, "questions").split("\n").map((l) => l.trim()).filter(Boolean);
  const questions = lines.map((l) => {
    const i = l.lastIndexOf("|");
    return { prompt: (i > 0 ? l.slice(0, i) : l).trim(), marks: i > 0 ? Number(l.slice(i + 1)) || 1 : 1 };
  });
  const supabase = await createClient();
  const { data } = await supabase.rpc("paper_create", {
    p_institution: s(formData, "institutionId"), p_batch: s(formData, "batchId") || null, p_title: s(formData, "title"),
    p_class: Number(formData.get("classLevel")), p_questions: questions,
  });
  revalidatePath("/c/papers");
  return { id: (data as string | null) ?? null };
}

export async function enterPaperMarks(formData: FormData) {
  const paper = s(formData, "paperId");
  const student = s(formData, "studentId");
  const marks: Record<string, number> = {};
  for (const [k, v] of formData.entries()) {
    if (k.startsWith("m_") && String(v).trim() !== "") marks[k.slice(2)] = Number(v);
  }
  if (!paper || !student || Object.keys(marks).length === 0) return;
  const supabase = await createClient();
  await supabase.rpc("paper_enter_marks", { p_paper: paper, p_student: student, p_marks: marks });
  revalidatePath(`/c/papers/${paper}`);
}

export async function saveSolution(formData: FormData) {
  const supabase = await createClient();
  await supabase.rpc("paper_solution_set", { p_question: s(formData, "questionId"), p_solution: s(formData, "solution"), p_source: "teacher", p_reviewed: true });
  revalidatePath(`/c/papers/${s(formData, "paperId")}`);
}
export async function approveSolution(formData: FormData) {
  const supabase = await createClient();
  await supabase.rpc("paper_solution_approve", { p_question: s(formData, "questionId") });
  revalidatePath(`/c/papers/${s(formData, "paperId")}`);
}

// Asks the model for draft solved answers. Allowed only if the centre owner switched outside AI on.
// Only the wording of the questions is sent. Drafts wait for a teacher's review.
export async function generateSolutions(formData: FormData) {
  const paper = s(formData, "paperId");
  if (!paper || !aiConfigured()) return;
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("paper_for_ai", { p_paper: paper });
  if (error || !data) return;
  const d = data as { class_level: number; questions: { id: string; n: number; prompt: string; marks: number }[] };
  if (d.questions.length === 0) return;
  try {
    const found = await writeSolutions(d.class_level, d.questions.map((q) => ({ n: q.n, prompt: q.prompt, marks: q.marks })));
    for (const q of d.questions) {
      const text = found.get(q.n);
      if (text) await supabase.rpc("paper_solution_set", { p_question: q.id, p_solution: text, p_source: "ai_draft", p_reviewed: false });
    }
  } catch {
    // Nothing is saved when the model call fails.
  }
  revalidatePath(`/c/papers/${paper}`);
}
