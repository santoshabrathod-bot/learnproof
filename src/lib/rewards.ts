import "server-only";
import { createClient } from "@/lib/supabase/server";

export type RewardSummary = {
  xp: number;
  level: number;
  level_floor: number;
  next_level_xp: number | null;
  streak: number;
  last_practice: string | null;
  streak_at_risk: boolean;
};
export type Gift = { id: string; unlock_level: number; unlocked: boolean; claimed: boolean; claimed_at: string | null; title: string | null };
export type Ghost = { content_id: string; percent: number; previous_percent: number | null; expires_at: string; active: boolean };

const EMPTY: RewardSummary = { xp: 0, level: 1, level_floor: 0, next_level_xp: 50, streak: 0, last_practice: null, streak_at_risk: false };

export async function getRewards(studentId: string): Promise<{ summary: RewardSummary; gifts: Gift[]; ghosts: Ghost[] }> {
  const supabase = await createClient();
  const [s, g, h] = await Promise.all([
    supabase.rpc("rw_summary", { p_student: studentId }),
    supabase.rpc("rw_gifts", { p_student: studentId }),
    supabase.rpc("rw_ghosts", { p_student: studentId }),
  ]);
  return {
    summary: (s.data as RewardSummary | null) ?? EMPTY,
    gifts: (g.data as Gift[] | null) ?? [],
    ghosts: (h.data as Ghost[] | null) ?? [],
  };
}
