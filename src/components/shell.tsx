import Link from "next/link";
import { signOut } from "@/app/actions/auth";
import { Button } from "@/components/ui";
import { ROLE_LABEL, type Role } from "@/lib/roles";

export type NavItem = { href: string; label: string; soon?: boolean };

export function Shell({
  role,
  name,
  nav,
  children,
}: {
  role: Role;
  name: string;
  nav: NavItem[];
  children: React.ReactNode;
}) {
  return (
    <div className="flex min-h-screen flex-col">
      <header className="border-b border-line bg-white print:hidden">
        <div className="mx-auto flex max-w-5xl items-center justify-between gap-3 px-4 py-3">
          <Link
            href="/"
            className="text-lg font-bold tracking-tight text-accent"
          >
            LearnProof
          </Link>
          <div className="flex items-center gap-3">
            <div className="hidden text-right text-xs sm:block">
              <p className="font-semibold">{name}</p>
              <p className="text-muted">{ROLE_LABEL[role]}</p>
            </div>
            <form action={signOut}>
              <Button variant="secondary" type="submit">
                Sign out
              </Button>
            </form>
          </div>
        </div>
        <nav
          aria-label="Main"
          className="mx-auto max-w-5xl overflow-x-auto px-4"
        >
          <ul className="flex gap-1 pb-2">
            {nav.map((item) => (
              <li key={item.label}>
                {item.soon ? (
                  <span
                    className="inline-flex min-h-11 items-center gap-2 whitespace-nowrap rounded-lg px-3 text-sm text-slate-400"
                    aria-disabled="true"
                  >
                    {item.label}
                    <span className="rounded bg-slate-100 px-1.5 py-0.5 text-[10px] font-medium uppercase tracking-wide text-slate-500">
                      Soon
                    </span>
                  </span>
                ) : (
                  <Link
                    href={item.href}
                    className="inline-flex min-h-11 items-center whitespace-nowrap rounded-lg px-3 text-sm font-medium text-slate-700 hover:bg-accent-soft hover:text-accent"
                  >
                    {item.label}
                  </Link>
                )}
              </li>
            ))}
          </ul>
        </nav>
      </header>
      <main id="main" className="mx-auto w-full max-w-5xl flex-1 px-4 py-6">
        {children}
      </main>
      <footer className="border-t border-line py-4 text-center text-xs text-muted print:hidden">
        LearnProof measures learning. It does not teach it.
      </footer>
    </div>
  );
}
