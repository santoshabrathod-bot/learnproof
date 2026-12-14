// Types and wording for the cognitive diagnostic report card (framework phase 6).
// All scores come from the database engine; nothing here calculates a score.

export type ParamCode = "P1" | "P2" | "P3" | "P4" | "P5" | "P6";
export type BandCode = "mastered" | "developing" | "emerging" | "priority_focus";

export type CogParameter = {
  code: ParamCode;
  name: string;
  short_name: string;
  status: "scored" | "insufficient" | null;
  raw: number | null;
  adjusted: number | null;
  final: number | null;
  band: BandCode | null;
  exposure: number | null;
  contributions: { question_id: string; exposure: number }[] | null;
};

export type CogIndex = { status: "available" | "unavailable"; value: number | null; missing: string[] };

export type CogReport = {
  identity: {
    student_name: string;
    class_level: number;
    topic: string;
    subject: string;
    taken_on: string;
    scoring_version: string;
    grade_band: string | null;
  };
  parameters: CogParameter[];
  independence: { scaffolded_avg: number | null; unscaffolded_avg: number | null; gap: number | null };
  indices: { foundation?: CogIndex; competency?: CogIndex };
  findings: {
    rule_code: string;
    rule_version: number;
    name: string;
    meaning: string;
    inputs: Record<string, number>;
    remediation_parameters: string[];
  }[];
  items: {
    position: number;
    prompt: string;
    archetype_code: string | null;
    archetype_name: string | null;
    max_marks: number;
    marks: number;
    vector: number[];
    scaffold_role: "scaffolded" | "unscaffolded" | null;
    expected_solution: string | null;
  }[];
  plan: {
    id: string;
    parameter_code: ParamCode;
    reason: string;
    title: string;
    instructions: string;
    duration_days: number;
    frequency: string;
    success_criterion: { metric: string; min_gain: number; measured_by?: string };
    parent_text: string;
    student_text: string;
    status: string;
    assigned_on: string;
    reassess_on: string;
    baseline_score: number | null;
    template_review: string;
  }[];
};

export type CogComparison = {
  comparable: boolean;
  reasons: string[];
  coverage_match: number | null;
  baseline_date: string;
  days_between: number;
  changes: Record<string, { status: "improved" | "steady" | "declined" | "not_comparable" | "not_measured_both_times"; from: number | null; to: number | null; change: number | null }>;
};

export const REASON_TEXT: Record<string, string> = {
  items_missing: "the earlier questions were not saved, so we cannot show these were different questions",
  shared_questions: "some of the same questions appeared both times",
  coverage_below_minimum: "the two checks did not test the skills in similar amounts",
  different_scoring_version: "the two checks were scored with different versions of the method",
  later_result_not_later: "the dates do not line up",
};

export const BAND_LABEL: Record<BandCode, string> = {
  mastered: "Mastered",
  developing: "Developing",
  emerging: "Emerging",
  priority_focus: "Priority Focus",
};

// Mastery bands, not school grades. Colours: emerald, teal, amber, coral.
export const BAND_STYLE: Record<BandCode, { chip: string; bar: string; dot: string }> = {
  mastered: { chip: "border-emerald-200 bg-emerald-50 text-emerald-800", bar: "bg-emerald-500", dot: "#10b981" },
  developing: { chip: "border-teal-200 bg-teal-50 text-teal-800", bar: "bg-teal-500", dot: "#14b8a6" },
  emerging: { chip: "border-amber-200 bg-amber-50 text-amber-800", bar: "bg-amber-500", dot: "#f59e0b" },
  priority_focus: { chip: "border-rose-200 bg-rose-50 text-rose-800", bar: "bg-rose-500", dot: "#f43f5e" },
};

export const BAND_MEANING: Record<BandCode, string> = {
  mastered: "Consistent and reliable on both simple and complex questions.",
  developing: "Solid on standard questions, with some slips when a question is harder.",
  emerging: "Inconsistent: works when a hint or familiar wording is there, slips on a twist.",
  priority_focus: "The main thing holding marks back; targeted practice is needed.",
};

// Blueprint feedback wording for scores of 75 and above, and below 50. [Name] is replaced with the child's name.
// The middle range has no wording in the blueprint; the line used for it is a draft.
const HIGH: Record<ParamCode, { parent: string; student: string }> = {
  P1: { parent: "[Name] has strong retention of foundational facts, formulas and terms without cues.", student: "You have locked in the core rules well. Keep up 5-minute weekly reviews." },
  P2: { parent: "[Name] shows real clarity on how and why concepts work, not just rote learning.", student: "You truly get why the rules work. Try explaining tough topics to a friend or younger sibling." },
  P3: { parent: "[Name] connects cause and effect well and thinks through what-if situations, which helps with Assertion-Reasoning questions.", student: "Your step-by-step logic is sharp. Keep trying Assertion-Reasoning and pattern questions." },
  P4: { parent: "[Name] applies classroom concepts to unfamiliar, real-life situations and case-study passages.", student: "You spot classroom rules in real situations, which is what unseen case studies need." },
  P5: { parent: "[Name] reads questions carefully, ignores distracting details and answers exactly what is asked.", student: "You read like a detective, spotting clues and ignoring extra numbers. Keep up that calm focus." },
  P6: { parent: "[Name] breaks down multi-step problems independently, without hints or sub-parts.", student: "You plan multi-step solutions without waiting for hints. Try mixed-chapter NCERT Exemplar problems next." },
};
const LOW: Record<ParamCode, { parent: string; student: string }> = {
  P1: { parent: "[Name] finds it hard to recall definitions or formulas without a prompt. Short daily recall drills at home will build this base.", student: "Try blurting: close your NCERT book after one page, write what you remember, then check what you missed." },
  P2: { parent: "[Name] learns the steps from the textbook without fully grasping the idea behind them, so rephrased questions cause confusion.", student: "Before solving exercises, ask yourself how you would explain the idea in simple words, without jargon." },
  P3: { parent: "[Name] sometimes jumps to conclusions or skips the middle steps of a cause-and-effect chain. If-Then flowcharts will help.", student: "Slow down and map topics with Cause, Mechanism, Effect arrows so you see every middle step." },
  P4: { parent: "[Name] handles textbook exercises well but hesitates when the same concept appears inside an unfamiliar real-life story.", student: "After each chapter, ask where the rule shows up in everyday life, and try 2 unseen case passages a week." },
  P5: { parent: "[Name] loses marks not from lack of knowledge but from rushing through questions and missing conditions.", student: "Use the No-Solving Rule: circle useful numbers, cross out distractors, and write what is asked in one short line first." },
  P6: { parent: "[Name] solves each step once shown how to start, but freezes on multi-step problems with no guidance.", student: "Follow the 10-minute stuck rule: list the formulas that might fit and test one before checking the solution." },
};

export function parentLine(p: CogParameter, name: string): string {
  const first = name.split(" ")[0] || "Your child";
  if (p.status !== "scored" || p.final === null) {
    return `There were not enough questions on ${p.short_name.toLowerCase()} to say anything fair yet. One or two more questions will fix that.`;
  }
  const t = p.final >= 75 ? HIGH[p.code].parent : p.final < 50 ? LOW[p.code].parent : `[Name] is building ${p.short_name.toLowerCase()}: steady on familiar questions and less steady on new twists. The practice below will make it more reliable.`;
  return t.replaceAll("[Name]", first);
}

export function studentLine(p: CogParameter): string {
  if (p.status !== "scored" || p.final === null) return "Not enough questions yet to say.";
  return p.final >= 75 ? HIGH[p.code].student : p.final < 50 ? LOW[p.code].student : `You are getting there on ${p.short_name.toLowerCase()}. Keep practising and it will get steadier.`;
}

export const PARAM_ORDER: ParamCode[] = ["P1", "P2", "P3", "P4", "P5", "P6"];
