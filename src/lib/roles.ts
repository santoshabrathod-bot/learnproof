export type Role = "student" | "parent" | "educator" | "admin";

export const ROLE_HOME: Record<Role, string> = {
  student: "/s",
  parent: "/p",
  educator: "/c",
  admin: "/admin",
};

export const ROLE_LABEL: Record<Role, string> = {
  student: "Student",
  parent: "Parent or guardian",
  educator: "Tuition centre or teacher",
  admin: "Administrator",
};

export const LEARNING_SOURCES = [
  { value: "school", label: "School" },
  { value: "tuition", label: "Tuition or coaching" },
  { value: "self_study", label: "Self-study" },
  { value: "other", label: "Other" },
] as const;

export function sourceLabel(value: string) {
  return LEARNING_SOURCES.find((s) => s.value === value)?.label ?? value;
}
