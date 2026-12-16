"use server";

import { revalidatePath } from "next/cache";
import { createClient } from "@/lib/supabase/server";
import { addChildSchema, childLoginSchema, codeSchema } from "@/lib/validation";
import { createAdminClient } from "@/lib/supabase/admin";
import { childEmail } from "@/lib/child-login";
import type { ActionState } from "./types";

function rpcMessage(message: string) {
  // Our RPCs raise readable messages; hide anything else behind a generic one.
  const known = [
    "confirm you are an adult",
    "consent notice is out of date",
    "not your child",
    "code not valid",
    "already",
    "this action needs",
    "set up your student profile",
    "not a member",
    "username",
    "login not found",
    "already linked",
  ];
  return known.some((k) => message.includes(k))
    ? message
    : "Something went wrong. Please try again.";
}

export async function addChild(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const parsed = addChildSchema.safeParse({
    fullName: formData.get("fullName"),
    classLevel: formData.get("classLevel"),
    dateOfBirth: formData.get("dateOfBirth") || undefined,
    relationship: formData.get("relationship"),
    consent: formData.get("consent") === "on",
  });
  if (!parsed.success) {
    const fe: Record<string, string> = {};
    for (const i of parsed.error.issues) fe[String(i.path[0])] ??= i.message;
    return { error: "Please fix the highlighted fields.", fieldErrors: fe };
  }
  const policy = String(formData.get("policyVersion") ?? "");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("create_child", {
    p_full_name: parsed.data.fullName,
    p_class_level: parsed.data.classLevel,
    p_date_of_birth: parsed.data.dateOfBirth,
    p_relationship: parsed.data.relationship,
    p_policy_version: policy,
  });
  if (error) return { error: rpcMessage(error.message) };
  revalidatePath("/p");
  return {
    ok: true,
    message: "Child added and consent recorded.",
    code: String(data),
  };
}

export async function createClaimCode(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const studentId = String(formData.get("studentId") ?? "");
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("create_student_claim_code", {
    p_student: studentId,
  });
  if (error) return { error: rpcMessage(error.message) };
  return {
    ok: true,
    code: String(data),
    message:
      "Give this code to your child. It works once and expires in 7 days.",
  };
}

export async function claimStudentRecord(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const parsed = codeSchema.safeParse({ code: formData.get("code") });
  if (!parsed.success)
    return {
      error: parsed.error.issues[0].message,
      fieldErrors: { code: parsed.error.issues[0].message },
    };
  const supabase = await createClient();
  const { error } = await supabase.rpc("claim_student_record", {
    p_code: parsed.data.code,
  });
  if (error) return { error: rpcMessage(error.message) };
  revalidatePath("/s");
  return {
    ok: true,
    message: "Linked. Your parent's record is now your learning record.",
  };
}

export async function createOwnStudentRecord(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const level = Number(formData.get("classLevel"));
  if (!Number.isInteger(level) || level < 5 || level > 12)
    return {
      error: "Choose your class.",
      fieldErrors: { classLevel: "Choose your class" },
    };
  const supabase = await createClient();
  const { error } = await supabase.rpc("create_own_student_record", {
    p_class_level: level,
    p_date_of_birth: null,
  });
  if (error) return { error: rpcMessage(error.message) };
  revalidatePath("/s");
  return { ok: true };
}

export async function createParentLinkCode(): Promise<ActionState> {
  const supabase = await createClient();
  const { data, error } = await supabase.rpc("create_parent_link_code");
  if (error) return { error: rpcMessage(error.message) };
  return {
    ok: true,
    code: String(data),
    message: "Give this code to your parent or guardian. It expires in 7 days.",
  };
}

export async function redeemParentLink(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const parsed = codeSchema.safeParse({ code: formData.get("code") });
  if (!parsed.success)
    return {
      error: parsed.error.issues[0].message,
      fieldErrors: { code: parsed.error.issues[0].message },
    };
  if (formData.get("consent") !== "on")
    return {
      error: "You need to give consent to continue.",
      fieldErrors: { consent: "Required" },
    };
  const supabase = await createClient();
  const { error } = await supabase.rpc("redeem_parent_link_code", {
    p_code: parsed.data.code,
    p_relationship: String(formData.get("relationship") ?? "parent"),
    p_policy_version: String(formData.get("policyVersion") ?? ""),
  });
  if (error) return { error: rpcMessage(error.message) };
  revalidatePath("/p");
  return {
    ok: true,
    message: "Linked. Your child now appears on your dashboard.",
  };
}

export async function shareWithCentre(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const parsed = codeSchema.safeParse({ code: formData.get("code") });
  if (!parsed.success)
    return {
      error: parsed.error.issues[0].message,
      fieldErrors: { code: parsed.error.issues[0].message },
    };
  if (formData.get("consent") !== "on")
    return {
      error: "Tick the box to agree to share results.",
      fieldErrors: { consent: "Required" },
    };
  const supabase = await createClient();
  const { error } = await supabase.rpc("redeem_student_invite", {
    p_code: parsed.data.code,
    p_student: String(formData.get("studentId") ?? ""),
    p_policy_version: String(formData.get("policyVersion") ?? ""),
  });
  if (error) return { error: rpcMessage(error.message) };
  revalidatePath("/p");
  return {
    ok: true,
    message:
      "Shared. The centre can now see this child's assessment results. You can stop sharing at any time.",
  };
}

export async function endEnrollment(formData: FormData) {
  const supabase = await createClient();
  await supabase.rpc("end_enrollment", {
    p_enrollment: String(formData.get("enrollmentId") ?? ""),
  });
  revalidatePath("/p");
  revalidatePath("/c");
}

// A parent creates a username login for a child who has no email. The parent is checked by the database
// first; only then does the server use its service key, to create an already-confirmed account (no email is sent).
export async function createChildLogin(
  _: ActionState,
  formData: FormData,
): Promise<ActionState> {
  const parsed = childLoginSchema.safeParse({
    studentId: formData.get("studentId"),
    username: formData.get("username"),
    password: formData.get("password"),
  });
  if (!parsed.success) {
    const fe: Record<string, string> = {};
    for (const i of parsed.error.issues) fe[String(i.path[0])] ??= i.message;
    return { error: "Please fix the highlighted fields.", fieldErrors: fe };
  }
  const { studentId, username, password } = parsed.data;
  const supabase = await createClient();
  const { data: name, error: checkError } = await supabase.rpc("child_login_precheck", {
    p_student: studentId,
    p_username: username,
  });
  if (checkError) return { error: rpcMessage(checkError.message) };
  const admin = createAdminClient();
  if (!admin) {
    return { error: "Child logins are not switched on for this site yet. The site owner needs to add the service key." };
  }
  const { data: child } = await supabase.from("students").select("full_name").eq("id", studentId).single<{ full_name: string }>();
  const { data: parent } = await supabase.auth.getUser();
  const { data: created, error: createError } = await admin.auth.admin.createUser({
    email: childEmail(String(name)),
    password,
    email_confirm: true,
    user_metadata: { role: "student", full_name: child?.full_name ?? "Student" },
  });
  if (createError || !created.user) return { error: "Could not create the login. Please try again." };
  const { error: markError } = await admin
    .from("profiles")
    .update({ username: String(name), created_by_parent: parent.user?.id })
    .eq("id", created.user.id);
  const { error: attachError } = markError
    ? { error: markError }
    : await supabase.rpc("attach_child_login", { p_student: studentId, p_profile: created.user.id });
  if (attachError) {
    await admin.auth.admin.deleteUser(created.user.id);
    return { error: rpcMessage(attachError.message) };
  }
  revalidatePath(`/p/children/${studentId}`);
  return {
    ok: true,
    message: `Done. ${child?.full_name ?? "Your child"} can sign in with the username "${name}" and the password you chose. Write them down: there is no email to reset them.`,
  };
}

// A parent turns one privacy choice on or off. It is saved in a permanent log, with the
// wording version, and takes effect straight away. The database checks it is their child.
export async function setConsent(formData: FormData) {
  const student = String(formData.get("studentId") ?? "");
  const purpose = String(formData.get("purpose") ?? "");
  const decision = String(formData.get("decision") ?? "");
  const policy = String(formData.get("policyVersion") ?? "");
  if (!student || !purpose || !["granted", "withdrawn"].includes(decision)) return;
  const supabase = await createClient();
  await supabase.rpc("set_consent", {
    p_student: student,
    p_purpose: purpose,
    p_decision: decision,
    p_policy: policy,
  });
  revalidatePath("/p");
}

// A parent lets their child see a note from the centre.
export async function releaseNote(formData: FormData) {
  const id = String(formData.get("noteId") ?? "");
  if (!id) return;
  const supabase = await createClient();
  await supabase.rpc("teacher_note_release", { p_note: id });
  revalidatePath("/p");
  revalidatePath("/s");
}
