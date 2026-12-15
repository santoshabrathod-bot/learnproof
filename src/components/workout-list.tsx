"use client";

import { useActionState } from "react";
import { startWorkout } from "@/app/actions/workout";
import { initialState } from "@/app/actions/types";
import { Button, Notice } from "@/components/ui";
import type { WorkoutAvailable } from "@/lib/workout-types";

function Row({ w, studentId }: { w: WorkoutAvailable; studentId: string }) {
  const [state, action, pending] = useActionState(startWorkout, initialState);
  return (
    <li className="flex flex-wrap items-center justify-between gap-3 py-3">
      <div className="min-w-0">
        <p className="text-sm font-semibold">{w.title}</p>
        <p className="text-xs text-muted">
          {w.template_name} · trains {w.parameter} · about {w.minutes || 2} min · {w.topic}
          {w.unreviewed ? " · draft, not yet reviewed" : ""}
        </p>
        {state.error ? <Notice tone="error">{state.error}</Notice> : null}
      </div>
      <form action={action}>
        <input type="hidden" name="studentId" value={studentId} />
        <input type="hidden" name="contentId" value={w.content_id} />
        <Button type="submit" variant="secondary" disabled={pending}>
          {pending ? "Opening…" : w.open_attempt ? "Continue" : "Start"}
        </Button>
      </form>
    </li>
  );
}

export function WorkoutList({ workouts, studentId }: { workouts: WorkoutAvailable[]; studentId: string }) {
  if (workouts.length === 0) {
    return <p className="text-sm text-muted">Practice workouts appear here once a topic with workouts is registered.</p>;
  }
  return (
    <>
      <ul className="divide-y divide-line">
        {workouts.map((w) => (
          <Row key={w.content_id} w={w} studentId={studentId} />
        ))}
      </ul>
      <p className="mt-2 text-xs text-muted">Practice never changes your measured profile. Only a reassessment does.</p>
    </>
  );
}
