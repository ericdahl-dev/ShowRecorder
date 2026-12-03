import { AS_OF, COMPARE_FAQS, PRODUCTS, ROWS } from "@/lib/compare";
import { llmsFullTxt, llmsTxt } from "@/lib/llms";
import { X32_FAQS, XR18_FAQS } from "@/lib/mixerFaqs";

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
    for (const p of PRODUCTS.filter((p) => p.id !== "showrecorder")) expect(line).toContain(p.name);
    expect(line).toContain(AS_OF);
  });
});

describe("llms-full.txt carries the mixer pages' questions", () => {
  it("has every XR18 and MR18 page question and answer, with the page's address", () => {
    const s = section("XR18 and MR18: questions and answers");
    expect(s).toContain("URL: https://showrecorder.app/mixers/xr18");
    for (const f of XR18_FAQS) {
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
