import { Shell } from "@/components/shell";
import { requireRole } from "@/lib/auth";

export default async function StudentLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  const profile = await requireRole("student");
  return (
    <Shell
      role="student"
      name={profile.full_name}
      nav={[
        { href: "/s", label: "My Performance" },
        { href: "/s/topics/new", label: "Register a Topic" },
        { href: "#", label: "Assessments", soon: true },
        { href: "#", label: "Improvement Missions", soon: true },
        { href: "#", label: "Performance Growth", soon: true },
        { href: "/s/record", label: "My Learning Record" },
      ]}
    >
      {children}
    </Shell>
  );
}
