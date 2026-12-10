// The pure parts of scripts/indexnow.mjs, kept apart so tests/indexNow.test.ts can check them without a network.

export const INDEXNOW_ENDPOINT = "https://api.indexnow.org/indexnow";

const KEY_FILE = /^([0-9a-f]{32})\.txt$/;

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

// The pages that are new in `after`, or whose lastmod moved. A page that was removed is left out: it now answers
// 404, and search engines find that out on their own.
export function changedUrls(before, after) {
  return [...after].filter(([loc, lastmod]) => before.get(loc) !== lastmod).map(([loc]) => loc);
}

// The pages whose lastmod is on or after `day` (YYYY-MM-DD).
export function urlsSince(sitemap, day) {
  return [...sitemap].filter(([, lastmod]) => lastmod.slice(0, 10) >= day).map(([loc]) => loc);
}

// The JSON body IndexNow takes. Every URL must be on the site's own host.
export function buildPayload(siteUrl, key, urls) {
  const site = new URL(siteUrl);
  for (const u of urls) {
    if (new URL(u).host !== site.host) throw new Error(`${u} is not on ${site.host}`);
  }
  return { host: site.host, key, keyLocation: `${site.origin}/${key}.txt`, urlList: urls };
}
