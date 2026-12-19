// Rehearsal only: run against a LOCAL restored Supabase stack seeded with synthetic test users, never a real project.
// Functional checks on a restored stack: sign-in with restored passwords, access rules, functions, storage files.

import { createHash } from "node:crypto";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join, relative } from "node:path";

import { createClient } from "@supabase/supabase-js";
const URL_ = process.env.API_URL, ANON = process.env.ANON_KEY, PW = "LearnProof-Test-1!";
const results = [];
const check = (name, ok, detail = "") => { results.push({ name, ok, detail }); };
const client = () => createClient(URL_, ANON, { auth: { persistSession: false } });
async function as(email) { const c = client(); const r = await c.auth.signInWithPassword({ email, password: PW }); return { c, error: r.error }; }
const p = await as("e2e-parent@learnproof.test"); check("parent signs in with restored password", !p.error, p.error?.message);
const bad = await client().auth.signInWithPassword({ email: "e2e-parent@learnproof.test", password: "wrong-password" }); check("wrong password still rejected", !!bad.error);
const { data: kids } = await p.c.from("students").select("id, full_name");
check("parent sees own children (RLS)", (kids ?? []).length >= 1, JSON.stringify((kids ?? []).map((k) => k.full_name)));
const childId = kids?.[0]?.id;
const op = await as("e2e-other-parent@learnproof.test"); check("second parent signs in", !op.error);
const { data: other } = await op.c.from("students").select("id").eq("id", childId); check("other parent cannot see the child", (other ?? []).length === 0);
const { data: anonKids } = await client().from("students").select("id"); check("signed-out caller sees no students", (anonKids ?? []).length === 0);
const anonRpc = await client().rpc("create_child", { p_full_name: "x", p_class_level: 7, p_date_of_birth: "2014-01-01", p_relationship: "mother", p_policy_version: "2026-12-v1" });
check("signed-out caller cannot run create_child", !!anonRpc.error, anonRpc.error?.message);
const cs = await client().rpc("consent_state", { p_student: childId, p_purpose: "ai_evaluation" });
results.push({ name: "info: consent_state when signed out (open before P0-04, denied after)", ok: true, detail: cs.error ? cs.error.message : `callable, returned ${JSON.stringify(cs.data)}` });
const summ = await p.c.rpc("rw_summary", { p_student: childId }); check("parent can run an app function (rw_summary)", !summ.error, summ.error?.message);
const o = await as("e2e-owner@learnproof.test"); check("centre owner signs in", !o.error);
const { data: mats } = await o.c.rpc("materials_for_centre", { p_institution: (await o.c.from("institutions").select("id").limit(1).single()).data?.id });
check("owner can list centre materials", Array.isArray(mats) && mats.length >= 1, `${mats?.length ?? 0} material(s)`);
// Every file in the backed-up storage folder must download through the policy with the same checksum.
const dir = process.env.STORAGE_DIR, bucket = "centre-files";
const walk = (d) => readdirSync(d).flatMap((f) => { const q = join(d, f); return statSync(q).isDirectory() ? walk(q) : [q]; });
for (const file of dir ? walk(join(dir, bucket)) : []) {
  const path = relative(join(dir, bucket), file);
  const want = createHash("md5").update(readFileSync(file)).digest("hex");
  const { data, error } = await o.c.storage.from(bucket).download(path);
  const got = data ? createHash("md5").update(Buffer.from(await data.arrayBuffer())).digest("hex") : "";
  check(`owner downloads ${path} through storage policy, checksum matches`, !error && got === want, error?.message ?? got);
  check(`signed-out caller cannot download ${path}`, !!(await client().storage.from(bucket).download(path)).error);
  check(`unrelated parent cannot download ${path}`, !!(await op.c.storage.from(bucket).download(path)).error);
}
console.log(results.map((r) => `${r.ok ? "PASS" : "FAIL"}  ${r.name}${r.detail ? "  (" + r.detail + ")" : ""}`).join("\n"));
const failed = results.filter((r) => !r.ok).length;
console.log(`passed ${results.length - failed} of ${results.length}`);
if (failed) process.exitCode = 1;
