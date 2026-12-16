import { Shell } from "@/components/shell";
import { requireRole } from "@/lib/auth";

export default async function CentreLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  const profile = await requireRole("educator");
  return (
    <Shell
      role="educator"
      name={profile.full_name}
      nav={[
        { href: "/c", label: "Centre" },
        { href: "/c/materials", label: "Study material" },
        { href: "/c/papers", label: "Papers" },
        { href: "#", label: "Reports", soon: true },
      ]}
    >
      {children}
    </Shell>
  );
}
