import { extractText, getDocumentProxy } from "unpdf";

// Reads the words out of a PDF on the server. A scanned PDF has none and gives an empty string.
export async function extractPdfText(bytes: Uint8Array): Promise<string> {
  const pdf = await getDocumentProxy(bytes);
  const { text } = await extractText(pdf, { mergePages: true });
  return text;
}
