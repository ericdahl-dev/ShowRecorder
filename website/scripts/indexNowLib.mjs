// The parts of scripts/indexnow.mjs that need no network of their own, kept apart so tests/indexNow.test.ts can check
// them: the network comes in as a fetchText function.

export const INDEXNOW_ENDPOINT = "https://api.indexnow.org/indexnow";

const KEY_FILE = /^([0-9a-f]{32})\.txt$/;
const DAY = /^\d{4}-\d{2}-\d{2}$/;

// The IndexNow key: the name of the one 32-hex-character .txt file in public/. The file holds the key itself, and
// serving it at https://<site>/<key>.txt is how IndexNow knows the site is ours. The key is public by design.
export function keyFromFiles(names) {
  const keys = names.map((n) => KEY_FILE.exec(n)?.[1]).filter(Boolean);
  if (keys.length === 0) throw new Error("no IndexNow key file (<32 hex characters>.txt) in public/");
  if (keys.length > 1) throw new Error(`more than one IndexNow key file in public/: ${keys.join(", ")}`);
  return keys[0];
}

const unescapeXml = (s) =>
  s
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&amp;/g, "&");

// Each <url>'s <loc> and <lastmod> ("" when it has none), in sitemap order. Next writes a plain sitemap, so a regex
// is enough and the script needs no XML package.
export function parseSitemap(xml) {
  const urls = new Map();
  for (const [, body] of xml.matchAll(/<url>([\s\S]*?)<\/url>/g)) {
    const loc = /<loc>\s*([\s\S]*?)\s*<\/loc>/.exec(body)?.[1];
    if (!loc) continue;
    const lastmod = /<lastmod>\s*([\s\S]*?)\s*<\/lastmod>/.exec(body)?.[1] ?? "";
    urls.set(unescapeXml(loc), lastmod);
  }
  return urls;
}

// Each route's date in lib/pageDates.ts, in either of the two shapes the sites use:
//   "/route": "2026-12-04",                                        (showrecorder.app, written from git)
//   "/route": { lastModified: "2026-12-04", sources: [...], ... }  (soundcheckplayer.app, written by hand)
export function parsePageDates(source) {
  const dates = new Map();
  for (const m of source.matchAll(/"(\/[^"]*)"\s*:\s*(?:"([^"]*)"|\{([^}]*)\})/g)) {
    const [, route, plain, object] = m;
    const day = plain ?? /lastModified\s*:\s*"([^"]*)"/.exec(object ?? "")?.[1];
    if (day && DAY.test(day)) dates.set(route, day);
  }
  return dates;
}

// The routes this push moved: new in `after`, or with a different date. A fingerprint-only change moves none. A
// removed route is left out: it now answers 404, and search engines find that out on their own.
export function movedRoutes(before, after) {
  return new Map([...after].filter(([route, day]) => before.get(route) !== day));
}

// A sitemap loc's route: its path, "/" for the home page with or without the slash.
export function routeOf(loc) {
  const p = new URL(loc).pathname;
  return p === "" ? "/" : p.length > 1 ? p.replace(/\/$/, "") : p;
}

// Which of the moved routes the live sitemap already shows at (or after) this push's date, and which not yet.
export function deployState(moved, live) {
  const byRoute = new Map([...live].map(([loc, lastmod]) => [routeOf(loc), { loc, lastmod }]));
  const urls = [];
  const pending = [];
  for (const [route, day] of moved) {
    const entry = byRoute.get(route);
    if (entry && entry.lastmod.slice(0, 10) >= day) urls.push(entry.loc);
    else pending.push(route);
  }
  return { urls, pending };
}

// fetch, as text, from a fresh copy (the query string gets past any cache in front of the site). Any failure (a
// network error, DNS, a reset, a non-2xx answer) is null, so a poll just tries again.
export function makeFetchText(fetchImpl) {
  return async (url) => {
    try {
      const res = await fetchImpl(`${url}?indexnow=${Date.now()}`, { headers: { "cache-control": "no-cache" } });
      if (!res.ok) return null;
      return await res.text();
    } catch {
      return null;
    }
  };
}

// Polls the live site until the key file is served and, for `moved` (null: every page), each moved route's lastmod
// has reached this push's date; or until `deadline`. Returns what it saw last.
export async function pollUntilLive({ site, key, moved, fetchText, sleep, now, deadline, pollSeconds = 15, log = () => {} }) {
  for (;;) {
    const xml = await fetchText(`${site}/sitemap.xml`);
    const live = xml ? parseSitemap(xml) : new Map();
    const keyServed = (await fetchText(`${site}/${key}.txt`))?.trim() === key;
    const state = moved ? deployState(moved, live) : { urls: [...live.keys()], pending: xml ? [] : ["/sitemap.xml"] };
    const done = keyServed && state.pending.length === 0;
    if (done || now() >= deadline) return { ...state, keyServed, done };
    log(
      `Waiting for the deploy: key file ${keyServed ? "served" : "not served yet"}` +
        (state.pending.length ? `; not live yet: ${state.pending.join(", ")}` : "") +
        ".",
    );
    await sleep(pollSeconds);
  }
}

// The JSON body IndexNow takes. Every URL must be on the site's own host.
export function buildPayload(siteUrl, key, urls) {
  const site = new URL(siteUrl);
  for (const u of urls) {
    if (new URL(u).host !== site.host) throw new Error(`${u} is not on ${site.host}`);
  }
  return { host: site.host, key, keyLocation: `${site.origin}/${key}.txt`, urlList: urls };
}
