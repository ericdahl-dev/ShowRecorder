import { readFileSync } from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { PAGE_DATES } from "@/lib/pageDates";
import { datesToWrite, guideSlice, guidesTouched, lastSliceDay, parseDates, renderDates, routesTouched, sliceFor, sourcesByRoute, staleRoutes } from "../scripts/pageDatesLib.mjs";

// lib/pageDates.ts is written by scripts/page-dates.mjs and committed. It went stale once (four page changes merged
// without it), so `page-dates.mjs --check` now fails a pull request that edits a page and leaves its date behind.

const ROOT = path.resolve(__dirname, "..");
const SOURCES = sourcesByRoute(ROOT);

describe("the committed page dates", () => {
  // Needs no git history, so it also holds on main and in the Docker build.
  it("list exactly the site's pages", () => {
    expect(Object.keys(PAGE_DATES).sort()).toEqual(Object.keys(SOURCES).sort());
  });

  it("are days", () => {
    for (const d of Object.values(PAGE_DATES)) expect(d).toMatch(/^\d{4}-\d{2}-\d{2}$/);
  });

  it("read back from the file as written", () => {
    expect(parseDates(renderDates(PAGE_DATES))).toEqual(PAGE_DATES);
    expect(parseDates("")).toEqual({});
  });
});

describe("a page's sources", () => {
  it("are its own files and the lib/ file that holds its copy", () => {
    expect(SOURCES["/guides/record"]).toEqual(["app/guides/record/page.tsx", "lib/mixerGuides.ts"]);
    expect(SOURCES["/"]).toEqual(["app/page.tsx", "app/home.css", "lib/features.ts", "lib/mixers.ts"]);
    // the layout that gives the page its main and footer (components/SitePage.tsx) is a source too
    expect(SOURCES["/privacy"]).toEqual(["app/privacy/layout.tsx", "app/privacy/page.mdx"]);
  });

  it("say which routes a change touches", () => {
    const sources = { "/a": ["app/a/page.tsx", "lib/shared.ts"], "/b": ["app/b/page.mdx", "lib/shared.ts"], "/c": ["app/c/page.tsx"] };
    expect(routesTouched(sources, ["lib/shared.ts", "README.md"])).toEqual(["/a", "/b"]);
    expect(routesTouched(sources, ["app/c/page.tsx"])).toEqual(["/c"]);
    expect(routesTouched(sources, ["lib/pageDates.ts", "scripts/page-dates.mjs"])).toEqual([]);
  });
});

describe("the check for a change that leaves a page's date behind", () => {
  const stale = (over: Partial<Parameters<typeof staleRoutes>[0]>) =>
    staleRoutes({ touched: ["/a"], before: { "/a": "2026-11-07" }, after: { "/a": "2026-11-07" }, edited: { "/a": "2026-12-03" }, ...over });

  it("fails a touched page whose date did not move", () => {
    expect(stale({})).toEqual(["/a"]);
  });

  it("passes once the date is the day of the edit", () => {
    expect(stale({ after: { "/a": "2026-12-03" } })).toEqual([]);
  });

  // A rebase or a squash merge gives the edit a later commit day than the one the pull request wrote. A date this
  // change already moved forward still passes, so the same files can't fail later with nothing changed.
  it("passes a date this change moved forward, even when the commit is dated later", () => {
    expect(stale({ after: { "/a": "2026-12-03" }, edited: { "/a": "2026-12-05" } })).toEqual([]);
  });

  // Two changes to one page on the same day: the second finds the date already right.
  it("passes a date that was already the day of the edit", () => {
    expect(stale({ before: { "/a": "2026-12-03" }, after: { "/a": "2026-12-03" } })).toEqual([]);
  });

  it("fails a new page with no date, and passes it with one", () => {
    expect(stale({ before: {}, after: {} })).toEqual(["/a"]);
    expect(stale({ before: {}, after: { "/a": "2026-12-01" } })).toEqual([]);
  });

  it("leaves pages the change did not touch alone, however old their dates", () => {
    expect(
      staleRoutes({
        touched: [],
        before: { "/a": "2026-11-07" },
        after: { "/a": "2026-11-07" },
        edited: { "/a": "2026-12-03" },
      }),
    ).toEqual([]);
  });
});

describe("writing only the pages a change touched", () => {
  const committed = { "/a": "2026-11-07", "/b": "2026-11-07", "/gone": "2026-10-01" };
  const fresh = { "/a": "2026-12-03", "/b": "2026-12-03", "/new": "2026-12-03" };

  it("keeps every other page's committed date", () => {
    expect(datesToWrite({ current: committed, fresh, touched: ["/a"] })).toEqual({ "/a": "2026-12-03", "/b": "2026-11-07", "/new": "2026-12-03" });
  });

  it("writes every page's date when asked for all of them", () => {
    expect(datesToWrite({ current: committed, fresh, touched: null })).toEqual(fresh);
  });
});

// Every mixer guide keeps its entry and questions in lib/mixerGuides.ts. An edit to one guide's entry moved all 20
// guides' dates (2026-12-03), so a guide's date follows its own part of that file, not the whole file.
describe("a mixer guide's part of lib/mixerGuides.ts", () => {
  const file = (over: { x32Pick?: string; x32Faq?: string; hub?: string; xr18Pick?: string } = {}) =>
    [
      `export const HUB_COPY = { h1: "${over.hub ?? "Record your mixer"}" };`,
      "export const X32_GUIDE_FAQS: readonly Faq[] = [",
      `  { q: "Which card?", a: "${over.x32Faq ?? "An X-USB card."}" },`,
      "];",
      "export const XR18_GUIDE_FAQS: readonly Faq[] = [",
      '  { q: "How many channels?", a: "18." },',
      "];",
      "export const TAP_POINT_FAQS: readonly Faq[] = [",
      '  { q: "Pre or post?", a: "Pre." },',
      "];",
      "export const MIXER_GUIDES: readonly MixerGuide[] = [",
      "  {",
      '    slug: "x32",',
      `    pick: "${over.x32Pick ?? "Up to 32 channels."}",`,
      "    faqs: X32_GUIDE_FAQS,",
      "  },",
      "  {",
      "    // A comment above the slug, as the MG XU's entry has.",
      '    slug: "xr18",',
      `    pick: "${over.xr18Pick ?? "18 channels over USB."}",`,
      "    faqs: XR18_GUIDE_FAQS,",
      "  },",
      "];",
      "",
    ].join("\n");
  const x32 = { slug: "x32", names: [] };
  const xr18 = { slug: "xr18", names: [] };

  it("is the guide's entry and the lists that entry names", () => {
    const part = guideSlice(file(), x32);
    expect(part).toContain('slug: "x32"');
    expect(part).toContain("An X-USB card.");
    expect(part).not.toContain("18 channels over USB.");
    expect(part).not.toContain("Record your mixer");
    expect(guideSlice(file(), xr18)).toContain("A comment above the slug");
    expect(guideSlice(file(), xr18)).not.toContain("Up to 32 channels.");
  });

  it("changes with the entry or its questions, and with nothing else in the file", () => {
    expect(guideSlice(file({ x32Pick: "32 channels." }), x32)).not.toBe(guideSlice(file(), x32));
    expect(guideSlice(file({ x32Faq: "An X-LIVE card." }), x32)).not.toBe(guideSlice(file(), x32));
    expect(guideSlice(file({ xr18Pick: "16 channels." }), x32)).toBe(guideSlice(file(), x32));
    expect(guideSlice(file({ hub: "Record any mixer" }), x32)).toBe(guideSlice(file(), x32));
  });

  it("is a named list for a guide with no entry, and nothing for a guide the file does not hold", () => {
    expect(guideSlice(file(), { slug: null, names: ["TAP_POINT_FAQS"] })).toContain("Pre or post?");
    expect(guideSlice(file(), { slug: "wing", names: [] })).toBeNull();
  });

  it("belongs to the mixer guides and to no other page", () => {
    expect(sliceFor("/guides/record/x32")).toEqual({ file: "lib/mixerGuides.ts", slug: "x32", names: [] });
    expect(sliceFor("/guides/record/pre-or-post-fader")).toEqual({ file: "lib/mixerGuides.ts", slug: null, names: ["TAP_POINT_FAQS"] });
    expect(sliceFor("/guides/record")).toBeNull();
    expect(sliceFor("/mixers/x32")).toBeNull();
    expect(SOURCES["/guides/record/x32"]).toEqual(["app/guides/record/x32/content.mdx", "app/guides/record/x32/page.tsx"]);
  });

  // Newest first, as git log lists them.
  it("was last edited by the newest change to that part", () => {
    const history = [
      { day: "2026-12-03", text: file({ x32Pick: "32 channels.", hub: "Record any mixer" }) },
      { day: "2026-12-01", text: file({ hub: "Record any mixer" }) },
      { day: "2026-11-07", text: file() },
    ];
    expect(lastSliceDay(history, x32)).toBe("2026-12-03");
    expect(lastSliceDay(history, xr18)).toBe("2026-11-07");
    expect(lastSliceDay([], x32)).toBeNull();
  });

  it("says which guides a change to the file touches", () => {
    const routes = ["/guides/record/x32", "/guides/record/xr18", "/guides/record", "/privacy"];
    expect(guidesTouched(file(), file({ x32Faq: "An X-LIVE card." }), routes)).toEqual(["/guides/record/x32"]);
    expect(guidesTouched(file(), file({ hub: "Record any mixer" }), routes)).toEqual([]);
    expect(guidesTouched(file(), file(), routes)).toEqual([]);
  });

  it("finds every mixer guide's part in the real file", () => {
    const text = readFileSync(path.join(ROOT, "lib/mixerGuides.ts"), "utf8");
    const guides = Object.keys(SOURCES).filter((r) => sliceFor(r));
    expect(guides.length).toBeGreaterThan(15);
    for (const route of guides) expect(guideSlice(text, sliceFor(route)), route).toBeTruthy();
  });
});
