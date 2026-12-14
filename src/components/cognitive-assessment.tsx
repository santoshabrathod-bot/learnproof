"use client";

import { useActionState } from "react";
import { finishCognitive, startCognitive, submitCognitive } from "@/app/actions/assessment";
import { initialState } from "@/app/actions/types";
import type { CogNext } from "@/lib/assessment";
import { Button, Notice, inputClass } from "@/components/ui";

export function StartCognitiveButton({ studentId, topicId, label }: { studentId: string; topicId: string; label: string }) {
  const [state, action, pending] = useActionState(startCognitive, initialState);
  return (
    <form action={action} className="space-y-2">
      <input type="hidden" name="studentId" value={studentId} />
      <input type="hidden" name="topicId" value={topicId} />
      <Button type="submit" variant="secondary" disabled={pending}>
        {pending ? "Starting…" : label}
      </Button>
      {state.error ? <Notice tone="error">{state.error}</Notice> : null}
    </form>
  );
}

type Question = Extract<CogNext, { done: false }>["question"];

export function CognitiveAnswerForm({
  assessmentId,
  question,
  isLast,
}: {
  assessmentId: string;
  question: Question;
  isLast: boolean;
}) {
  const [state, action, pending] = useActionState(submitCognitive, initialState);
  return (
    <form action={action} className="space-y-5">
      <input type="hidden" name="assessmentId" value={assessmentId} />
      <input type="hidden" name="questionId" value={question.id} />
      <p className="text-lg font-semibold leading-snug">{question.prompt}</p>
      {question.steps.map((s, i) => (
        <div key={s.id} className="space-y-2">
          <p className="text-base">
            <span className="font-semibold">Part {i + 1}.</span> {s.text}
          </p>
          {s.type === "mcq" ? (
            <fieldset className="space-y-2">
              <legend className="sr-only">Part {i + 1}</legend>
              {(s.options ?? []).map((o) => (
                <label
                  key={o.id}
                  className="flex min-h-11 cursor-pointer items-center gap-3 rounded-lg border border-line bg-white px-3 py-2 text-base has-[:checked]:border-accent has-[:checked]:bg-accent-soft"
                >
                  <input type="radio" name={`step:${s.id}`} value={o.id} className="h-5 w-5 accent-indigo-700" />
                  <span>{o.text}</span>
                </label>
              ))}
            </fieldset>
          ) : (
            <input
              name={`step:${s.id}`}
              type="text"
              maxLength={40}
              autoComplete="off"
              aria-label={`Answer for part ${i + 1}`}
              placeholder={s.type === "fraction" ? "for example 3/4" : "type your answer"}
              className={inputClass}
            />
          )}
        </div>
      ))}
      <p className="text-xs text-muted">Leave a part empty if you do not know. It is marked as not answered.</p>
      {state.error ? <Notice tone="error">{state.error}</Notice> : null}
      <Button type="submit" disabled={pending}>
        {pending ? "Saving…" : isLast ? "Save last answer" : "Save and continue"}
      </Button>
    </form>
  );
}

export function CognitiveFinishForm({ assessmentId }: { assessmentId: string }) {
  const [state, action, pending] = useActionState(finishCognitive, initialState);
  return (
    <form action={action} className="space-y-3">
      <input type="hidden" name="assessmentId" value={assessmentId} />
      {state.error ? <Notice tone="error">{state.error}</Notice> : null}
      <Button type="submit" disabled={pending}>
        {pending ? "Working it out…" : "See the report"}
      </Button>
    </form>
  );
}
