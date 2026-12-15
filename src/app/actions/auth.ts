"use server";

import { redirect } from "next/navigation";
import { headers } from "next/headers";
import { createClient } from "@/lib/supabase/server";
import { env } from "@/lib/env";
import { loginSchema, signUpSchema } from "@/lib/validation";
import { loginEmail } from "@/lib/child-login";
import { ROLE_HOME, type Role } from "@/lib/roles";
import type { ActionState } from "./types";

function fieldErrors(error: import("zod").ZodError): ActionState {
  const out: Record<string, string> = {};
  for (const issue of error.issues)
    out[String(issue.path[0] ?? "form")] ??= issue.message;
  return { error: "Please fix the highlighted fields.", fieldErrors: out };
}

export async function signUp(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const parsed = signUpSchema.safeParse({
    role: formData.get("role"),
    fullName: formData.get("fullName"),
    email: formData.get("email"),
    password: formData.get("password"),
    adultAttested: formData.get("adultAttested") === "on",
  });
  if (!parsed.success) return fieldErrors(parsed.error);
  const { role, fullName, email, password, adultAttested } = parsed.data;
  const supabase = await createClient();
  const origin = (await headers()).get("origin") ?? env.siteUrl();
  const { data, error } = await supabase.auth.signUp({
    email,
    password,
    options: {
      emailRedirectTo: `${origin}/auth/callback`,
      data: {
        role,
        full_name: fullName,
        adult_attested: role === "parent" && adultAttested ? "true" : "false",
      },
    },
  });
  if (error) return { error: error.message };
  if (data.session) redirect(ROLE_HOME[role as Role]);
  return {
    ok: true,
    message: "Check your email for a confirmation link, then sign in.",
  };
}

export async function signIn(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const parsed = loginSchema.safeParse({
    email: formData.get("email"),
    password: formData.get("password"),
  });
  if (!parsed.success) return fieldErrors(parsed.error);
  const supabase = await createClient();
  const { error } = await supabase.auth.signInWithPassword({
    email: loginEmail(parsed.data.email),
    password: parsed.data.password,
  });
  if (error)
    return {
      error:
        "Email or username, or password, is not correct. If you signed up with an email, check it is confirmed.",
    };
  redirect("/account/redirect");
}

export async function signOut() {
  const supabase = await createClient();
  await supabase.auth.signOut();
  redirect("/");
}
