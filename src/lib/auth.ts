import "server-only";
import { cache } from "react";
import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { ROLE_HOME, type Role } from "@/lib/roles";

export type Profile = { id: string; role: Role; full_name: string };

// Data access layer: every protected layout calls these. Identity comes from the
// verified JWT, then the profile row is read under RLS.
export const getProfile = cache(async (): Promise<Profile | null> => {
  const supabase = await createClient();
  const { data: claims } = await supabase.auth.getClaims();
  const id = claims?.claims?.sub;
  if (!id) return null;
  const { data } = await supabase
    .from("profiles")
    .select("id, role, full_name")
    .eq("id", id)
    .maybeSingle();
  return (data as Profile | null) ?? null;
});

export async function requireRole(role: Role): Promise<Profile> {
  const profile = await getProfile();
  if (!profile) redirect("/login");
  if (profile.role !== role) redirect(ROLE_HOME[profile.role]);
  return profile;
}
