import { releaseNote } from "@/app/actions/family";
import { Button } from "@/components/ui";
import type { ParentNote, ParentNotice, StudentNote } from "@/lib/centre-messages";

const when = (s: string) => new Date(s).toLocaleDateString("en-IN", { day: "numeric", month: "short" });

export function ParentMessages({ notes, notices }: { notes: ParentNote[]; notices: ParentNotice[] }) {
  if (notes.length === 0 && notices.length === 0) {
    return <p className="text-sm text-muted">Notes and notices from your child&apos;s centre appear here.</p>;
  }
  return (
    <div className="space-y-4 text-sm">
      {notes.length > 0 ? (
        <div>
          <h3 className="font-semibold">Notes for you</h3>
          <p className="text-xs text-muted">Only you see these. Your child sees one only if you choose to show it.</p>
          <ul className="mt-2 space-y-2">
            {notes.map((n) => (
              <li key={n.id} className="rounded-lg border border-line p-3">
                <p>{n.body}</p>
                <p className="mt-1 flex flex-wrap items-center justify-between gap-2 text-xs text-muted">
                  <span>{n.from}, {n.centre} · {when(n.created_at)}</span>
                  {n.released ? <span className="font-medium text-teal-700">Shown to your child</span> : (
                    <form action={releaseNote}>
                      <input type="hidden" name="noteId" value={n.id} />
                      <Button type="submit" variant="secondary">Show to my child</Button>
                    </form>
                  )}
                </p>
              </li>
            ))}
          </ul>
        </div>
      ) : null}
      {notices.length > 0 ? (
        <div>
          <h3 className="font-semibold">Notice board</h3>
          <ul className="mt-2 space-y-2">
            {notices.map((n) => (
              <li key={n.id} className="rounded-lg border border-line p-3">
                <p className="font-medium">{n.title}</p>
                <p>{n.body}</p>
                <p className="mt-1 text-xs text-muted">{n.centre}{n.batch ? ` · ${n.batch}` : ""} · {when(n.created_at)}</p>
              </li>
            ))}
          </ul>
        </div>
      ) : null}
    </div>
  );
}

export function StudentNotes({ notes }: { notes: StudentNote[] }) {
  if (notes.length === 0) return <p className="text-sm text-muted">Notes your parent chooses to show you appear here.</p>;
  return (
    <ul className="space-y-2 text-sm">
      {notes.map((n) => (
        <li key={n.id} className="rounded-lg border border-line p-3">
          <p>{n.body}</p>
          <p className="mt-1 text-xs text-muted">{n.from} · {when(n.created_at)}</p>
        </li>
      ))}
    </ul>
  );
}
