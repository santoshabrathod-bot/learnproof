// Re-uploads backed-up Storage files to the same paths (rows were restored by data.sql; files were not).

import { readFileSync, readdirSync, statSync } from "node:fs";
import { join, relative } from "node:path";

import { createClient } from "@supabase/supabase-js";
const [root, bucket] = [process.argv[2], process.argv[3]];
const c = createClient(process.env.API_URL, process.env.SERVICE_KEY, { auth: { persistSession: false } });
const walk = (d) => readdirSync(d).flatMap((f) => { const p = join(d, f); return statSync(p).isDirectory() ? walk(p) : [p]; });
let n = 0;
for (const f of walk(join(root, bucket))) {
  const key = relative(join(root, bucket), f);
  const { error } = await c.storage.from(bucket).upload(key, readFileSync(f), { upsert: true });
  if (error) { console.error("FAIL", key, error.message); process.exitCode = 1; } else n++;
}
console.log(`uploaded ${n} files`);
