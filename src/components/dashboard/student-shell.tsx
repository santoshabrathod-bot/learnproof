import Link from "next/link";
import { signOut } from "@/app/actions/auth";
import { Button } from "@/components/ui";

const NAV = [
  { href: "/s", label: "Home", icon: "M3 11l9-8 9 8v10H3z" },
  { href: "/s#workouts", label: "My Workouts", icon: "M13 2L4 14h7l-1 8 9-12h-7z" },
  { href: "/s#topics", label: "Assessments", icon: "M6 3h12v18H6zM9 8h6M9 12h6M9 16h4" },
  { href: "/s#journey", label: "My Progress", icon: "M4 20V10M10 20V4M16 20v-8M22 20H2" },
  { href: "/s/topics/new", label: "Topics", icon: "M12 3l9 5-9 5-9-5zM3 13l9 5 9-5" },
  { href: "/s#achievements", label: "Achievements", icon: "M8 21h8M12 17v4M7 4h10v5a5 5 0 01-10 0z" },
  { href: "/s/record", label: "My Learning Record", icon: "M5 3h14v18H5zM9 8h6M9 12h6" },
];

function Icon({ d }: { d: string }) {
  return (
    <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      <path d={d} />
    </svg>
  );
}

// Sidebar on wide screens, bottom bar on phones. Every item is a real route or a section of the home page.
export function StudentShell({ name, children }: { name: string; children: React.ReactNode }) {
  return (
    <div className="min-h-screen bg-[#f4f2ff] md:flex">
      <aside className="hidden w-60 shrink-0 flex-col bg-gradient-to-b from-[#12163a] to-[#0d1030] p-4 text-indigo-100 print:hidden md:sticky md:top-0 md:flex md:h-screen">
        <Link href="/s" className="px-3 pb-6 pt-2 text-xl font-extrabold text-white">LearnProof</Link>
        <nav aria-label="Main" className="flex flex-col gap-1">
          {NAV.map((n) => (
            <Link key={n.label} href={n.href} className="flex min-h-11 items-center gap-3 rounded-xl px-3 text-sm font-medium hover:bg-white/10 hover:text-white">
              <Icon d={n.icon} />
              {n.label}
            </Link>
          ))}
        </nav>
        <Link href="/s#workouts" className="mt-auto rounded-2xl border border-white/20 bg-gradient-to-br from-indigo-700 to-violet-700 p-4 text-white">
          <span className="block font-bold">Cognitive Gym</span>
          <span className="text-xs text-indigo-100">Train your thinking, 10 to 15 minutes a day</span>
        </Link>
        <form action={signOut} className="mt-3">
          <Button variant="secondary" type="submit" className="w-full">Sign out</Button>
        </form>
        <p className="mt-2 truncate text-center text-xs text-indigo-300">{name}</p>
      </aside>
      <div className="min-w-0 flex-1">
        <main id="main" className="px-4 pb-24 pt-4 md:px-7 md:pb-10 md:pt-6">{children}</main>
        <nav aria-label="Main (mobile)" className="fixed inset-x-0 bottom-0 z-40 grid grid-cols-5 border-t border-line bg-white pb-[env(safe-area-inset-bottom)] print:hidden md:hidden">
          {[NAV[0], NAV[1], NAV[2], NAV[3], NAV[4]].map((n) => (
            <Link key={n.label} href={n.href} className="flex min-h-14 flex-col items-center justify-center gap-0.5 text-[11px] font-semibold text-slate-600">
              <Icon d={n.icon} />
              {n.label.replace("My ", "")}
            </Link>
          ))}
        </nav>
      </div>
    </div>
  );
}
