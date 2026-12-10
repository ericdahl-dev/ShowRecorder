import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { SITE_URL } from "@/lib/site";
import { buildPayload, changedUrls, keyFromFiles, parseSitemap, urlsSince } from "../scripts/indexNowLib.mjs";

// IndexNow tells Bing (and the engines that share IndexNow) which pages changed. The key file in public/ proves we
// own the site; .github/workflows/indexnow.yml submits the changed pages after a deploy (README, "IndexNow").

const PUBLIC = path.resolve(__dirname, "..", "public");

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

describe("changedUrls", () => {
  it("lists new pages and pages whose lastmod moved, not the unchanged ones or removed ones", () => {
    const before = parseSitemap(
      sitemap([
        ["https://example.com", "2026-12-01"],
        ["https://example.com/same", "2026-12-01"],
        ["https://example.com/gone", "2026-12-01"],
      ]),
    );
    const after = parseSitemap(
      sitemap([
        ["https://example.com", "2026-12-09"],
        ["https://example.com/same", "2026-12-01"],
        ["https://example.com/new", "2026-12-09"],
      ]),
    );
    expect(changedUrls(before, after)).toEqual(["https://example.com", "https://example.com/new"]);
  });
});

describe("urlsSince", () => {
  it("lists the pages edited on or after a day", () => {
    const map = parseSitemap(
      sitemap([
        ["https://example.com/old", "2026-12-07"],
        ["https://example.com/day", "2026-12-08"],
        ["https://example.com/new", "2026-12-09"],
      ]),
    );
    expect(urlsSince(map, "2026-12-08")).toEqual(["https://example.com/day", "https://example.com/new"]);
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
