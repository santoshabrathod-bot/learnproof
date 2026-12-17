"use client";

import Link from "next/link";
import { useEffect, useState, useTransition } from "react";
import { answerStep, finishWorkout, openHint } from "@/app/actions/workout";
import { Button, Card, Notice, inputClass } from "@/components/ui";
import { svgDataUrl } from "@/lib/svg-safe";
import type { StepResult, WorkoutStep, WorkoutView } from "@/lib/workout-types";

function Figure({ view }: { view: WorkoutView }) {
  const f = view.play.figure;
  if (!f?.svg) return null;
  // Shown as an image, so a drawing can never run anything.
  return (
    <figure className="mb-3 rounded-lg border border-line bg-white p-3">
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={svgDataUrl(f.svg)} alt={f.alt} className="mx-auto max-h-64 w-full object-contain" />
      {f.label ? <figcaption className="mt-1 text-center text-xs text-muted">{f.label}</figcaption> : null}
    </figure>
  );
}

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
  const [order, setOrder] = useState<string[]>([]);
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
    setOrder([]);
  }
  const tiles = step?.type === "order" && step.options ? (order.length === step.options.length ? order : step.options.map((o) => o.id)) : [];
  function move(i: number, d: number) {
    const next = [...tiles];
    const j = i + d;
    if (j < 0 || j >= next.length) return;
    [next[i], next[j]] = [next[j], next[i]];
    setOrder(next);
  }
  function toggle(i: number) {
    if (step?.type === "span") setPicked([i]);
    else setPicked((p) => (p.includes(i) ? p.filter((x) => x !== i) : [...p, i]));
  }
  function submit() {
    if (!step) return;
    const answer =
      step.type === "index_set" ? { idx: picked, unit } : step.type === "span" ? { idx: picked[0] } : step.type === "order" ? { order: tiles } : { v: text };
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
        : step.type === "order" || text.trim() !== ""
    : false;

  return (
    <div className="space-y-4">
      {view.unreviewed ? (
        <Notice tone="info">This workout is a draft that a teacher has not reviewed yet.</Notice>
      ) : null}
      <Card>
        <Figure view={view} />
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
                      {s.type === "order" && s.options ? (
                        <ol className="space-y-2">
                          {tiles.map((id, i) => (
                            <li key={id} className="flex items-center gap-2 rounded-lg border border-line bg-white px-3 py-2">
                              <span className="w-6 text-sm font-semibold text-muted">{i + 1}</span>
                              <span className="flex-1 text-base">{s.options?.find((o) => o.id === id)?.text}</span>
                              <button type="button" aria-label="Move up" disabled={i === 0} onClick={() => move(i, -1)} className="min-h-11 min-w-11 rounded-lg border border-line disabled:opacity-40">↑</button>
                              <button type="button" aria-label="Move down" disabled={i === tiles.length - 1} onClick={() => move(i, 1)} className="min-h-11 min-w-11 rounded-lg border border-line disabled:opacity-40">↓</button>
                            </li>
                          ))}
                        </ol>
                      ) : null}
                      {s.type === "recall" ? (
                        <>
                          {view.template === "brain_dump" ? <DumpTimer key={s.id} /> : null}
                          <textarea
                            value={text}
                            maxLength={400}
                            rows={4}
                            aria-label="Everything you remember, separated by commas"
                            placeholder="term, term, fact, …"
                            onChange={(e) => setText(e.target.value)}
                            className={inputClass}
                          />
                        </>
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
                      {result && result.step === s.id && !result.correct && result.detail?.missed_terms?.length ? (
                        <Notice tone="info">Terms that did not come back: {result.detail.missed_terms.join(", ")}.</Notice>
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

// A visible 60-second countdown. It guides the student; it is not enforced on the server.
function DumpTimer() {
  const [left, setLeft] = useState(60);
  useEffect(() => {
    const t = setInterval(() => setLeft((n) => Math.max(0, n - 1)), 1000);
    return () => clearInterval(t);
  }, []);
  return (
    <p className={`text-sm font-semibold ${left === 0 ? "text-red-700" : "text-violet-700"}`} role="timer" aria-live="off">
      {left === 0 ? "Time is up. Add anything last, then check." : `${left} seconds left`}
    </p>
  );
}
