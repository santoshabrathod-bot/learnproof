// Checks after migration 52 on a restored real-Supabase copy: signed-out denied, legitimate roles still work, triggers fire.


import { createClient } from "@supabase/supabase-js";
const URL_ = process.env.API_URL, ANON = process.env.ANON_KEY, PW = "LearnProof-Test-1!";
const R = []; const check = (n, ok, d = "") => R.push({ n, ok, d });
const client = () => createClient(URL_, ANON, { auth: { persistSession: false } });
async function as(e) { const c = client(); await c.auth.signInWithPassword({ email: e, password: PW }); return c; }
const anon = client(), parent = await as("e2e-parent@learnproof.test"), other = await as("e2e-other-parent@learnproof.test"), owner = await as("e2e-owner@learnproof.test");
const child = (await parent.from("students").select("id").limit(1).single()).data.id;
const inst = (await owner.from("institutions").select("id").limit(1).single()).data.id;
const denied = (r) => !!r.error && /permission denied/i.test(r.error.message);
for (const [fn, args] of [["consent_state", { p_student: child, p_purpose: "ai_evaluation" }], ["set_consent", { p_student: child, p_purpose: "report_link", p_decision: "withdrawn", p_policy: "2026-12-v1" }],
  ["batch_institution", { p_batch: child }], ["can_see_batch", { p_batch: child }], ["teaches_batch", { p_batch: child }], ["institution_activity", { p_institution: inst, p_limit: 5 }],
  ["update_institution_profile", { p_institution: inst, p_name: "x", p_city: "x", p_kind: "tuition_centre", p_tagline: "x", p_accent: "#000000" }],
  ["assign_batch_teacher", { p_batch: child, p_profile: child }], ["unassign_batch_teacher", { p_batch: child, p_profile: child }], ["ai_allowed_for_assessment", { p_assessment: child }],
  ["on_batch_created", {}], ["on_enrollment_started", {}], ["on_member_joined", {}]]) {
  const r = await anon.rpc(fn, args); check(`signed-out: ${fn} denied`, denied(r), r.error?.message ?? "NOT DENIED");
}
const cs = await parent.rpc("consent_state", { p_student: child, p_purpose: "ai_evaluation" }); check("signed-in: consent_state is internal-only now", denied(cs), cs.error?.message);
const sc = await parent.rpc("set_consent", { p_student: child, p_purpose: "report_link", p_decision: "withdrawn", p_policy: "2026-12-v1" }); check("parent can still set consent for own child", !sc.error, sc.error?.message);
const sco = await other.rpc("set_consent", { p_student: child, p_purpose: "report_link", p_decision: "granted", p_policy: "2026-12-v1" }); check("other parent cannot set consent for the child", !!sco.error, sco.error?.message);
const up = await owner.rpc("update_institution_profile", { p_institution: inst, p_name: "Synthetic Centre", p_city: "Pune", p_kind: "tuition_centre", p_tagline: "Test", p_accent: "#4f46e5" }); check("centre owner can still update profile", !up.error, up.error?.message);
const upp = await parent.rpc("update_institution_profile", { p_institution: inst, p_name: "Hijack", p_city: "x", p_kind: "tuition_centre", p_tagline: "x", p_accent: "#000000" }); check("parent cannot update centre profile", !!upp.error, upp.error?.message);
const act = await owner.rpc("institution_activity", { p_institution: inst, p_limit: 5 }); check("centre owner can still read activity log", !act.error, `${act.data?.length ?? 0} rows`);
const b = await owner.from("batches").insert({ institution_id: inst, name: "Synthetic batch" }).select("id").single(); check("owner can create a batch (trigger on_batch_created fires)", !b.error, b.error?.message);
const act2 = await owner.rpc("institution_activity", { p_institution: inst, p_limit: 20 }); check("batch creation logged by trigger", JSON.stringify(act2.data ?? []).includes("batch"), "");
const ai = await parent.rpc("ai_allowed_for_assessment", { p_assessment: child }); check("signed-in: ai_allowed_for_assessment still callable", !ai.error, ai.error?.message);
console.log(R.map((r) => `${r.ok ? "PASS" : "FAIL"}  ${r.n}${r.d ? "  (" + r.d + ")" : ""}`).join("\n"));
console.log(`passed ${R.filter((r) => r.ok).length} of ${R.length}`);
