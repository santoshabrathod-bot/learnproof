"use client";

import { useRef, useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { extractAttachmentText, getAttachmentText, readScanChunk, registerAttachment, removeAttachment, saveAttachmentText } from "@/app/actions/attachments";
import { ATTACH_ACCEPT, ATTACH_MAX_BYTES, ATTACH_TYPES, SCAN_MAX_PAGES, SCAN_PAGES_PER_CALL, type AttachedFile } from "@/lib/attachments";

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
  if (kind !== "material") return null;
  const read = await extractAttachmentText(reg.id, reg.path, file.type);
  return read.ok ? null : `${file.name} is attached. ${read.note}`;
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
    setMsg(problems.length ? `Saved. ${problems.join(" ")}` : files.length ? `Saved with ${files.length} file${files.length === 1 ? "" : "s"}.` : "Saved.");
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
    setBusy(true);
    const problem = await uploadOne(kind, parent, file);
    setBusy(false);
    if (input.current) input.current.value = "";
    if (problem) setMsg(problem);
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

// Reads a scanned PDF or photo with AI, page group by page group, then shows the text for the owner to correct and save.
function TextReader({ file, aiOn }: { file: AttachedFile; aiOn: boolean }) {
  const router = useRouter();
  const [busy, setBusy] = useState(false);
  const [text, setText] = useState<string | null>(null);
  const [msg, setMsg] = useState<string | null>(null);
  const canRead = file.mime === "application/pdf" || file.mime.startsWith("image/");

  async function open() {
    setText(await getAttachmentText(file.id));
  }
  async function read() {
    setBusy(true);
    setMsg("Starting…");
    let all = "";
    let from = 1;
    let pages = 0;
    try {
      for (;;) {
        setMsg(pages ? `Reading pages ${from} to ${Math.min(from + SCAN_PAGES_PER_CALL - 1, pages, SCAN_MAX_PAGES)} of ${pages}…` : "Reading the first pages…");
        const r = await readScanChunk(file.id, from);
        if (!r.ok) {
          if (all) setText(all);
          setMsg(`${r.message ?? "Could not read the file."}${all ? " The pages read so far are below; you can save them." : ""}`);
          break;
        }
        all += (all ? "\n\n" : "") + r.text.trim();
        pages = r.pages;
        from += SCAN_PAGES_PER_CALL;
        if (from > Math.min(pages, SCAN_MAX_PAGES)) {
          setText(all);
          setMsg(`Read ${Math.min(pages, SCAN_MAX_PAGES)} of ${pages} page${pages === 1 ? "" : "s"}. Check the text below, correct anything wrong, then save.${pages > SCAN_MAX_PAGES ? ` Only the first ${SCAN_MAX_PAGES} pages are read at a time.` : ""}`);
          break;
        }
      }
    } catch {
      if (all) setText(all);
      setMsg(`The server stopped before it finished (a slow reply).${all ? " The pages read so far are below; you can save them, then press Read again for the rest." : " Please press Read again."}`);
    }
    setBusy(false);
  }
  async function save() {
    setBusy(true);
    const ok = await saveAttachmentText(file.id, text ?? "");
    setBusy(false);
    setMsg(ok ? "Saved. This text is what AI drafts will use." : "Could not save.");
    if (ok) router.refresh();
  }
  return (
    <div className="mt-1 w-full">
      <div className="flex flex-wrap items-center gap-2">
        {canRead && aiOn ? <button type="button" disabled={busy} onClick={read} className="text-accent underline">{file.text_chars > 0 ? "Read again with AI" : "Read this scan with AI"}</button> : null}
        {canRead && !aiOn ? <span className="text-muted">Switch outside AI on (Centre page) to read scans.</span> : null}
        {file.text_chars > 0 && text === null ? <button type="button" onClick={open} className="text-accent underline">Check the text ({Math.round(file.text_chars / 100) / 10}k characters)</button> : null}
        {file.text_chars === 0 && canRead ? <span className="text-muted">No text read yet</span> : null}
      </div>
      {text !== null ? (
        <div className="mt-1">
          <textarea value={text} onChange={(e) => setText(e.target.value)} rows={10} aria-label={`Text of ${file.name}`} className="w-full rounded-lg border border-line px-2 py-1 text-xs" />
          <button type="button" disabled={busy} onClick={save} className="mt-1 inline-flex min-h-9 items-center rounded-lg bg-accent px-3 py-1 font-semibold text-white disabled:opacity-60">Save text</button>
        </div>
      ) : null}
      {msg ? <p role="status" className="mt-1 text-muted">{msg}</p> : null}
    </div>
  );
}

export function AttachmentList({ files, revalidate, reader, aiOn }: { files: AttachedFile[]; revalidate: string; reader?: boolean; aiOn?: boolean }) {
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
          {reader && f.can_remove ? <TextReader file={f} aiOn={Boolean(aiOn)} /> : null}
        </li>
      ))}
    </ul>
  );
}
