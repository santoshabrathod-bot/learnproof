import { PDFDocument } from "pdf-lib";

// Splits a long scanned PDF into small page ranges so each AI read stays quick.
export async function pdfPageCount(bytes: Uint8Array): Promise<number> {
  return (await PDFDocument.load(bytes, { ignoreEncryption: true })).getPageCount();
}

export async function pdfSlice(bytes: Uint8Array, from: number, to: number): Promise<Uint8Array> {
  const src = await PDFDocument.load(bytes, { ignoreEncryption: true });
  const out = await PDFDocument.create();
  const last = Math.min(to, src.getPageCount());
  const idx = Array.from({ length: Math.max(0, last - from + 1) }, (_, i) => from - 1 + i);
  for (const p of await out.copyPages(src, idx)) out.addPage(p);
  return out.save();
}
