// Sample data for the clickable prototype of the Cognitive Gym and Content Studio. Invented numbers, no real student.
export const GYM_PARAMS = [
  { code: "P1", name: "Recall", start: 84, now: 85 },
  { code: "P2", name: "Concept Clarity", start: 52, now: 58 },
  { code: "P3", name: "Logical Reasoning", start: 61, now: 63 },
  { code: "P4", name: "Application", start: 72, now: 73 },
  { code: "P5", name: "Comprehension", start: 42, now: 53 },
  { code: "P6", name: "Independent Solving", start: 38, now: 45 },
] as const;

export const TODAY = {
  title: "Today’s Cognitive Workout",
  minutes: 11,
  objective: "Spot the numbers that do not matter, then solve the first step without a hint.",
  activities: [
    { id: "sniper", name: "Sniper Mode", detail: "Filter the noise", parameter: "P5", minutes: 4 },
    { id: "myth", name: "MythBuster", detail: "Spot the glitch", parameter: "P2", minutes: 4 },
    { id: "ladder", name: "Un-Scaffold Ladder", detail: "Fog of war, step 1 solo", parameter: "P6", minutes: 3 },
  ],
};

export const JOURNEY = [
  { day: "Mon", state: "done" },
  { day: "Tue", state: "done" },
  { day: "Wed", state: "today" },
  { day: "Thu", state: "next" },
  { day: "Fri", state: "next" },
  { day: "Sat", state: "next" },
  { day: "Sun", state: "check" },
] as const;

export const BADGES = [
  { name: "Eagle Eye", rule: "Filtered 10 distractors in a row without rushing", earned: true },
  { name: "Solo Starter", rule: "Started 5 multi-step problems with no hint", earned: false, progress: "3 of 5" },
  { name: "MythBuster", rule: "Caught a misconception that came back", earned: true },
  { name: "Logic Builder", rule: "Connected 5 cause-and-effect chains correctly", earned: false, progress: "1 of 5" },
  { name: "Memory Streak", rule: "Recalled a topic after 3, 7 and 30 days", earned: false, progress: "1 of 3" },
];

export const RETENTION = [
  { topic: "Multiplying fractions", due: "in 3 days", kind: "3-day recall" },
  { topic: "Multiplying fractions", due: "in 7 days", kind: "7-day check" },
  { topic: "Reassessment", due: "in 8 days", kind: "Equivalent form, new questions" },
];

// Sniper Mode drill: the same pilot-topic question the diagnostic uses, rewritten as a noisy prompt.
export const SNIPER = {
  parts: [
    { t: "A recipe needs ", k: "plain" },
    { t: "3/4 cup of milk", k: "given" },
    { t: " for one batch. Meera has ", k: "plain" },
    { t: "5 cups of milk", k: "noise" },
    { t: ", ", k: "plain" },
    { t: "12 eggs", k: "noise" },
    { t: " and a ", k: "plain" },
    { t: "2 litre jug", k: "noise" },
    { t: ". She wants to make ", k: "plain" },
    { t: "2/3 of a batch", k: "given" },
    { t: ". ", k: "plain" },
    { t: "How much milk does she need?", k: "asked" },
  ] as { t: string; k: "plain" | "given" | "noise" | "asked" }[],
  units: ["cups", "litres", "eggs"],
  correctUnit: "cups",
  answer: "1/2",
};

export const MYTH = {
  claim: [
    { t: "Riya says: “", bad: false },
    { t: "Multiplying always makes a number bigger", bad: true },
    { t: ", so 1/2 × 1/4", bad: false },
    { t: " must be bigger than 1/2.", bad: false },
  ],
  reasons: [
    { id: "a", t: "Multiplying by a fraction less than 1 gives a smaller number", ok: true },
    { id: "b", t: "Multiplying only works with whole numbers", ok: false },
    { id: "c", t: "The denominators are added when you multiply", ok: false },
  ],
  patch: "1/8",
};

export const STUDIO = {
  statuses: [
    { label: "Draft", n: 14, tone: "slate" },
    { label: "In review", n: 6, tone: "purple" },
    { label: "Approved", n: 22, tone: "teal" },
    { label: "Rejected", n: 3, tone: "rose" },
  ],
  coverage: [
    { code: "P1", name: "Recall", n: 5 },
    { code: "P2", name: "Concept Clarity", n: 9 },
    { code: "P3", name: "Logical Reasoning", n: 4 },
    { code: "P4", name: "Application", n: 6 },
    { code: "P5", name: "Comprehension", n: 11 },
    { code: "P6", name: "Independent Solving", n: 10 },
  ],
  queue: [
    { title: "Spot the glitch: product is bigger", format: "MythBuster", topic: "Multiplying fractions", route: "Admin approval" },
    { title: "Milk and eggs: filter the noise", format: "Sniper Mode", topic: "Multiplying fractions", route: "Admin approval" },
    { title: "Form B: equivalent reassessment", format: "Assessment form", topic: "Multiplying fractions", route: "External expert" },
  ],
  checks: [
    "Curriculum alignment",
    "Subject correctness",
    "Answer accuracy",
    "Age appropriateness",
    "Cognitive parameter mapping",
    "Difficulty",
    "Evaluation rubric",
    "Misconception validity",
  ],
};
