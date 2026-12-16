import { addGift, claimGift, removeGift } from "@/app/actions/rewards";
import { Button } from "@/components/ui";
import type { Gift, RewardSummary } from "@/lib/rewards";

function LevelBar({ s }: { s: RewardSummary }) {
  const span = s.next_level_xp === null ? 1 : s.next_level_xp - s.level_floor;
  const pct = s.next_level_xp === null ? 100 : Math.min(100, Math.round(((s.xp - s.level_floor) / span) * 100));
  return (
    <div>
      <div className="flex items-baseline justify-between">
        <b className="text-2xl">Level {s.level}</b>
        <span className="text-sm text-muted">{s.xp} points</span>
      </div>
      <div className="mt-2 h-2.5 overflow-hidden rounded-full bg-violet-100" role="progressbar" aria-valuenow={pct} aria-valuemin={0} aria-valuemax={100} aria-label="Progress to next level">
        <div className="h-full rounded-full bg-violet-600" style={{ width: `${pct}%` }} />
      </div>
      <p className="mt-1 text-xs text-muted">
        {s.next_level_xp === null ? "Top level reached." : `${s.next_level_xp - s.xp} more points for level ${s.level + 1}.`}
      </p>
    </div>
  );
}

function StreakLine({ s }: { s: RewardSummary }) {
  if (s.streak === 0) return <p className="text-sm text-muted">Finish a workout to start a streak.</p>;
  return (
    <p className="text-sm">
      <b>{s.streak} practice {s.streak === 1 ? "day" : "days"}</b> in a row.{" "}
      <span className="text-muted">One missed day will not break it.</span>
    </p>
  );
}

const NOTE = "Points come from finished practice, up to five workouts a day. They never change the measured profile and are never compared with other children.";

export function RewardsCard({ summary, gifts }: { summary: RewardSummary; gifts: Gift[] }) {
  return (
    <div className="space-y-3">
      <LevelBar s={summary} />
      <StreakLine s={summary} />
      {gifts.length > 0 ? (
        <ul className="space-y-2">
          {gifts.map((g) => (
            <li key={g.id} className={`rounded-lg border p-3 text-sm ${g.claimed ? "border-teal-300 bg-teal-50" : g.unlocked ? "border-violet-300 bg-violet-50" : "border-line bg-slate-50 text-muted"}`}>
              {g.claimed ? (
                <p><b>🎁 {g.title}</b> <span className="text-xs text-muted">from your parent</span></p>
              ) : g.unlocked ? (
                <form action={claimGift} className="flex items-center justify-between gap-2">
                  <span><b>A surprise from your parent is ready!</b></span>
                  <input type="hidden" name="giftId" value={g.id} />
                  <Button type="submit">Open it</Button>
                </form>
              ) : (
                <p>🎁 A surprise from your parent opens at <b>level {g.unlock_level}</b>.</p>
              )}
            </li>
          ))}
        </ul>
      ) : null}
      <p className="text-xs text-muted">{NOTE}</p>
    </div>
  );
}

export function ParentRewards({ studentId, summary, gifts }: { studentId: string; summary: RewardSummary; gifts: Gift[] }) {
  return (
    <div className="space-y-3">
      <LevelBar s={summary} />
      <StreakLine s={summary} />
      <div>
        <h3 className="text-sm font-semibold">Gifts you have set</h3>
        <p className="text-xs text-muted">Your child sees only that a surprise is waiting, and its level. The gift is yours to give.</p>
        {gifts.length === 0 ? <p className="mt-1 text-sm text-muted">None yet.</p> : (
          <ul className="mt-2 space-y-1 text-sm">
            {gifts.map((g) => (
              <li key={g.id} className="flex items-center justify-between gap-2 rounded-lg border border-line px-3 py-2">
                <span>🎁 {g.title} <span className="text-xs text-muted">· level {g.unlock_level}{g.claimed ? " · opened" : g.unlocked ? " · ready to open" : ""}</span></span>
                {g.claimed ? null : (
                  <form action={removeGift}>
                    <input type="hidden" name="giftId" value={g.id} />
                    <Button type="submit" variant="secondary">Remove</Button>
                  </form>
                )}
              </li>
            ))}
          </ul>
        )}
        <form action={addGift} className="mt-3 flex flex-wrap items-end gap-2">
          <input type="hidden" name="studentId" value={studentId} />
          <label className="min-w-40 flex-1 text-xs font-medium">Gift
            <input name="title" required maxLength={80} placeholder="e.g. Ice cream trip" className="mt-1 block w-full rounded-lg border border-line px-3 py-2 text-sm" />
          </label>
          <label className="text-xs font-medium">Opens at level
            <select name="level" defaultValue="3" className="mt-1 block rounded-lg border border-line px-3 py-2 text-sm">
              {[2, 3, 4, 5, 6, 7, 8, 9, 10].map((l) => <option key={l} value={l}>{l}</option>)}
            </select>
          </label>
          <Button type="submit">Add gift</Button>
        </form>
      </div>
      <p className="text-xs text-muted">{NOTE}</p>
    </div>
  );
}
