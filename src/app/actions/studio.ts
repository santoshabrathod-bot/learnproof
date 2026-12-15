"use server";

import { redirect } from "next/navigation";
import { revalidatePath } from "next/cache";
import { z } from "zod";
import { requireRole } from "@/lib/auth";
import { createClient } from "@/lib/supabase/server";

const known: [string, string][] = [
  ["checks have not passed", "The checks have not passed, so this cannot be approved yet."],
  ["say why it is rejected", "Please say why it is rejected."],
  ["needs its assigned external reviewer", "This item needs its assigned external reviewer."],
  ["only the current version", "Only the current version that is in review can be decided."],
  ["cannot use the real-time route", "Content that feeds a score cannot use the real-time route."],
  ["not allowed", "You are not allowed to do that."],
];

function friendly(message: string) {
  return known.find(([k]) => message.includes(k))?.[1] ?? "Something went wrong. Please try again.";
}

function back(path: string, kind: "error" | "done", text: string): never {
  redirect(`${path}?${kind}=${encodeURIComponent(text)}`);
}

export async function decideContent(formData: FormData): Promise<void> {
  await requireRole("admin");
  const parsed = z
    .object({
      contentId: z.string().uuid(),
      version: z.coerce.number().int().positive(),
      decision: z.enum(["approve", "reject"]),
      note: z.string().trim().max(500).optional(),
    })
    .safeParse({
      contentId: formData.get("contentId"),
      version: formData.get("version"),
      decision: formData.get("decision"),
      note: formData.get("note") ?? undefined,
    });
  if (!parsed.success) back("/admin/studio/review", "error", "Check the form and try again.");
  const supabase = await createClient();
  const { error } = await supabase.rpc("content_decide", {
    p_content: parsed.data.contentId,
    p_version: parsed.data.version,
    p_decision: parsed.data.decision,
    p_note: parsed.data.note || null,
  });
  if (error) back("/admin/studio/review", "error", friendly(error.message));
  revalidatePath("/admin/studio", "layout");
  back("/admin/studio/review", "done", parsed.data.decision === "approve" ? "Approved and stored in the library." : "Rejected.");
}

export async function setRoutePolicy(formData: FormData): Promise<void> {
  await requireRole("admin");
  const parsed = z
    .object({
      key: z.enum(["content.route_default", "content.route_feeds_score"]),
      value: z.enum(["admin", "external", "realtime"]),
    })
    .safeParse({ key: formData.get("key"), value: formData.get("value") });
  if (!parsed.success) back("/admin/studio", "error", "Check the form and try again.");
  const supabase = await createClient();
  const { error } = await supabase.rpc("content_route_policy_set", { p_key: parsed.data.key, p_value: parsed.data.value });
  if (error) back("/admin/studio", "error", friendly(error.message));
  revalidatePath("/admin/studio", "layout");
  back("/admin/studio", "done", "Approval route saved.");
}
