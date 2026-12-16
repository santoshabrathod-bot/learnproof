"use client";

import { useRef, useState } from "react";
import { useRouter } from "next/navigation";
import { createClient } from "@/lib/supabase/client";
import { registerAttachment, removeAttachment } from "@/app/actions/attachments";
import { ATTACH_ACCEPT, ATTACH_MAX_BYTES, ATTACH_TYPES, type AttachedFile } from "@/lib/attachments";

const mb = (n: number) => (n >= 1048576 ? `${(n / 1048576).toFixed(1)} MB` : `${Math.max(1, Math.round(n / 1024))} KB`);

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
