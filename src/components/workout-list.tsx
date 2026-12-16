"use client";

import { useActionState } from "react";
import { startWorkout } from "@/app/actions/workout";
import { initialState } from "@/app/actions/types";
import { Button, Notice } from "@/components/ui";
import type { WorkoutAvailable, WorkoutRecommendation } from "@/lib/workout-types";
import type { Ghost } from "@/lib/rewards";

export function Row({ w, studentId, ghost }: { w: WorkoutAvailable & { reason?: string }; studentId: string; ghost?: Ghost }) {
  const [state, action, pending] = useActionState(startWorkout, initialState);
  return (
    <li className="flex flex-wrap items-center justify-between gap-3 py-3">
      <div className="min-w-0">
        <p className="text-sm font-semibold">{w.title}</p>
        <p className="text-xs text-muted">
          {w.template_name} · trains {w.parameter} · about {w.minutes || 2} min · {w.topic}
          {w.unreviewed ? " · draft, not yet reviewed" : ""}
        </p>
        {w.reason ? <p className="text-xs font-medium text-violet-700">{w.reason}</p> : null}
        {ghost?.active ? (
          <p className="text-xs font-medium text-teal-700">
            Rematch: beat your own {Math.round(ghost.percent)}%. Open until {new Date(ghost.expires_at).toLocaleString("en-IN", { day: "numeric", month: "short", hour: "numeric", minute: "2-digit" })}.
            {ghost.previous_percent !== null ? ` (Your time before that: ${Math.round(ghost.previous_percent)}%.)` : ""}
          </p>
        ) : null}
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

export function WorkoutList({ workouts, studentId, recommended = [], ghosts = [] }: { workouts: WorkoutAvailable[]; studentId: string; recommended?: WorkoutRecommendation[]; ghosts?: Ghost[] }) {
  const ghostOf = (id: string) => ghosts.find((g) => g.content_id === id);
  if (workouts.length === 0) {
    return <p className="text-sm text-muted">Practice workouts appear here once a topic with workouts is registered.</p>;
  }
  return (
    <>
      {recommended.length > 0 ? (
        <div className="mb-4 rounded-lg border border-violet-200 bg-violet-50 px-3">
          <h3 className="pt-3 text-sm font-semibold text-violet-900">Recommended for today</h3>
          <ul className="divide-y divide-violet-200">
            {recommended.map((w) => (
              <Row key={w.content_id} w={w} studentId={studentId} ghost={ghostOf(w.content_id)} />
            ))}
          </ul>
          <p className="pb-3 text-xs text-muted">Chosen by fixed rules from your last cognitive check and recent practice.</p>
        </div>
      ) : null}
      <ul className="divide-y divide-line">
        {workouts.map((w) => (
          <Row key={w.content_id} w={w} studentId={studentId} ghost={ghostOf(w.content_id)} />
        ))}
      </ul>
      <p className="mt-2 text-xs text-muted">Practice never changes your measured profile. Only a reassessment does.</p>
    </>
  );
}
