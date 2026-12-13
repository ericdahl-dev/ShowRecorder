import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { SITE_URL } from "@/lib/site";
import {
  buildPayload,
  deployState,
  keyFromFiles,
  makeFetchText,
  movedRoutes,
  parsePageDates,
  parseSitemap,
  pollUntilLive,
} from "../scripts/indexNowLib.mjs";

// IndexNow tells Bing (and the engines that share IndexNow) which pages changed. The key file in public/ proves we
// own the site; the IndexNow workflow sends the pages a push moved once its deploy is live (README, "IndexNow").

const WEBSITE = path.resolve(__dirname, "..");
const PUBLIC = path.join(WEBSITE, "public");

const sitemap = (urls: [string, string][]) =>
  `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n` +
  urls.map(([loc, lastmod]) => `<url>\n<loc>${loc}</loc>\n<lastmod>${lastmod}</lastmod>\n</url>\n`).join("") +
  `</urlset>\n`;

describe("the IndexNow key file", () => {
  it("is the only key file in public/, and holds exactly its own name", () => {
    const key = keyFromFiles(readdirSync(PUBLIC));
    expect(key).toMatch(/^[0-9a-f]{32}$/);
    expect(readFileSync(path.join(PUBLIC, `${key}.txt`), "utf8")).toBe(key);
  });
});

describe("keyFromFiles", () => {
  it("finds the one 32-hex-character .txt file", () => {
    expect(keyFromFiles(["og-image.png", "0123456789abcdef0123456789abcdef.txt", "images"])).toBe(
      "0123456789abcdef0123456789abcdef",
    );
  });

  it("fails with no key file, or with two", () => {
    expect(() => keyFromFiles(["og-image.png"])).toThrow(/no IndexNow key/);
    expect(() =>
      keyFromFiles(["0123456789abcdef0123456789abcdef.txt", "fedcba9876543210fedcba9876543210.txt"]),
    ).toThrow(/more than one/);
  });
});

describe("parseSitemap", () => {
  it("reads each url's loc and lastmod", () => {
    const xml = sitemap([
      ["https://example.com", "2026-12-04"],
      ["https://example.com/docs", "2026-12-01"],
    ]);
    expect(parseSitemap(xml)).toEqual(
      new Map([
        ["https://example.com", "2026-12-04"],
        ["https://example.com/docs", "2026-12-01"],
      ]),
    );
  });

  it("keeps a url with no lastmod", () => {
    expect(parseSitemap("<urlset><url><loc>https://example.com/a</loc></url></urlset>")).toEqual(
      new Map([["https://example.com/a", ""]]),
    );
  });
});

// showrecorder.app's lib/pageDates.ts: a plain date per route.
const PLAIN = `export const PAGE_DATES: Record<string, string> = {
  "/": "2026-12-04",
  "/docs": "2026-12-01",
  "/docs/usb-drive": "2026-11-20",
};`;

// soundcheckplayer.app's: an object per route, with the sources and their fingerprint.
const objects = (home: string, homePrint: string, privacy: string) => `export const PAGE_DATES: Record<string, PageDate> = {
  "/": {
    lastModified: "${home}",
    sources: [
      "app/page.tsx",
      "lib/questions.ts",
    ],
    fingerprint: "${homePrint}",
  },
  "/privacy": {
    lastModified: "${privacy}",
    sources: ["app/privacy/page.tsx"],
    fingerprint: "abc123",
  },
};`;

describe("parsePageDates", () => {
  it("reads plain dates", () => {
    expect(parsePageDates(PLAIN)).toEqual(
      new Map([
        ["/", "2026-12-04"],
        ["/docs", "2026-12-01"],
        ["/docs/usb-drive", "2026-11-20"],
      ]),
    );
  });

  it("reads lastModified from objects, not the sources or the fingerprint", () => {
    expect(parsePageDates(objects("2026-12-05", "f00d", "2026-12-03"))).toEqual(
      new Map([
        ["/", "2026-12-05"],
        ["/privacy", "2026-12-03"],
      ]),
    );
  });

  it("reads a date for every page in this site's own file, and every page is in the sitemap's routes", () => {
    const source = readFileSync(path.join(WEBSITE, "lib", "pageDates.ts"), "utf8");
    const dates = parsePageDates(source);
    const routes = [...source.matchAll(/^\s*"(\/[^"]*)"\s*:/gm)].map((m) => m[1]);
    expect(routes.length).toBeGreaterThan(0);
    expect([...dates.keys()].sort()).toEqual([...new Set(routes)].sort());
  });
});

describe("movedRoutes", () => {
  it("lists new routes and routes whose date moved, with their new date", () => {
    const before = parsePageDates(PLAIN);
    const after = parsePageDates(
      PLAIN.replace('"/docs": "2026-12-01"', '"/docs": "2026-12-09"').replace("};", '  "/new": "2026-12-09",\n};'),
    );
    expect(movedRoutes(before, after)).toEqual(
      new Map([
        ["/docs", "2026-12-09"],
        ["/new", "2026-12-09"],
      ]),
    );
  });

  it("moves nothing when only a fingerprint changed, so nothing is sent", () => {
    const before = parsePageDates(objects("2026-12-05", "f00d", "2026-12-03"));
    const after = parsePageDates(objects("2026-12-05", "beef", "2026-12-03"));
    expect(movedRoutes(before, after).size).toBe(0);
  });

  it("moves a route whose lastModified changed in an object", () => {
    const before = parsePageDates(objects("2026-12-05", "f00d", "2026-12-03"));
    const after = parsePageDates(objects("2026-12-09", "beef", "2026-12-03"));
    expect(movedRoutes(before, after)).toEqual(new Map([["/", "2026-12-09"]]));
  });
});

describe("deployState", () => {
  it("counts a route as live once the sitemap shows it at or after its new date", () => {
    const moved = new Map([
      ["/", "2026-12-09"],
      ["/docs", "2026-12-09"],
      ["/new", "2026-12-09"],
    ]);
    const live = parseSitemap(
      sitemap([
        ["https://example.com/", "2026-12-09"],
        ["https://example.com/docs", "2026-12-01"],
      ]),
    );
    expect(deployState(moved, live)).toEqual({ urls: ["https://example.com/"], pending: ["/docs", "/new"] });
  });

  it("finds the home page with or without its slash", () => {
    const noSlash = parseSitemap(sitemap([["https://example.com", "2026-12-10"]]));
    expect(deployState(new Map([["/", "2026-12-09"]]), noSlash)).toEqual({
      urls: ["https://example.com"],
      pending: [],
    });
  });
});

describe("makeFetchText", () => {
  it("turns a network error or a non-2xx answer into null", async () => {
    const thrown = makeFetchText(async () => {
      throw new TypeError("fetch failed (ECONNRESET)");
    });
    expect(await thrown("https://example.com/sitemap.xml")).toBeNull();
    const notFound = makeFetchText(async () => new Response("nope", { status: 404 }));
    expect(await notFound("https://example.com/sitemap.xml")).toBeNull();
    const ok = makeFetchText(async () => new Response("hello"));
    expect(await ok("https://example.com/x.txt")).toBe("hello");
  });
});

describe("pollUntilLive", () => {
  const KEY = "0123456789abcdef0123456789abcdef";
  const SITE = "https://example.com";
  const oldMap = sitemap([["https://example.com/docs", "2026-12-01"]]);
  const newMap = sitemap([["https://example.com/docs", "2026-12-09"]]);
  const moved = new Map([["/docs", "2026-12-09"]]);

  // A fake site: poll n serves steps[n] ("down": every request throws), and the last step from then on.
  function fakeSite(steps: string[]) {
    let poll = 0;
    let clock = 0;
    const fetchText = makeFetchText(async (url: string) => {
      const step = steps[Math.min(poll, steps.length - 1)];
      if (step === "down") throw new TypeError("getaddrinfo ENOTFOUND example.com");
      return new Response(url.includes("/sitemap.xml") ? step : KEY);
    });
    return {
      fetchText,
      sleep: async (s: number) => {
        poll++;
        clock += s * 1000;
      },
      now: () => clock,
      polls: () => poll,
    };
  }

  it("keeps polling through network errors until this push's dates are live", async () => {
    const f = fakeSite(["down", oldMap, "down", newMap]);
    const result = await pollUntilLive({ site: SITE, key: KEY, moved, deadline: 900_000, ...f });
    expect(result).toMatchObject({ done: true, keyServed: true, urls: ["https://example.com/docs"], pending: [] });
    expect(f.polls()).toBe(3);
  });

  it("does not take another deploy's change for this one", async () => {
    // The live sitemap changed (an earlier merge's date), but not to this push's date: still waiting at the deadline.
    const f = fakeSite([oldMap, sitemap([["https://example.com/docs", "2026-12-05"]])]);
    const result = await pollUntilLive({ site: SITE, key: KEY, moved, deadline: 60_000, ...f });
    expect(result).toMatchObject({ done: false, urls: [], pending: ["/docs"] });
  });

  it("gives up at the deadline when the site stays down", async () => {
    const f = fakeSite(["down"]);
    const result = await pollUntilLive({ site: SITE, key: KEY, moved, deadline: 60_000, ...f });
    expect(result).toMatchObject({ done: false, keyServed: false, pending: ["/docs"] });
    expect(f.polls()).toBe(4);
  });

  it("takes every page in the sitemap when moved is null", async () => {
    const f = fakeSite(["down", newMap]);
    const result = await pollUntilLive({ site: SITE, key: KEY, moved: null, deadline: 60_000, ...f });
    expect(result).toMatchObject({ done: true, urls: ["https://example.com/docs"] });
  });
});

describe("buildPayload", () => {
  it("names the host, the key and where the key file is", () => {
    expect(buildPayload(SITE_URL, "0123456789abcdef0123456789abcdef", [`${SITE_URL}/docs`])).toEqual({
      host: new URL(SITE_URL).host,
      key: "0123456789abcdef0123456789abcdef",
      keyLocation: `${SITE_URL}/0123456789abcdef0123456789abcdef.txt`,
      urlList: [`${SITE_URL}/docs`],
    });
  });

  it("refuses a url on another host", () => {
    expect(() => buildPayload(SITE_URL, "0123456789abcdef0123456789abcdef", ["https://elsewhere.example/x"])).toThrow(
      /not on/,
    );
  });
});
