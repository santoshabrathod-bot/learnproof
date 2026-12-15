import { z } from "zod";

const text = (min: number, max: number) => z.string().trim().min(min).max(max);

export const signUpSchema = z
  .object({
    role: z.enum(["student", "parent", "educator"]),
    fullName: text(2, 120),
    email: z.string().trim().toLowerCase().email().max(254),
    password: z.string().min(10, "Use at least 10 characters").max(128),
    adultAttested: z.boolean(),
  })
  .refine((v) => v.role !== "parent" || v.adultAttested, {
    path: ["adultAttested"],
    message: "Parents and guardians must confirm they are 18 or older",
  });

export const loginSchema = z.object({
  email: z.string().trim().toLowerCase().min(3, "Enter your email or username").max(254),
  password: z.string().min(1).max(128),
});

export const addChildSchema = z.object({
  fullName: text(1, 120),
  classLevel: z.coerce.number().int().min(5).max(12),
  dateOfBirth: z
    .string()
    .optional()
    .transform((v) => (v ? v : null))
    .refine(
      (v) => v === null || /^\d{4}-\d{2}-\d{2}$/.test(v),
      "Use a valid date",
    ),
  relationship: z.enum(["mother", "father", "guardian", "parent"]),
  consent: z.literal(true, { error: "You need to give consent to continue" }),
});

export const codeSchema = z.object({
  code: z
    .string()
    .trim()
    .toUpperCase()
    .regex(/^[A-Z2-9]{8}$/, "Codes have 8 letters and numbers"),
});

export const centreSchema = z.object({
  name: text(2, 120),
  city: z.string().trim().max(80).optional().default(""),
});

export const batchSchema = z.object({
  name: text(1, 80),
  classLevel: z.coerce.number().int().min(5).max(12).optional(),
});

export const topicSchema = z
  .object({
    studentId: z.string().uuid(),
    topicId: z.string().uuid().optional(),
    chapterId: z.string().uuid().optional(),
    customTitle: z.string().trim().max(160).optional().default(""),
    source: z.enum(["school", "tuition", "self_study", "other"]),
    learnedOn: z
      .string()
      .regex(/^\d{4}-\d{2}-\d{2}$/, "Choose the date you learned it"),
    confidence: z.coerce.number().int().min(1).max(5).optional(),
  })
  .refine((v) => v.topicId || (v.chapterId && v.customTitle.length >= 2), {
    message: "Choose a topic, or enter its name under a chapter",
  });

export type SignUpInput = z.infer<typeof signUpSchema>;

export const childLoginSchema = z.object({
  studentId: z.string().uuid(),
  username: z.string().trim().toLowerCase().regex(/^[a-z][a-z0-9_.]{2,19}$/, "3 to 20 letters, numbers, dots or underscores, starting with a letter"),
  password: z.string().min(8, "Use at least 8 characters").max(128),
});
