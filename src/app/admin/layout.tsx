import { Shell } from "@/components/shell";
import { requireRole } from "@/lib/auth";

export default async function AdminLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  const profile = await requireRole("admin");
  return (
    <Shell
      role="admin"
      name={profile.full_name}
      nav={[
        { href: "/admin", label: "Curriculum coverage" },
        { href: "/admin/studio", label: "Content Studio" },
        { href: "/admin/framework", label: "Cognitive framework" },
        { href: "/admin/cognitive-sample", label: "Cognitive report sample" },
        { href: "#", label: "Question bank", soon: true },
        { href: "#", label: "AI monitoring", soon: true },
      ]}
    >
      {children}
    </Shell>
  );
}
