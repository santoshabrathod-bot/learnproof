import { notFound } from "next/navigation";
import type { Metadata } from "next";
import { FollowupView } from "@/components/followup-view";
import { getFollowup } from "@/lib/assessment";

export const metadata: Metadata = { title: "Follow-up check" };

export default async function FollowupPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const f = await getFollowup(id);
  if (!f) notFound();
  return <FollowupView f={f} role="student" reportHref={`/s/reports/${f.source_result}`} />;
}
