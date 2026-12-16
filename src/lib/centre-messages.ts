import "server-only";
import { createClient } from "@/lib/supabase/server";

export type ParentNote = { id: string; body: string; created_at: string; from: string; centre: string; released: boolean };
export type ParentNotice = { id: string; title: string; body: string; created_at: string; centre: string; batch: string | null };
export type StudentNote = { id: string; body: string; created_at: string; from: string };

export async function getParentMessages(studentId: string): Promise<{ notes: ParentNote[]; notices: ParentNotice[] }> {
  const supabase = await createClient();
  const [n, c] = await Promise.all([
    supabase.rpc("teacher_notes_for_parent", { p_student: studentId }),
    supabase.rpc("notices_for_parent", { p_student: studentId }),
  ]);
  return { notes: (n.data as ParentNote[] | null) ?? [], notices: (c.data as ParentNotice[] | null) ?? [] };
}

export async function getStudentNotes(studentId: string): Promise<StudentNote[]> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("teacher_notes_for_student", { p_student: studentId });
  return (data as StudentNote[] | null) ?? [];
}

export type ParentPaper = {
  paper: string; centre: string; when: string; marks: number; out_of: number;
  questions: { position: number; prompt: string; marks: number; max: number; solution: string | null }[];
};
export async function getParentPapers(studentId: string): Promise<ParentPaper[]> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("papers_for_parent", { p_student: studentId });
  return (data as ParentPaper[] | null) ?? [];
}
