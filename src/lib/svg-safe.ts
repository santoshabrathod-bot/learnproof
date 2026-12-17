// Cleans an SVG drawn by the AI before it is stored or shown. Only plain drawing shapes survive: no scripts, no links, no
// images, no styles, no event handlers, no external references. Anything unknown is dropped, not repaired.
// It is also always displayed through an <img> data URL, which cannot run scripts even if this cleaner had a gap.

const TAGS = new Set(["svg", "g", "line", "polyline", "polygon", "rect", "circle", "ellipse", "path", "text", "tspan"]);
const NUM = /^-?\d+(\.\d+)?$/;
const ATTRS: Record<string, (v: string) => boolean> = {
  viewBox: (v) => /^-?\d+(\.\d+)?( -?\d+(\.\d+)?){3}$/.test(v.trim().replace(/,/g, " ").replace(/\s+/g, " ")),
  x: (v) => NUM.test(v), y: (v) => NUM.test(v), x1: (v) => NUM.test(v), y1: (v) => NUM.test(v), x2: (v) => NUM.test(v), y2: (v) => NUM.test(v),
  cx: (v) => NUM.test(v), cy: (v) => NUM.test(v), r: (v) => NUM.test(v), rx: (v) => NUM.test(v), ry: (v) => NUM.test(v),
  width: (v) => /^\d+(\.\d+)?%?$/.test(v), height: (v) => /^\d+(\.\d+)?%?$/.test(v),
  points: (v) => /^[-\d.,\s]{1,1500}$/.test(v),
  d: (v) => /^[MmLlHhVvCcSsQqTtAaZz\d.,\s-]{1,3000}$/.test(v),
  fill: (v) => /^(none|#[0-9a-fA-F]{3,8}|[a-zA-Z]{3,20})$/.test(v), stroke: (v) => /^(none|#[0-9a-fA-F]{3,8}|[a-zA-Z]{3,20})$/.test(v),
  "stroke-width": (v) => NUM.test(v), "stroke-dasharray": (v) => /^[\d.,\s]{1,40}$/.test(v), "font-size": (v) => NUM.test(v),
  "text-anchor": (v) => /^(start|middle|end)$/.test(v), "font-weight": (v) => /^(normal|bold)$/.test(v),
  transform: (v) => /^(rotate\(-?\d+(\.\d+)?( -?\d+(\.\d+)?){0,2}\)|translate\(-?\d+(\.\d+)?[ ,]?-?\d*(\.\d+)?\))$/.test(v.trim()),
  opacity: (v) => /^(0|1|0?\.\d+)$/.test(v),
};
const esc = (s: string) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

// Returns a clean "<svg ...>...</svg>" string, or null if the drawing is unusable.
export function cleanSvg(raw: string, maxChars = 16000): string | null {
  if (typeof raw !== "string") return null;
  const src = raw.trim();
  if (src.length < 40 || src.length > maxChars * 2 || !/^<svg[\s>]/i.test(src)) return null;
  const out: string[] = [];
  const stack: string[] = [];
  let nodes = 0;
  let pos = 0;
  const re = /<(\/?)([a-zA-Z][a-zA-Z0-9]*)((?:\s+[a-zA-Z-:]+\s*=\s*(?:"[^"]*"|'[^']*'))*)\s*(\/?)>|<!--[\s\S]*?-->|<[^>]*>/g;
  let m: RegExpExecArray | null;
  let skipDepth = 0; // inside a dropped element
  while ((m = re.exec(src))) {
    const between = src.slice(pos, m.index);
    pos = re.lastIndex;
    if (between.trim() && stack.at(-1) && ["text", "tspan"].includes(stack.at(-1)!) && !skipDepth) out.push(esc(between.replace(/\s+/g, " ")));
    if (!m[2]) continue; // comment or junk tag: dropped
    const closing = m[1] === "/";
    const tag = m[2].toLowerCase();
    if (closing) {
      if (skipDepth > 0) { skipDepth--; continue; }
      if (stack.at(-1) === tag) { stack.pop(); out.push(`</${tag}>`); }
      continue;
    }
    if (skipDepth > 0 && !m[4]) { skipDepth++; continue; }
    if (skipDepth > 0) continue;
    if (!TAGS.has(tag) || (tag === "svg" && stack.length > 0)) { if (!m[4]) skipDepth++; continue; }
    if (++nodes > 400) return null;
    const attrs: string[] = [];
    for (const a of m[3].matchAll(/([a-zA-Z-:]+)\s*=\s*(?:"([^"]*)"|'([^']*)')/g)) {
      const name = a[1] === "viewbox" ? "viewBox" : a[1];
      const val = (a[2] ?? a[3] ?? "").trim();
      const ok = ATTRS[name];
      if (ok && ok(val)) attrs.push(`${name}="${val}"`);
    }
    if (tag === "svg") {
      if (!attrs.some((x) => x.startsWith("viewBox="))) return null;
      attrs.unshift('xmlns="http://www.w3.org/2000/svg"');
      for (let i = attrs.length - 1; i >= 0; i--) if (/^(width|height)=/.test(attrs[i])) attrs.splice(i, 1);
    }
    if (tag === "text" || tag === "tspan") { /* text keeps its words */ }
    if (m[4]) out.push(`<${tag}${attrs.length ? " " + attrs.join(" ") : ""}/>`);
    else { stack.push(tag); out.push(`<${tag}${attrs.length ? " " + attrs.join(" ") : ""}>`); }
  }
  while (stack.length) out.push(`</${stack.pop()}>`);
  const svg = out.join("");
  if (!svg.startsWith("<svg") || svg.length < 40 || svg.length > maxChars) return null;
  if (!/<(line|polyline|polygon|rect|circle|ellipse|path|text)\b/.test(svg)) return null;
  return svg;
}

export function svgDataUrl(svg: string): string {
  return "data:image/svg+xml;utf8," + encodeURIComponent(svg);
}
