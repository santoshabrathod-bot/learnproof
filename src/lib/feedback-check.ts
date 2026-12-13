// Checks that AI-written feedback only uses numbers that already appear in the stored
// question, answers and authored solution. Pure, so it is unit tested.

export const FEEDBACK_PROMPT_VERSION = "fb-v1";

const NUMBER = /\d+(?:\.\d+)?\s*\/\s*\d+(?:\.\d+)?|\d+(?:\.\d+)?/g;

function tokens(text: string): string[] {
  return (text.match(NUMBER) ?? []).map((t) => t.replace(/\s+/g, ""));
}

export type CheckResult = { ok: true } | { ok: false; reason: string };

export function checkFeedback(text: string, source: string[]): CheckResult {
  const t = text.trim();
  if (t.length < 20) return { ok: false, reason: "too short" };
  if (t.length > 700) return { ok: false, reason: "too long" };
  if (/\b(score|grade|marks?|percent|%)\b|%/i.test(t)) return { ok: false, reason: "mentions scoring" };
  const allowed = new Set<string>();
  for (const s of source) {
    for (const tok of tokens(s)) {
      allowed.add(tok);
      for (const part of tok.split("/")) allowed.add(part);
    }
  }
  for (const tok of tokens(t)) {
    if (!allowed.has(tok)) return { ok: false, reason: `uses ${tok}, which is not in the question or solution` };
  }
  return { ok: true };
}
