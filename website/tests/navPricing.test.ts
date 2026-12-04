import { readFileSync } from "node:fs";
import path from "node:path";
import { DOCS } from "@/lib/docs";
import { NAV } from "@/lib/site";

// Website review item 9: Compare and Support in the header where there is room (1024px and up), the five anchors
// everywhere else (the footer has the rest), and "Pricing" named the same in the nav and where it leads.

const read = (...p: string[]) => readFileSync(path.resolve(__dirname, "..", ...p), "utf8");

describe("header nav", () => {
  it("is six plain words, two of which open a panel (the kit's nav-mega)", () => {
    expect(NAV.map((n) => n.label)).toEqual(["Features", "Guides", "Pricing", "Docs", "Compare", "Support"]);
    expect(NAV.filter((n) => n.menu).map((n) => n.label)).toEqual(["Features", "Guides"]);
    const header = read("components", "Header.tsx");
    expect(header).toMatch(/className="nav__menu"/);
    expect(header).toMatch(/className="nav__toggle"/);
  });

  it("the header's one button gets the app, tagged site-nav", () => {
    const header = read("components", "Header.tsx");
    expect(header).toMatch(/appStoreLink\("site-nav"\)/);
    expect(header).toMatch(/btn btn--primary/);
  });

  it("the footer reaches Compare and Support too", () => {
    const footer = read("components", "Footer.tsx");
    expect(footer).toMatch(/\/compare/);
    expect(footer).toMatch(/\/support/);
  });
});

describe("Pricing is named Pricing", () => {
  it("the docs list, the docs page and its metadata title say Pricing", () => {
    expect(DOCS.find((d) => d.slug === "pricing")?.title).toBe("Pricing");
    const page = read("app", "docs", "pricing", "page.mdx");
    expect(page).toMatch(/title: "Pricing: Free, 14-day Trial and Pro - ShowRecorder"/);
    expect(page).toMatch(/^# Pricing$/m);
  });

  it("the home section heading and the links to the docs page say Pricing", () => {
    expect(read("app", "page.tsx")).toMatch(/<h2 id="pricing-title">Pricing/);
    expect(read("app", "features", "page.tsx")).toMatch(/<a href="\/docs\/pricing">Pricing<\/a>/);
    expect(read("app", "docs", "page.mdx")).toMatch(/\[Pricing\]\(\/docs\/pricing\)/);
    expect(read("app", "docs", "troubleshooting", "page.mdx")).toMatch(/\[Pricing\]\(\/docs\/pricing\)/);
  });
});
