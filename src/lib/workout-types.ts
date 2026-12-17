export type WorkoutAvailable = {
  content_id: string;
  title: string;
  template: string;
  template_name: string;
  parameter: string;
  difficulty: string;
  minutes: number;
  topic: string;
  unreviewed: boolean;
  open_attempt: string | null;
};

export type WorkoutStep = {
  id: string;
  text: string;
  type: "mcq" | "fraction" | "text" | "index_set" | "span" | "order" | "recall";
  state: "locked" | "open" | "done";
  options: { id: string; text: string }[] | null;
  units: string[] | null;
  correct: boolean | null;
  hints_open: number;
  hints_total: number;
  hint_texts: string[];
};

export type WorkoutSummary = {
  marks: number;
  max_marks: number;
  percent: number;
  independent_percent: number;
  hints_used: number;
  steps_correct: number;
  note: string;
};

export type WorkoutView = {
  attempt: string;
  status: "in_progress" | "completed";
  title: string;
  template: string;
  parameter: string;
  unreviewed: boolean;
  play: { parts?: { t: string; pick?: boolean }[]; problem?: string; units?: string[]; figure?: { svg: string; alt: string; label?: string } };
  steps: WorkoutStep[];
  summary: WorkoutSummary | null;
};

export type StepResult = {
  correct: boolean;
  feedback: string | null;
  reveal: string | null;
  detail?: { missed_terms?: string[]; matched?: number; total?: number; in_place?: number };
};

export type WorkoutRecommendation = WorkoutAvailable & { reason: string };

export type SprintItem = WorkoutRecommendation & { done: boolean };
export type SprintOverview = {
  sprint: string;
  status: "active" | "completed" | "abandoned";
  day_no: number;
  days: number;
  ended: boolean;
  minutes_per_day: number;
  minutes_today: number;
  items: SprintItem[];
  strip: { day_no: number; date: string; planned: number; done: number; state: "done" | "today" | "upcoming" | "missed" }[];
  streak: number;
};

export type Award = { code: string; name: string; description: string; earned: boolean; earned_at: string | null };

export type Digest = {
  days: number;
  workouts: number;
  minutes: number;
  active_days: number;
  avg_independent_percent: number | null;
  hints_used: number;
  last_practice: string | null;
  by_parameter: { parameter: string; name: string; workouts: number }[];
  sprint: { status: string; start_date: string; days: number } | null;
  badges: number;
};
export type EducatorPracticeRow = {
  student_id: string;
  name: string;
  class_level: number;
  workouts: number;
  last_practice: string | null;
  avg_independent_percent: number | null;
  hints_used: number;
};
export type ContentStat = {
  content_id: string;
  title: string;
  template: string;
  parameter: string;
  status: string;
  started: number;
  completed: number;
  avg_percent: number | null;
  avg_independent_percent: number | null;
  avg_hints: number | null;
  steps: { step: string; answered: number; first_try_correct: number }[];
};
