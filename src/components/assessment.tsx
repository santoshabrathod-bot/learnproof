"use client";

import { useActionState } from "react";
import {
  finishAssessment,
  finishFollowup,
  startFollowup,
  startAssessment,
  submitAnswer,
} from "@/app/actions/assessment";
import { initialState, type ActionState } from "@/app/actions/types";
import { Button, Notice, inputClass } from "@/components/ui";

function Problem({ state }: { state: ActionState }) {
  return state.error ? <Notice tone="error">{state.error}</Notice> : null;
}

export function StartAssessmentButton({
  studentId,
  topicId,
  label,
}: {
  studentId: string;
  topicId: string;
  label: string;
}) {
  const [state, action, pending] = useActionState(startAssessment, initialState);
  return (
    <form action={action} className="space-y-2">
      <input type="hidden" name="studentId" value={studentId} />
      <input type="hidden" name="topicId" value={topicId} />
      <Button type="submit" disabled={pending}>
        {pending ? "Starting…" : label}
      </Button>
      <Problem state={state} />
    </form>
  );
}

export function AnswerForm({
  assessmentId,
  question,
  answered,
  total,
}: {
  assessmentId: string;
  question: {
    id: string;
    prompt: string;
    qtype: "mcq" | "fraction";
    options: { id: string; text: string }[] | null;
  };
  answered: number;
  total: number;
}) {
  const [state, action, pending] = useActionState(submitAnswer, initialState);
  const isLast = answered + 1 === total;
  return (
    <form action={action} className="space-y-4">
      <input type="hidden" name="assessmentId" value={assessmentId} />
      <input type="hidden" name="questionId" value={question.id} />
      {question.qtype === "mcq" ? (
        <fieldset className="space-y-2">
          <legend className="mb-3 text-lg font-semibold leading-snug">
            {question.prompt}
          </legend>
          {(question.options ?? []).map((o) => (
            <label
              key={o.id}
              className="flex min-h-11 cursor-pointer items-center gap-3 rounded-lg border border-line bg-white px-3 py-2 text-base has-[:checked]:border-accent has-[:checked]:bg-accent-soft"
            >
              <input
                type="radio"
                name="answer"
                value={o.id}
                required
                className="h-5 w-5 accent-indigo-700"
              />
              <span>{o.text}</span>
            </label>
          ))}
        </fieldset>
      ) : (
        <div>
          <label htmlFor="answer" className="mb-3 block text-lg font-semibold leading-snug">
            {question.prompt}
          </label>
          <input
            id="answer"
            name="answer"
            type="text"
            required
            maxLength={20}
            autoComplete="off"
            inputMode="text"
            placeholder="for example 3/4"
            aria-describedby="answer-hint"
            className={inputClass}
          />
          <p id="answer-hint" className="mt-1 text-xs text-muted">
            Type a fraction like 3/4, or a whole number.
          </p>
        </div>
      )}
      <Problem state={state} />
      <Button type="submit" disabled={pending}>
        {pending ? "Saving…" : isLast ? "Save last answer" : "Save and continue"}
      </Button>
    </form>
  );
}

export function FinishForm({ assessmentId, kind = "initial" }: { assessmentId: string; kind?: "initial" | "followup" }) {
  const [state, action, pending] = useActionState(kind === "followup" ? finishFollowup : finishAssessment, initialState);
  return (
    <form action={action} className="space-y-3">
      <input type="hidden" name="assessmentId" value={assessmentId} />
      <Problem state={state} />
      <Button type="submit" disabled={pending}>
        {pending ? "Working it out…" : kind === "followup" ? "See the check result" : "See the report"}
      </Button>
    </form>
  );
}

export function StartFollowupButton({ resultId }: { resultId: string }) {
  const [state, action, pending] = useActionState(startFollowup, initialState);
  return (
    <form action={action} className="space-y-2">
      <input type="hidden" name="resultId" value={resultId} />
      <Button type="submit" variant="secondary" disabled={pending}>
        {pending ? "Starting…" : "Check these gaps again"}
      </Button>
      <Problem state={state} />
    </form>
  );
}
