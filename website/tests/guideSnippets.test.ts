import { readFileSync } from "node:fs";
import path from "node:path";
import { MIXER_GUIDES, titleOf } from "@/lib/mixerGuides";

// Search snippets (Eric, 2026-12-12): "not tested yet" stays on every guide's page, but not in its title or meta
// description, where the space goes to a fact from the research file instead. The six guides changed on 2026-12-12
// keep their titles and descriptions as they are (tests/guideTitles.test.ts pins their titles).
const DEC_12 = new Set(["wing", "m32", "yamaha-dm3", "ui24r", "zoom-l12", "signature-mtk"]);
const ROOT = path.resolve(__dirname, "..");

describe.each(MIXER_GUIDES.filter((g) => !DEC_12.has(g.slug)))("the $slug guide's search snippet", (g) => {
  it("has no 'not tested' in its title or description", () => {
    expect(g.description).not.toMatch(/not tested/i);
    expect(titleOf(g)).not.toMatch(/not tested/i);
  });

  it("keeps a description of 155 characters or fewer", () => {
    expect(g.description.length).toBeLessThanOrEqual(155);
  });
});

describe("the untested notes stay on the pages", () => {
  it.each(["qu", "mackie-dl32r", "mackie-dl32s", "presonus-studiolive-iii", "ah-sq", "yamaha-tf"])(
    "the %s guide still says what is not tested, in its body and its hub pick text",
    (slug) => {
      const g = MIXER_GUIDES.find((x) => x.slug === slug)!;
      const mdx = readFileSync(path.join(ROOT, "app", "guides", "record", slug, "content.mdx"), "utf8");
      expect(mdx).toMatch(/not tested|haven't tested/i);
      expect(g.pick).toMatch(/not tested/i);
    },
  );
});
