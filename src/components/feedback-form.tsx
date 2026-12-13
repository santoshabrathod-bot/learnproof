"use client";

import { useActionState } from "react";
import { generateFeedback } from "@/app/actions/feedback";
import { initialState } from "@/app/actions/types";
import { Button, Notice } from "@/components/ui";

export function FeedbackForm({ assessmentId }: { assessmentId: string }) {
  const [state, action, pending] = useActionState(generateFeedback, initialState);
  return (
    <form action={action} className="space-y-2">
      <input type="hidden" name="assessmentId" value={assessmentId} />
      <Button type="submit" variant="secondary" disabled={pending}>
        {pending ? "Writing feedback…" : "Write feedback on the wrong answers"}
      </Button>
      {state.error ? <Notice tone="error">{state.error}</Notice> : null}
    </form>
  );
}
