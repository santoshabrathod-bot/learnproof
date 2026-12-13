import { redirect } from "next/navigation";
import { getProfile } from "@/lib/auth";
import { ROLE_HOME } from "@/lib/roles";

// Sends a signed-in user to the home page for their role.
export default async function AccountRedirect() {
  const profile = await getProfile();
  redirect(profile ? ROLE_HOME[profile.role] : "/login");
}
