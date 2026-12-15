import "server-only";
import { createClient } from "@/lib/supabase/server";

export type ContentRow = {
  id: string;
  title: string;
  status: "draft" | "in_review" | "approved" | "rejected" | "retired";
  parameter_code: string;
  difficulty: string;
  approval_route: "admin" | "external" | "realtime";
  feeds_score: boolean;
  current_version: number;
  approved_version: number | null;
  template_code: string;
  topic_id: string;
  created_at: string;
  topics: { title: string };
};

export async function getContent(): Promise<ContentRow[]> {
  const supabase = await createClient();
  const { data } = await supabase
    .from("content_items")
    .select("id, title, status, parameter_code, difficulty, approval_route, feeds_score, current_version, approved_version, template_code, topic_id, created_at, topics(title)")
    .order("created_at", { ascending: false })
    .returns<ContentRow[]>();
  return data ?? [];
}

export const ROUTE_LABEL: Record<string, string> = {
  admin: "Admin approval",
  external: "External expert",
  realtime: "Real-time (practice only)",
};

export const STATUS_LABEL: Record<string, string> = {
  draft: "Draft",
  in_review: "In review",
  approved: "Approved",
  rejected: "Rejected",
  retired: "Retired",
};
