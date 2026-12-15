"use client";

import { useActionState } from "react";
import { closeSprint, startSprint } from "@/app/actions/workout";
import { initialState } from "@/app/actions/types";
import { Row } from "@/components/workout-list";
import { Button, Notice } from "@/components/ui";
import type { SprintOverview } from "@/lib/workout-types";

const STATE_STYLE: Record<string, string> = {
  done: "bg-teal-600 text-white",
  today: "border-2 border-violet-600 bg-white text-violet-800",
  upcoming: "bg-slate-100 text-slate-500",
  missed: "bg-amber-100 text-amber-800",
};
const STATE_LABEL: Record<string, string> = { done: "done", today: "today", upcoming: "coming up", missed: "missed" };

export function SprintCard({ studentId, sprint }: { studentId: string; sprint: SprintOverview | null }) {
  const [startState, startAction, starting] = useActionState(startSprint, initialState);
  const [closeState, closeAction, closing] = useActionState(closeSprint, initialState);
  if (!sprint) {
    return (
      <form action={startAction} className="space-y-3">
        <p className="text-sm">A sprint is 7 short days, about 12 minutes a day, picked from your last cognitive check.</p>
        <input type="hidden" name="studentId" value={studentId} />
        <Button type="submit" disabled={starting}>{starting ? "Planning…" : "Start a 7-day sprint"}</Button>
        {startState.error ? <Notice tone="error">{startState.error}</Notice> : null}
      </form>
    );
  }
  const doneToday = sprint.items.length > 0 && sprint.items.every((i) => i.done);
  return (
    <div className="space-y-4">
      <ol className="flex flex-wrap gap-2" aria-label="Sprint days">
        {sprint.strip.map((d) => (
          <li key={d.day_no} className={`flex h-12 w-12 flex-col items-center justify-center rounded-lg text-xs font-semibold ${STATE_STYLE[d.state]}`} title={`Day ${d.day_no}: ${STATE_LABEL[d.state]}`}>
            <span>{d.day_no}</span>
            <span className="text-[10px] font-normal">{STATE_LABEL[d.state]}</span>
          </li>
        ))}
      </ol>
      <p className="text-sm text-muted">
        {sprint.ended ? "The 7 days are over." : `Day ${sprint.day_no} of ${sprint.days}`}
        {sprint.streak > 1 ? ` · ${sprint.streak}-day streak` : ""}
        {!sprint.ended ? ` · about ${sprint.minutes_today} minutes today` : ""}
      </p>
      {sprint.ended ? (
        <Notice tone="info">Sprint over. To see what changed, take the next cognitive check from your topic list. It uses a new form with different questions.</Notice>
      ) : null}
      {!sprint.ended && sprint.items.length > 0 ? (
        <>
          {doneToday ? <Notice tone="info">Today&apos;s sprint is done. Come back tomorrow.</Notice> : null}
          <ul className="divide-y divide-line">
            {sprint.items.map((w) =>
              w.done ? (
                <li key={w.content_id} className="py-3 text-sm text-muted">✓ {w.title} · {w.template_name}</li>
              ) : (
                <Row key={w.content_id} w={w} studentId={studentId} />
              ),
            )}
          </ul>
        </>
      ) : null}
      <form action={closeAction} className="flex flex-wrap gap-2">
        <input type="hidden" name="sprintId" value={sprint.sprint} />
        {sprint.ended ? (
          <Button type="submit" name="status" value="completed" disabled={closing}>Finish the sprint</Button>
        ) : (
          <Button type="submit" name="status" value="abandoned" variant="secondary" disabled={closing}>Stop the sprint early</Button>
        )}
      </form>
      {closeState.error ? <Notice tone="error">{closeState.error}</Notice> : null}
      <p className="text-xs text-muted">Sprint practice does not change your measured profile. Only a reassessment does.</p>
    </div>
  );
}

export function BadgeRow({ awards }: { awards: { code: string; name: string; description: string; earned: boolean }[] }) {
  return (
    <>
      <ul className="grid grid-cols-2 gap-2 sm:grid-cols-3">
        {awards.map((a) => (
          <li key={a.code} className={`rounded-lg border p-3 text-sm ${a.earned ? "border-teal-300 bg-teal-50" : "border-line bg-slate-50 text-muted"}`}>
            <p className="font-semibold">{a.earned ? "★ " : ""}{a.name}</p>
            <p className="text-xs">{a.description}</p>
            <p className="mt-1 text-xs font-medium">{a.earned ? "Earned" : "Not yet"}</p>
          </li>
        ))}
      </ul>
      <p className="mt-2 text-xs text-muted">Practice badges reward finishing practice. They are not a measure of ability and do not change your profile.</p>
    </>
  );
}
