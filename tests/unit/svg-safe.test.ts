import { describe, expect, it } from "vitest";
import { cleanSvg, svgDataUrl } from "@/lib/svg-safe";

const GOOD = '<svg viewBox="0 0 200 100"><polygon points="10,90 90,90 50,10" fill="none" stroke="black" stroke-width="2"/><text x="40" y="95" font-size="12">A</text><line x1="0" y1="50" x2="200" y2="50" stroke-dasharray="4 2"/></svg>';

describe("cleanSvg", () => {
  it("keeps a plain geometry drawing", () => {
    const s = cleanSvg(GOOD)!;
    expect(s).toContain("<polygon");
    expect(s).toContain("<text");
    expect(s).toContain("A</text>");
    expect(s).toContain('xmlns="http://www.w3.org/2000/svg"');
  });
  it("drops scripts, handlers, images, links and styles", () => {
    const evil = '<svg viewBox="0 0 10 10" onload="alert(1)"><script>alert(1)</script><image href="http://x/y.png"/><a href="javascript:alert(1)"><circle cx="5" cy="5" r="3" onclick="x()" style="fill:red"/></a><foreignObject><div>hi</div></foreignObject><rect x="1" y="1" width="3" height="3" fill="url(#p)"/><circle cx="5" cy="5" r="2"/></svg>';
    const s = cleanSvg(evil)!;
    expect(s).not.toMatch(/script|onload|onclick|alert|href|javascript|style|foreignObject|url\(|<image|<div/i);
    expect(s).toContain("<circle");
  });
  it("escapes text content", () => {
    const s = cleanSvg('<svg viewBox="0 0 10 10"><text x="1" y="2">a &lt;b&gt; &amp; <b>c</b></text><circle cx="1" cy="1" r="1"/></svg>')!;
    expect(s).not.toContain("<b>");
  });
  it("rejects empty, non-svg and too-large input", () => {
    expect(cleanSvg("<div>hello</div>")).toBeNull();
    expect(cleanSvg('<svg viewBox="0 0 10 10"></svg>')).toBeNull();
    expect(cleanSvg('<svg viewBox="0 0 10 10">' + '<circle cx="1" cy="1" r="1"/>'.repeat(2000) + "</svg>")).toBeNull();
    expect(cleanSvg(GOOD.replace('viewBox="0 0 200 100"', ""))).toBeNull();
  });
  it("makes an img-safe data URL", () => {
    expect(svgDataUrl(cleanSvg(GOOD)!).startsWith("data:image/svg+xml;utf8,%3Csvg")).toBe(true);
  });
});

import { parseFigures } from "@/lib/figures";
import { qualityProblems } from "@/lib/draft-quality";

describe("parseFigures", () => {
  const svg = '<svg viewBox="0 0 240 160"><rect x="20" y="20" width="100" height="60" fill="none" stroke="black"/><text x="60" y="95">6 cm</text></svg>';
  it("maps page numbers and cleans drawings", () => {
    const f = parseFigures(JSON.stringify({ figures: [{ page: 2, label: "Fig. 12.9", caption: "A rectangle 6 cm long", svg }, { page: 1, label: "Bad", caption: "A broken drawing here", svg: "<div>x</div>" }] }), 5, 2);
    expect(f).toHaveLength(1);
    expect(f[0].page).toBe(6);
    expect(f[0].svg).toContain("<rect");
  });
  it("ignores garbage and duplicates", () => {
    expect(parseFigures("no json", 1, 2)).toEqual([]);
    const one = { page: 1, label: "Fig 1", caption: "A rectangle 6 cm long", svg };
    expect(parseFigures(JSON.stringify({ figures: [one, one] }), 1, 1)).toHaveLength(1);
  });
});

describe("items that point at a picture", () => {
  const item = (figure?: object) => ({ title: "Which rectangle matches this one", play: { problem: "Look at the figure and decide which rectangle is congruent to the first one.", ...(figure ? { figure } : {}) }, steps: [{ id: "a", text: "Which rectangle would cover the first one exactly?", marks: 2, answer: { type: "mcq", options: [{ id: "a", text: "The 6 cm by 3 cm one" }, { id: "b", text: "The 6 cm by 2 cm one" }], correct: "a" } }] });
  it("is rejected without the figure", () => expect(qualityProblems("mission_simulator", item()).join()).toMatch(/picture that is not attached/));
  it("is accepted with it", () => expect(qualityProblems("mission_simulator", item({ svg: "<svg/>", alt: "x" })).join()).not.toMatch(/picture/));
});
