// Seeds a local Supabase stack with synthetic data through the app's own database functions.


import { createClient } from "@supabase/supabase-js";
const URL_ = process.env.API_URL, ANON = process.env.ANON_KEY;
const PW = "LearnProof-Test-1!";
async function as(email) {
  const c = createClient(URL_, ANON, { auth: { persistSession: false } });
  const { error } = await c.auth.signInWithPassword({ email, password: PW });
  if (error) throw new Error(`sign-in ${email}: ${error.message}`);
  return c;
}
function must(r, what) { if (r.error) throw new Error(`${what}: ${r.error.message}`); return r.data; }
const parent = await as("e2e-parent@learnproof.test");
const owner = await as("e2e-owner@learnproof.test");
const pol = "2026-12-v1";
const child = must(await parent.rpc("create_child", { p_full_name: "Synthetic Riya", p_class_level: 7, p_date_of_birth: "2014-05-01", p_relationship: "mother", p_policy_version: pol }), "create_child");
const childId = typeof child === "string" ? child : child?.id ?? child;
for (const p of ["ai_evaluation", "report_link"]) must(await parent.rpc("set_consent", { p_student: childId, p_purpose: p, p_decision: "granted", p_policy: pol }), "consent " + p);
must(await parent.rpc("set_consent", { p_student: childId, p_purpose: "ai_evaluation", p_decision: "withdrawn", p_policy: pol }), "withdraw");
const inst = must(await owner.rpc("create_institution", { p_name: "Synthetic Centre", p_city: "Pune" }), "create_institution");
const code = must(await owner.rpc("create_institution_invite", { p_institution: inst, p_kind: "student" }), "invite");
must(await parent.rpc("redeem_student_invite", { p_code: code, p_student: childId, p_policy_version: pol }), "redeem");
const { data: topic } = await parent.from("topics").select("id").eq("title", "Multiplying two fractions").single();
must(await parent.rpc("register_topic", { p_student: childId, p_topic: topic.id, p_source: "tuition", p_learned_on: "2026-12-10" }), "register_topic");
const a = must(await parent.rpc("start_assessment", { p_student: childId, p_topic: topic.id }), "start");
const aid = typeof a === "string" ? a : a.id ?? a.assessment_id;
const { data: items } = await parent.from("assessment_responses").select("question_id").eq("assessment_id", aid);
let qs = items?.map((i) => i.question_id) ?? [];
if (!qs.length) { const { data: q2 } = await parent.from("questions").select("id").eq("topic_id", topic.id).eq("pool", "core").limit(12); qs = q2.map((q) => q.id); }
let answered = 0;
for (const q of qs) { const r = await parent.rpc("submit_answer", { p_assessment: aid, p_question: q, p_answer: "1/2" }); if (!r.error) answered++; }
const res = await parent.rpc("finish_assessment", { p_assessment: aid });
const mat = must(await owner.rpc("material_add", { p_institution: inst, p_class: 7, p_topic: null, p_title: "Synthetic worksheet", p_body: "Synthetic body text" }), "material_add");
const files = [];
for (const [name, body] of [["sheet1.txt", "Synthetic file one\n"], ["sheet2.txt", "Synthetic file two, different\n"]]) {
  const reg = must(await owner.rpc("attachment_register", { p_kind: "material", p_parent: mat, p_name: name, p_mime: "text/plain", p_size: body.length }), "register file");
  must(await owner.storage.from("centre-files").upload(reg.path, new Blob([body], { type: "text/plain" })), "upload");
  files.push(reg.path);
}
console.log(JSON.stringify({ childId, inst, aid, answered, finish: res.error ? res.error.message : "ok", mat, files }));
