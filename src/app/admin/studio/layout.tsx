import Link from "next/link";

const NAV = [
  { href: "/admin/studio", label: "Content Dashboard" },
  { href: "/admin/studio/curriculum", label: "Curriculum Mapping" },
  { href: "/admin/studio/templates", label: "Cognitive Templates" },
  { href: "/admin/studio/generate", label: "AI Content Generator" },
  { href: "/admin/studio/review", label: "Academic Review" },
  { href: "/admin/studio/library", label: "Approved Content Library" },
  { href: "/admin/studio/analytics", label: "Content Analytics" },
  { href: "/admin/studio/settings", label: "Pilot settings" },
];

export default function StudioLayout({ children }: { children: React.ReactNode }) {
  return (
    <div>
      <nav aria-label="Content Studio" className="mb-6 flex gap-1 overflow-x-auto border-b border-slate-200">
        {NAV.map((n) => (
          <Link key={n.href} href={n.href} className="min-h-11 whitespace-nowrap px-3 py-3 text-sm text-slate-700 hover:text-violet-700">
            {n.label}
          </Link>
        ))}
      </nav>
      {children}
    </div>
  );
}
