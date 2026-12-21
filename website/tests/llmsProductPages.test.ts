import { AS_OF, COMPARE_FAQS, PRODUCTS, ROWS } from "@/lib/compare";
import { llmsFullTxt, llmsTxt } from "@/lib/llms";
import { MR18_FAQS, X32_FAQS, XR18_FAQS } from "@/lib/mixerFaqs";

// The questions people ask an AI assistant about the app itself ("can I record an X32 to an iPad?", "which app
// should I use?") are answered on the two mixer pages and the comparison page. llms.txt must list the comparison
// page, and llms-full.txt must carry those pages' questions and the comparison, word for word from the same lists
// the pages render, so the AI files can't say anything the pages don't.

const short = llmsTxt();
const full = llmsFullTxt();
// One "## <title>" section of llms-full.txt, up to the next "## " heading.
const section = (title: string) => {
  const start = full.indexOf(`## ${title}\n`);
  if (start < 0) return "";
  const rest = full.slice(start + 3);
  const next = rest.search(/^## /m);
  return next < 0 ? rest : rest.slice(0, next);
};

describe("llms.txt lists the comparison page", () => {
  it("links /compare with the products it compares", () => {
    const line = short.split("\n").find((l) => l.includes("](https://showrecorder.app/compare)")) ?? "";
    expect(line).not.toBe("");
    for (const p of PRODUCTS.filter((p) => p.id !== "showrecorder")) expect(line.toLowerCase()).toContain(p.name.toLowerCase());
    expect(line).not.toMatch(/, A laptop/);
    expect(line).toContain(AS_OF);
  });
});

describe("llms-full.txt carries the mixer pages' questions", () => {
  it("has every XR18 page question and answer, with the page's address", () => {
    const s = section("XR18: questions and answers");
    expect(s).toContain("URL: https://showrecorder.app/mixers/xr18");
    for (const f of XR18_FAQS) {
      expect(s).toContain(`### ${f.q}`);
      expect(s).toContain(f.a);
    }
  });

  it("has every MR18 page question and answer, with the page's address", () => {
    const s = section("MR18: questions and answers");
    expect(s).toContain("URL: https://showrecorder.app/mixers/mr18");
    for (const f of MR18_FAQS) {
      expect(s).toContain(`### ${f.q}`);
      expect(s).toContain(f.a);
    }
  });

  it("has every X32 and M32 page question and answer, with the page's address", () => {
    const s = section("X32 and M32: questions and answers");
    expect(s).toContain("URL: https://showrecorder.app/mixers/x32");
    for (const f of X32_FAQS) {
      expect(s).toContain(`### ${f.q}`);
      expect(s).toContain(f.a);
    }
  });
});

describe("llms-full.txt carries the comparison", () => {
  const s = section("ShowRecorder compared with the other ways to record a mixer");

  it("gives the page's address, its date and its caveat", () => {
    expect(s).toContain("URL: https://showrecorder.app/compare");
    expect(s).toContain(`as of ${AS_OF}`);
    expect(s).toMatch(/could not find it on the page we read, not that the product lacks it/);
  });

  it("has every row and cell of the table, and when to pick each product", () => {
    for (const row of ROWS) {
      expect(s).toContain(`| ${row.label} |`);
      for (const p of PRODUCTS) expect(s).toContain(row.cells[p.id].replace(/\|/g, "/"));
    }
    for (const p of PRODUCTS) expect(s).toContain(p.pickIt);
  });

  it("has the page's questions and answers", () => {
    for (const f of COMPARE_FAQS) {
      expect(s).toContain(`### ${f.q}`);
      expect(s).toContain(f.a);
    }
  });
});

describe("llms.txt names SoundcheckPlayer", () => {
  const line = short.split("\n").find((l) => l.includes("soundcheckplayer.app")) ?? "";

  it("links it with source tags, as in testing, and says which app records and which plays", () => {
    expect(line).toContain("](https://soundcheckplayer.app/?utm_source=showrecorder&utm_campaign=llms): ");
    expect(line).toMatch(/in testing/);
    expect(line).toMatch(/ShowRecorder records; SoundcheckPlayer plays\./);
  });

  it("states no price and no App Store, and uses virtual soundcheck only as a description", () => {
    expect(line).not.toMatch(/\$\d|price|free|App Store/i);
    expect(line).not.toMatch(/Virtual Soundcheck/);
  });

  // soundcheckplayer.app/virtual-soundcheck is that site's step-by-step guide for any mixer that takes a multitrack back
  // over USB (Eric, 2026-12-05: link it from llms.txt too, next to the app's line).
  it("links SoundcheckPlayer's virtual soundcheck guide, tagged, on the line after the app's", () => {
    const lines = short.split("\n");
    const guide = "https://soundcheckplayer.app/virtual-soundcheck?utm_source=showrecorder&utm_campaign=llms";
    const at = lines.indexOf(line);
    expect(lines[at + 1]).toMatch(new RegExp(`^- \\[[^\\]]+\\]\\(${guide.replace(/[.?]/g, "\\$&")}\\): `));
    expect(lines[at + 1]).toMatch(/for any mixer that takes a multitrack back over USB\.$/);
    expect(lines[at + 1]).not.toMatch(/\$\d|price|free|App Store|Virtual Soundcheck|Mixer/);
    expect(full).toContain(`](${guide})`);
  });

  it("has no untagged link to soundcheckplayer.app in either file", () => {
    for (const body of [short, full]) {
      for (const m of body.matchAll(/https:\/\/soundcheckplayer\.app[^\s)]*/g)) expect(m[0]).toMatch(/\?utm_source=showrecorder&utm_campaign=[a-z0-9-]+$/);
    }
  });
});
