import { StudentShell } from "@/components/dashboard/student-shell";
import { requireRole } from "@/lib/auth";

export default async function StudentLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  const profile = await requireRole("student");
  return <StudentShell name={profile.full_name}>{children}</StudentShell>;
}
