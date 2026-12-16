"use client";

import { useRef, useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { registerAttachment, removeAttachment } from "@/app/actions/attachments";
import { ATTACH_ACCEPT, ATTACH_MAX_BYTES, ATTACH_TYPES, type AttachedFile } from "@/lib/attachments";

const mb = (n: number) => (n >= 1048576 ? `${(n / 1048576).toFixed(1)} MB` : `${Math.max(1, Math.round(n / 1024))} KB`);

async function uploadOne(kind: "material" | "paper", parent: string, file: File): Promise<string | null> {
  if (!ATTACH_TYPES.includes(file.type)) return `${file.name}: use a PDF, Word (.docx), text, PNG or JPG file.`;
  if (file.size > ATTACH_MAX_BYTES) return `${file.name}: files can be up to 10 MB.`;
  const reg = await registerAttachment(kind, parent, file.name, file.type, file.size);
  if (!reg.ok) return `${file.name}: ${reg.error}`;
  const { error } = await createClient().storage.from("centre-files").upload(reg.path, file, { contentType: file.type, upsert: false });
  if (error) {
    await removeAttachment(reg.id, reg.path, "/c");
    return `${file.name}: the upload did not finish. Please try again.`;
  }
  return null;
}

// A create form with a file chooser: saves the material or paper first, then uploads the chosen files to it.
export function CreateWithFiles({ kind, action, children, buttonLabel }: {
  kind: "material" | "paper";
  action: (fd: FormData) => Promise<{ id: string | null }>;
  children: React.ReactNode;
  buttonLabel: string;
}) {
  const router = useRouter();
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState<string | null>(null);
  async function submit(e: React.FormEvent<HTMLFormElement>) {
    e.preventDefault();
    const form = e.currentTarget;
    const fd = new FormData(form);
    const files = (fd.getAll("files") as File[]).filter((f) => f.size > 0);
    fd.delete("files");
    if (kind === "material" && files.length === 0 && String(fd.get("body") ?? "").trim().length < 20) {
      return setMsg("Add some notes text, or attach a file.");
    }
    setBusy(true);
    setMsg(null);
    const { id } = await action(fd);
    if (!id) { setBusy(false); return setMsg("Could not save. Check the details and try again."); }
    const problems: string[] = [];
    for (const f of files) { const err = await uploadOne(kind, id, f); if (err) problems.push(err); }
    setBusy(false);
    form.reset();
    setMsg(problems.length ? `Saved. Some files were not attached: ${problems.join(" ")}` : files.length ? `Saved with ${files.length} file${files.length === 1 ? "" : "s"}.` : "Saved.");
    router.refresh();
  }
  return (
    <form onSubmit={submit} className="flex flex-col gap-2 text-sm">
      {children}
      <label className="text-xs font-semibold">Attach files (syllabus, papers, notes)
        <input name="files" type="file" multiple accept={ATTACH_ACCEPT} className="mt-1 block w-full text-xs" />
      </label>
      <p className="text-xs text-muted">PDF, Word, text, PNG or JPG, up to 10 MB each, up to 10 files.</p>
      <button type="submit" disabled={busy} className="inline-flex min-h-11 items-center justify-center rounded-lg bg-accent px-4 py-2 text-sm font-semibold text-white hover:bg-indigo-800 disabled:opacity-60">{busy ? "Saving…" : buttonLabel}</button>
      {msg ? <p role="status" className="text-xs">{msg}</p> : null}
    </form>
  );
}

export function AttachmentPicker({ kind, parent }: { kind: "material" | "paper"; parent: string }) {
  const router = useRouter();
  const input = useRef<HTMLInputElement>(null);
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState<string | null>(null);

  async function pick(file: File | undefined) {
    if (!file) return;
    setMsg(null);
    if (!ATTACH_TYPES.includes(file.type)) return setMsg("Use a PDF, Word (.docx), text, PNG or JPG file.");
    if (file.size > ATTACH_MAX_BYTES) return setMsg("Files can be up to 10 MB.");
    setBusy(true);
    const reg = await registerAttachment(kind, parent, file.name, file.type, file.size);
    if (!reg.ok) { setBusy(false); return setMsg(reg.error); }
    const supabase = createClient();
    const { error } = await supabase.storage.from("centre-files").upload(reg.path, file, { contentType: file.type, upsert: false });
    if (error) {
      await removeAttachment(reg.id, reg.path, "/c");
      setBusy(false);
      return setMsg("The upload did not finish. Please try again.");
    }
    setBusy(false);
    if (input.current) input.current.value = "";
    router.refresh();
  }

  return (
    <div className="mt-1 text-xs">
      <label className="inline-flex min-h-9 cursor-pointer items-center rounded-lg border border-line bg-white px-3 py-1 font-semibold hover:bg-slate-50">
        {busy ? "Uploading…" : "Attach a file"}
        <input ref={input} type="file" accept={ATTACH_ACCEPT} disabled={busy} className="sr-only" onChange={(e) => pick(e.target.files?.[0])} />
      </label>
      <span className="ml-2 text-muted">PDF, Word, text, PNG or JPG, up to 10 MB</span>
      {msg ? <p role="alert" className="mt-1 text-red-700">{msg}</p> : null}
    </div>
  );
}

export function AttachmentList({ files, revalidate }: { files: AttachedFile[]; revalidate: string }) {
  const router = useRouter();
  if (files.length === 0) return null;
  return (
    <ul className="mt-1 space-y-1 text-xs">
      {files.map((f) => (
        <li key={f.id} className="flex flex-wrap items-center gap-2">
          {f.url ? <a href={f.url} target="_blank" rel="noopener noreferrer" className="text-accent underline">{f.name}</a> : <span>{f.name}</span>}
          <span className="text-muted">{mb(f.size)}</span>
          {f.can_remove ? (
            <button type="button" className="text-red-700 underline" onClick={async () => { await removeAttachment(f.id, f.path, revalidate); router.refresh(); }}>Remove</button>
          ) : null}
        </li>
      ))}
    </ul>
  );
}
