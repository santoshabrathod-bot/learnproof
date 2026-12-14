import { createClient } from "@/lib/supabase/server";
import type { CogComparison, CogReport } from "@/lib/cognitive";

// The report card for one result, or null when it does not exist or the viewer may not see it.
export async function getCogReport(resultId: string): Promise<CogReport | null> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("cog_report", { p_result: resultId });
  return (data as CogReport | null) ?? null;
}

// How this result compares with the earlier one, or null when there is no earlier comparison.
export async function getCogComparison(resultId: string): Promise<CogComparison | null> {
  const supabase = await createClient();
  const { data } = await supabase.rpc("cog_comparison", { p_result: resultId });
  return (data as CogComparison | null) ?? null;
}
