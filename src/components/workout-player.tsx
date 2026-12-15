"use client";

import Link from "next/link";
import { useState, useTransition } from "react";
import { answerStep, finishWorkout, openHint } from "@/app/actions/workout";
import { Button, Card, Notice, inputClass } from "@/components/ui";
import type { StepResult, WorkoutStep, WorkoutView } from "@/lib/workout-types";

function Passage({ view, step, picked, onPick }: { view: WorkoutView; step: WorkoutStep | undefined; picked: number[]; onPick: (i: number) => void }) {
  const parts = view.play.parts;
  if (!parts) return view.play.problem ? <p className="rounded-lg bg-slate-50 p-4 text-lg leading-snug">{view.play.problem}</p> : null;
  const selecting = step?.state === "open" && (step.type === "index_set" || step.type === "span");
  return (
    <p className="rounded-lg bg-slate-50 p-4 text-lg leading-relaxed">
      {parts.map((p, i) =>
        p.pick && selecting ? (
          <button
            key={i}
            type="button"
            onClick={() => onPick(i)}
            aria-pressed={picked.includes(i)}
            className={`mx-0.5 rounded px-1 underline decoration-dotted ${picked.includes(i) ? "bg-violet-200 text-violet-900" : "bg-white hover:bg-violet-50"}`}
          >
            {p.t}
          </button>
        ) : (
          <span key={i}>{p.t}</span>
        ),
      )}
    </p>
  );
}

export function WorkoutPlayer({ initial, base }: { initial: WorkoutView; base: string }) {
  const [view, setView] = useState(initial);
  const [picked, setPicked] = useState<number[]>([]);
  const [unit, setUnit] = useState("");
  const [text, setText] = useState("");
  const [result, setResult] = useState<(StepResult & { step: string }) | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [pending, start] = useTransition();

  const step = view.steps.find((s) => s.state === "open");
  const finished = view.status === "completed" && view.summary;
  const allDone = !step && view.steps.length > 0 && !finished;

  function reset() {
    setPicked([]);
    setUnit("");
    setText("");
  }
  function toggle(i: number) {
    if (step?.type === "span") setPicked([i]);
    else setPicked((p) => (p.includes(i) ? p.filter((x) => x !== i) : [...p, i]));
  }
  function submit() {
    if (!step) return;
    const answer =
      step.type === "index_set" ? { idx: picked, unit } : step.type === "span" ? { idx: picked[0] } : { v: text };
    setError(null);
    start(async () => {
      const r = await answerStep({ attemptId: view.attempt, stepId: step.id, answer });
      if (!r.ok) return setError(r.error);
      setView(r.view);
      setResult({ ...r.result, step: step.id });
      if (r.result.correct || !r.view.steps.find((s) => s.id === step.id && s.state === "open")) reset();
    });
  }
  function hint() {
    if (!step) return;
    setError(null);
    start(async () => {
      const r = await openHint(view.attempt, step.id);
      if (!r.ok) return setError(r.error);
      setView(r.view);
    });
  }
  function finish() {
    setError(null);
    start(async () => {
      const r = await finishWorkout(view.attempt);
      if (!r.ok) return setError(r.error);
      setView(r.view);
    });
  }

  if (finished && view.summary) {
    const s = view.summary;
    return (
      <Card title="Workout complete">
        <div className="grid gap-3 sm:grid-cols-3">
          <Stat label="Marks" value={`${s.marks} of ${s.max_marks}`} />
          <Stat label="Independent work" value={`${Math.round(s.independent_percent)}%`} />
          <Stat label="Hints used" value={String(s.hints_used)} />
        </div>
        <p className="mt-3 text-sm text-muted">{s.note}</p>
        <div className="mt-4">
          <Link href={base} className="text-sm font-semibold text-accent underline">
            Back to home
          </Link>
        </div>
      </Card>
    );
  }

  const ready = step
    ? step.type === "index_set"
      ? picked.length > 0 && unit !== ""
      : step.type === "span"
        ? picked.length === 1
        : step.type === "mcq" || text.trim() !== ""
    : false;

  return (
    <div className="space-y-4">
      {view.unreviewed ? (
        <Notice tone="info">This workout is a draft that a teacher has not reviewed yet.</Notice>
      ) : null}
      <Card>
        <Passage view={view} step={step} picked={picked} onPick={toggle} />
        <ol className="mt-5 space-y-5">
          {view.steps
            .filter((s) => s.state !== "locked")
            .map((s) => {
              const open = s.id === step?.id;
              return (
                <li key={s.id} className={open ? "" : "opacity-80"}>
                  <p className="text-base font-semibold">{s.text}</p>
                  {s.state === "done" ? (
                    <p className={`mt-1 text-sm ${s.correct ? "text-emerald-700" : "text-slate-600"}`}>
                      {s.correct ? "Correct." : "Not correct."}
                      {result?.step === s.id ? ` ${(s.correct ? result.feedback : result.reveal ?? result.feedback) ?? ""}` : ""}
                    </p>
                  ) : null}
                  {open ? (
                    <div className="mt-2 space-y-3">
                      {s.type === "index_set" && s.units ? (
                        <fieldset className="flex flex-wrap gap-2">
                          <legend className="sr-only">Unit of the answer</legend>
                          {s.units.map((u) => (
                            <label key={u} className="flex min-h-11 cursor-pointer items-center gap-2 rounded-lg border border-line bg-white px-3 text-sm has-[:checked]:border-accent has-[:checked]:bg-accent-soft">
                              <input type="radio" name="unit" value={u} checked={unit === u} onChange={() => setUnit(u)} className="accent-indigo-700" />
                              {u}
                            </label>
                          ))}
                        </fieldset>
                      ) : null}
                      {s.type === "index_set" || s.type === "span" ? (
                        <p className="text-xs text-muted">Tap the parts in the passage above. {s.type === "index_set" ? "Then choose the unit." : ""}</p>
                      ) : null}
                      {s.type === "mcq" ? (
                        <fieldset className="space-y-2">
                          <legend className="sr-only">Choose one</legend>
                          {(s.options ?? []).map((o) => (
                            <label key={o.id} className="flex min-h-11 cursor-pointer items-center gap-3 rounded-lg border border-line bg-white px-3 py-2 text-base has-[:checked]:border-accent has-[:checked]:bg-accent-soft">
                              <input type="radio" name={`o-${s.id}`} value={o.id} checked={text === o.id} onChange={() => setText(o.id)} className="h-5 w-5 accent-indigo-700" />
                              <span>{o.text}</span>
                            </label>
                          ))}
                        </fieldset>
                      ) : null}
                      {s.type === "fraction" || s.type === "text" ? (
                        <input
                          type="text"
                          value={text}
                          maxLength={40}
                          autoComplete="off"
                          aria-label="Your answer"
                          placeholder={s.type === "fraction" ? "for example 3/4" : "type your answer"}
                          onChange={(e) => setText(e.target.value)}
                          className={inputClass}
                        />
                      ) : null}
                      {s.hint_texts.length > 0 ? (
                        <ul className="space-y-1 rounded-lg bg-amber-50 p-3 text-sm">
                          {s.hint_texts.map((h, i) => (
                            <li key={i}>Hint {i + 1}: {h}</li>
                          ))}
                        </ul>
                      ) : null}
                      {result && result.step === s.id && !result.correct ? (
                        <Notice tone="info">{result.feedback ?? "Not quite. Try again."}</Notice>
                      ) : null}
                      <div className="flex flex-wrap gap-2">
                        <Button type="button" onClick={submit} disabled={pending || !ready}>
                          {pending ? "Checking…" : "Check"}
                        </Button>
                        {s.hints_total > s.hints_open ? (
                          <Button type="button" variant="secondary" onClick={hint} disabled={pending}>
                            Hint ({s.hints_total - s.hints_open} left, costs marks)
                          </Button>
                        ) : null}
                      </div>
                    </div>
                  ) : null}
                </li>
              );
            })}
        </ol>
        {error ? <div className="mt-3"><Notice tone="error">{error}</Notice></div> : null}
        {allDone ? (
          <div className="mt-5">
            <Button type="button" onClick={finish} disabled={pending}>
              {pending ? "Finishing…" : "Finish workout"}
            </Button>
          </div>
        ) : null}
      </Card>
    </div>
  );
}

function Stat({ label, value }: { label: string; value: string }) {
  return (
    <div className="rounded-lg border border-line p-3">
      <p className="text-xs text-muted">{label}</p>
      <p className="text-xl font-semibold text-foreground">{value}</p>
    </div>
  );
}
