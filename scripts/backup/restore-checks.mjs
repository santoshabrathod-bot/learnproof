// Recovery checks for a REAL backup restored into a LOCAL throwaway Supabase stack. Never run against a hosted project.
//
// Real users' passwords are never needed: the e2e-*@learnproof.test accounts (known test password) prove that
// password hashes survived, and real accounts are signed in on the local copy with a one-time admin link,
// which changes nothing about their password. Output shows only PASS/FAIL and counts, never names or emails.
//
// Env: API_URL, ANON_KEY, SERVICE_KEY (local stack keys), STORAGE_DIR (backup's storage folder),
//      FINGERPRINT (backup's fingerprint-before.json). Exits 1 if any check fails.

import { createHash } from "node:crypto";
import { readFileSync, readdirSync, statSync, existsSync } from "node:fs";
import { join, relative, sep } from "node:path";

import { createClient } from "@supabase/supabase-js";

const { API_URL, ANON_KEY, SERVICE_KEY, STORAGE_DIR, FINGERPRINT } = process.env;
if (!API_URL || !ANON_KEY || !SERVICE_KEY) throw new Error("set API_URL, ANON_KEY and SERVICE_KEY");
if (!/^https?:\/\/(127\.0\.0\.1|localhost)(:\d+)?$/.test(API_URL)) throw new Error("API_URL must be a local stack");

const TEST_PW = "LearnProof-Test-1!";
const BUCKET = "centre-files";
const results = [];
const check = (name, ok, detail = "") => results.push({ name, ok: !!ok, detail });
const info = (name, detail) => results.push({ name, ok: true, info: true, detail });
const client = () => createClient(API_URL, ANON_KEY, { auth: { persistSession: false, autoRefreshToken: false } });
const admin = createClient(API_URL, SERVICE_KEY, { auth: { persistSession: false, autoRefreshToken: false } });
const expected = FINGERPRINT ? JSON.parse(readFileSync(FINGERPRINT, "utf8").replace(/^\uFEFF/, "")).row_counts : null;

async function withPassword(email, password = TEST_PW) {
  const c = client();
  const { error } = await c.auth.signInWithPassword({ email, password });
  return { c, error };
}
// One-time sign-in link made by the local admin key: proves the restored account works without its password.
async function withAdminLink(userId) {
  const { data: u, error: ue } = await admin.auth.admin.getUserById(userId);
  if (ue || !u?.user?.email) return { c: null, error: ue ?? new Error("account has no email") };
  const { data: link, error: le } = await admin.auth.admin.generateLink({ type: "magiclink", email: u.user.email });
  if (le) return { c: null, error: le };
  const c = client();
  const { error } = await c.auth.verifyOtp({ token_hash: link.properties.hashed_token, type: "magiclink" });
  return { c, error };
}
const count = async (table) => (await admin.from(table).select("*", { count: "exact", head: true })).count ?? -1;

// 1-3. Restored password hashes still work, and wrong passwords are still refused.
const tp = await withPassword("e2e-parent@learnproof.test");
check("test parent signs in with its restored password", !tp.error, tp.error?.message);
const bad = await withPassword("e2e-parent@learnproof.test", "wrong-password");
check("wrong password is still refused", !!bad.error);
const other = await withPassword("e2e-other-parent@learnproof.test");
check("second test parent signs in with its restored password", !other.error, other.error?.message);

// 4-6. Data is all there.
const nStudents = await count("students"), nLinks = await count("student_parent_links"), nUsers = (await admin.auth.admin.listUsers({ perPage: 1000 })).data?.users?.length ?? -1;
check("every student record restored", expected ? nStudents === expected["public.students"] : nStudents > 0, `${nStudents} restored, ${expected?.["public.students"] ?? "?"} in backup`);
check("every parent-child link restored", expected ? nLinks === expected["public.student_parent_links"] : nLinks >= 0, `${nLinks} restored, ${expected?.["public.student_parent_links"] ?? "?"} in backup`);
check("every sign-in account restored", expected ? nUsers === expected["auth.users"] : nUsers > 0, `${nUsers} restored, ${expected?.["auth.users"] ?? "?"} in backup`);

// 7-11. Privacy rules: a parent sees exactly their own children, nobody else sees them.
const { data: links } = await admin.from("student_parent_links").select("student_id, parents!inner(profile_id)");
const byParent = new Map();
for (const l of links ?? []) byParent.set(l.parents.profile_id, [...(byParent.get(l.parents.profile_id) ?? []), l.student_id]);
const [parentId, ownKids] = [...byParent.entries()][0] ?? [];
let rp = { c: null, error: new Error("no parent with children in this backup") };
if (parentId) rp = await withAdminLink(parentId);
check("a restored parent account signs in (one-time admin link, password untouched)", !rp.error, rp.error?.message);
const { data: seen } = rp.c ? await rp.c.from("students").select("id") : { data: null };
const seenIds = new Set((seen ?? []).map((s) => s.id));
check("that parent sees exactly their own children", rp.c && ownKids.every((k) => seenIds.has(k)) && seenIds.size === new Set(ownKids).size, `${seenIds.size} visible, ${ownKids?.length ?? 0} linked`);
const unrelated = byParent.has((await other.c.auth.getUser()).data.user?.id) ? tp : other;
const { data: leak } = await unrelated.c.from("students").select("id").in("id", ownKids ?? []);
check("an unrelated parent sees none of those children", (leak ?? []).length === 0, `${(leak ?? []).length} visible`);
const { data: anonKids } = await client().from("students").select("id");
check("a signed-out visitor sees no students", (anonKids ?? []).length === 0, `${(anonKids ?? []).length} visible`);
const anonRpc = await client().rpc("create_child", { p_full_name: "x", p_class_level: 7, p_date_of_birth: "2014-01-01", p_relationship: "mother", p_policy_version: "2026-12-v1" });
check("a signed-out visitor cannot add a child", !!anonRpc.error, anonRpc.error?.message);

// 12. App functions run for the right person.
const summ = rp.c ? await rp.c.rpc("rw_summary", { p_student: ownKids[0] }) : { error: new Error("no parent") };
check("that parent can open their child's summary (app function)", !summ.error, summ.error?.message);
if (ownKids?.length) {
  const cs = await client().rpc("consent_state", { p_student: ownKids[0], p_purpose: "ai_evaluation" });
  info("consent_state when signed out (open before P0-04, should be denied after)", cs.error ? `denied: ${cs.error.message}` : "callable");
}

// 13-14. Centre owner account and its materials.
const { data: owners } = await admin.from("institution_members").select("profile_id, institution_id").eq("role", "owner").limit(1);
const owner = owners?.[0];
let ro = { c: null, error: new Error("no centre owner in this backup") };
if (owner) ro = await withAdminLink(owner.profile_id);
check("a restored centre owner account signs in (one-time admin link)", !ro.error, ro.error?.message);
const mats = ro.c ? await ro.c.rpc("materials_for_centre", { p_institution: owner.institution_id }) : { error: new Error("no owner") };
check("the owner can list their centre's study materials", !mats.error && Array.isArray(mats.data), mats.error?.message ?? `${mats.data?.length ?? 0} material(s)`);

// 15+. Every backed-up file is back, byte for byte, and protected.
const root = STORAGE_DIR ? join(STORAGE_DIR, BUCKET) : null;
const walk = (d) => readdirSync(d).flatMap((f) => { const q = join(d, f); return statSync(q).isDirectory() ? walk(q) : [q]; });
const files = root && existsSync(root) ? walk(root) : [];
check("storage files found in the backup folder", files.length === (expected?.["storage.objects"] ?? files.length) && (files.length > 0 || expected?.["storage.objects"] === 0), `${files.length} in folder, ${expected?.["storage.objects"] ?? "?"} in backup`);
const reader = ro.c ?? admin;
let i = 0;
for (const file of files) {
  i += 1;
  const path = relative(root, file).split(sep).join("/");
  const want = createHash("md5").update(readFileSync(file)).digest("hex");
  const { data, error } = await reader.storage.from(BUCKET).download(path);
  const got = data ? createHash("md5").update(Buffer.from(await data.arrayBuffer())).digest("hex") : "";
  check(`file ${i}: owner downloads it and the checksum matches`, !error && got === want, error?.message ?? `md5 ${got.slice(0, 8)}...`);
  check(`file ${i}: a signed-out visitor cannot download it`, !!(await client().storage.from(BUCKET).download(path)).error);
  check(`file ${i}: an unrelated parent cannot download it`, !!(await unrelated.c.storage.from(BUCKET).download(path)).error);
}

const lines = results.map((r) => `${r.info ? "INFO" : r.ok ? "PASS" : "FAIL"}  ${r.name}${r.detail ? "  (" + r.detail + ")" : ""}`);
const real = results.filter((r) => !r.info), failed = real.filter((r) => !r.ok).length;
console.log(lines.join("\n"));
console.log(`passed ${real.length - failed} of ${real.length}`);
if (failed) process.exitCode = 1;
