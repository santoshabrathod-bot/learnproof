import type { Digest } from "@/lib/workout-types";

function Stat({ label, value }: { label: string; value: string }) {
  return (
    <div className="rounded-lg border border-line p-3">
      <p className="text-xs text-muted">{label}</p>
      <p className="text-xl font-semibold text-foreground">{value}</p>
    </div>
  );
}

// A calm weekly summary of practice. It says nothing about ability.
export function PracticeDigest({ digest }: { digest: Digest | null }) {
  if (!digest || digest.workouts === 0) {
    return <p className="text-sm text-muted">No practice finished in the last {digest?.days ?? 7} days yet.</p>;
  }
  const max = Math.max(1, ...digest.by_parameter.map((p) => p.workouts));
  return (
    <div className="space-y-4">
      <div className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        <Stat label="Workouts finished" value={String(digest.workouts)} />
        <Stat label="Minutes practised" value={String(digest.minutes)} />
        <Stat label="Days practised" value={`${digest.active_days} of ${digest.days}`} />
        <Stat label="Worked without hints" value={digest.avg_independent_percent === null ? "-" : `${digest.avg_independent_percent}%`} />
      </div>
      <div>
        <p className="mb-1 text-xs font-medium text-muted">Where the practice went</p>
        <ul className="space-y-1" aria-label="Practice by skill">
          {digest.by_parameter.map((p) => (
            <li key={p.parameter} className="flex items-center gap-2 text-sm">
              <span className="w-40 shrink-0 truncate">{p.name}</span>
              <span className="h-2 flex-1 overflow-hidden rounded-full bg-slate-100">
                <span className="block h-full bg-teal-600" style={{ width: `${(p.workouts / max) * 100}%` }} />
              </span>
              <span className="w-6 text-right text-xs text-muted">{p.workouts}</span>
            </li>
          ))}
        </ul>
      </div>
      <p className="text-xs text-muted">Hints used: {digest.hints_used}. This is practice activity, not a measure of ability. Only a reassessment changes the profile.</p>
    </div>
  );
}
