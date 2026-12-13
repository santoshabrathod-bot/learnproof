import { Shell } from "@/components/shell";
import { requireRole } from "@/lib/auth";

export default async function ParentLayout({
  children,
}: {
  children: React.ReactNode;
}) {
  const profile = await requireRole("parent");
  return (
    <Shell
      role="parent"
      name={profile.full_name}
      nav={[
        { href: "/p", label: "My children" },
        { href: "/p/children/new", label: "Add a child" },
        { href: "/p/link", label: "Link using a child's code" },
        { href: "#", label: "Weekly reports", soon: true },
      ]}
    >
      {children}
    </Shell>
  );
}
