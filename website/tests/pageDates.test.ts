import path from "node:path";
import { describe, expect, it } from "vitest";
import { PAGE_DATES } from "@/lib/pageDates";
import { datesToWrite, parseDates, renderDates, routesTouched, sourcesByRoute, staleRoutes } from "../scripts/pageDatesLib.mjs";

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
    expect(SOURCES["/guides/record/x32"]).toEqual(["app/guides/record/x32/content.mdx", "app/guides/record/x32/page.tsx", "lib/mixerGuides.ts"]);
    expect(SOURCES["/"]).toEqual(["app/page.tsx", "app/home.css", "lib/features.ts", "lib/mixers.ts"]);
    expect(SOURCES["/privacy"]).toEqual(["app/privacy/page.mdx"]);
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
