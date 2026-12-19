import { readFileSync } from "node:fs";
import { join } from "node:path";

// #1407: the docs side menu covered the page text. The kit (public/assets/system.css) lays out every
// `main > section > .wrap` as a flex column (`main > :is(section, .section) > :is(.wrap, .container):not(.grid)`,
// specificity 0,3,1), which beat the plain `.docs-shell` rule (0,1,0) and so threw away its two-column grid.
// The menu then sat above the article in the flow, and its sticky offset made it ride over the text.
// The docs shell rules must therefore out-weigh the kit's.
const css = readFileSync(join(__dirname, "../app/globals.css"), "utf8").replace(/\/\*[\s\S]*?\*\//g, "");

function rules(selectorPattern: RegExp) {
  const out: string[] = [];
  for (const m of css.matchAll(/([^{}]+)\{([^{}]*)\}/g)) {
    if (selectorPattern.test(m[1].trim())) out.push(m[2]);
  }
  return out;
}

const SHELL = /^main\s*>\s*section\.docs-section\s*>\s*\.wrap\.docs-shell$/;

describe("the docs shell grid", () => {
  it("is declared with a selector that beats the kit's flex column on .wrap", () => {
    const body = rules(SHELL).join("\n");
    expect(body).toMatch(/display:\s*grid/);
  });

  it("puts the menu and the article in two columns from 1024 px", () => {
    const body = rules(SHELL).join("\n");
    expect(body).toMatch(/grid-template-columns:\s*240px minmax\(0,\s*1fr\)/);
  });

  it("does not leave a bare .docs-shell rule for the kit to override", () => {
    expect(rules(/^\.docs-shell$/)).toEqual([]);
  });

  it("keeps the sticky menu below the header, whatever its height (--nav includes the price banner)", () => {
    const body = rules(/^\.docs-nav-desktop$/).join("\n");
    expect(body).toMatch(/top:\s*calc\(var\(--nav\)/);
  });
});
