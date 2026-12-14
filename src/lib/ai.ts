import "server-only";
import type { ReviewItem } from "@/lib/assessment";
import { FEEDBACK_PROMPT_VERSION, checkFeedback } from "@/lib/feedback-check";

export const AI_MODEL = process.env.AI_MODEL || "claude-sonnet-5-5";

export function aiConfigured(): boolean {
  return Boolean(process.env.ANTHROPIC_API_KEY);
}

export type FeedbackItem = { n: number; question_id: string; text: string; status: "validated" | "needs_review" };

function sourceOf(i: ReviewItem): string[] {
  return [i.prompt, i.student_answer ?? "", i.correct_answer ?? "", i.explanation ?? "", i.mistake ?? "",
    ...i.steps.flatMap((s) => [s.title, s.text]), ...(i.options ?? []).map((o) => o.text)];
}

// Asks the model for a short, kind explanation of each wrong answer. No names or personal
// details are sent: only the question, the two answers and the stored solution.
export async function writeFeedback(wrong: ReviewItem[]): Promise<FeedbackItem[]> {
  const key = process.env.ANTHROPIC_API_KEY;
  if (!key) throw new Error("not configured");
  const payload = wrong.map((i) => ({
    n: i.n,
    question: i.prompt,
    answer_given: i.student_answer,
    approved_answer: i.correct_answer,
    solution_steps: i.steps.map((s) => `${s.title}: ${s.text}`),
    likely_slip: i.mistake,
  }));
  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({
      model: AI_MODEL,
      max_tokens: 3000,
      system:
        "You help a school child understand mistakes in a maths check. For each question write 2 or 3 short, kind sentences for a Class 7 child: say what the answer given probably shows, then how to get the approved answer. Use only the numbers that appear in the question, the answers and the solution steps. Never mention scores, grades, marks or percentages. Never say the child is weak. Reply with one line per question and nothing else, in exactly this form: Q<n>: <feedback on a single line>. For example: Q3: You may have added instead of multiplying. Try again with the rule from the steps.",
      messages: [{ role: "user", content: JSON.stringify(payload) }],
    }),
    signal: AbortSignal.timeout(45_000),
  });
  if (!res.ok) {
    let kind = "";
    try {
      const e = (await res.json()) as { error?: { type?: string; message?: string } };
      kind = [e.error?.type, e.error?.message].filter(Boolean).join(": ").slice(0, 160);
    } catch {}
    throw new Error(`model request failed (${res.status}${kind ? `, ${kind}` : ""})`);
  }
  const body = (await res.json()) as { content?: { type: string; text?: string }[] };
  const text = body.content?.find((c) => c.type === "text")?.text ?? "";
  const found = new Map<number, string>();
  for (const m of text.matchAll(/^\s*Q(\d+)\s*[:.)-]\s*(.+?)\s*$/gm)) found.set(Number(m[1]), m[2]);
  if (found.size === 0) throw new Error("unreadable model reply");
  return wrong.map((i) => {
    const f = found.get(i.n);
    const ok = typeof f === "string" && checkFeedback(f, sourceOf(i)).ok;
    return { n: i.n, question_id: i.question_id, text: ok ? (f as string) : "", status: ok ? "validated" : "needs_review" };
  });
}

export { FEEDBACK_PROMPT_VERSION };
