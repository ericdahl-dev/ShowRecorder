// Tells IndexNow (Bing, and the search engines that share it) which pages of the live site changed, so they are
// crawled again soon. No packages: Node's own fetch.
//
//   node scripts/indexnow.mjs --before <file> [--wait <s>] [--since <day>]
//       The pages whose lastmod differs between <file> (the live sitemap saved before the deploy) and the live sitemap
//       now, plus any new page. It polls every 15 seconds for up to <s> seconds (default 0) until the deploy is live:
//       the sitemap has changed and the key file is served. If the sitemap never changes and --since is given, it
//       sends the pages whose lastmod is on or after <day> (YYYY-MM-DD) instead, in case the deploy was live before
//       <file> was saved.
//   node scripts/indexnow.mjs --all [--wait <s>]
//       Every page in the live sitemap, once the key file is served. For the first run, or after a big change.
//   --dry-run   prints the request it would send and sends nothing.
//   --site <url> the site (default: SITE_URL in lib/site.ts).
//
// The key is the name of the one <32 hex characters>.txt file in public/, which the site serves at /<key>.txt.
// .github/workflows/indexnow.yml runs this after each deploy (README, "IndexNow").
import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { INDEXNOW_ENDPOINT, buildPayload, changedUrls, keyFromFiles, parseSitemap, urlsSince } from "./indexNowLib.mjs";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const POLL_SECONDS = 15;

function parseArgs(argv) {
  const args = { all: false, dryRun: false, wait: 0 };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    const value = () => {
      const v = argv[++i];
      if (v === undefined) throw new Error(`${a} needs a value`);
      return v;
    };
    if (a === "--all") args.all = true;
    else if (a === "--dry-run") args.dryRun = true;
    else if (a === "--before") args.before = value();
    else if (a === "--since") args.since = value();
    else if (a === "--wait") args.wait = Number(value());
    else if (a === "--site") args.site = value();
    else throw new Error(`unknown argument ${a}`);
  }
  if (args.all === Boolean(args.before)) throw new Error("give exactly one of --all and --before <file>");
  if (!Number.isFinite(args.wait) || args.wait < 0) throw new Error("--wait takes a number of seconds");
  if (args.since && !/^\d{4}-\d{2}-\d{2}$/.test(args.since)) throw new Error("--since takes a day, YYYY-MM-DD");
  return args;
}

function siteUrl() {
  const m = /SITE_URL\s*=\s*"([^"]+)"/.exec(readFileSync(path.join(ROOT, "lib/site.ts"), "utf8"));
  if (!m) throw new Error("no SITE_URL in lib/site.ts; pass --site");
  return m[1];
}

// A fresh copy each time: the query string gets past any cache in front of the site.
async function fetchText(url) {
  const res = await fetch(`${url}?indexnow=${Date.now()}`, { headers: { "cache-control": "no-cache" } });
  if (!res.ok) return null;
  return res.text();
}

const sleep = (s) => new Promise((r) => setTimeout(r, s * 1000));

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const site = (args.site ?? siteUrl()).replace(/\/$/, "");
  const key = keyFromFiles(readdirSync(path.join(ROOT, "public")));
  const before = args.before ? parseSitemap(readFileSync(args.before, "utf8")) : null;
  const deadline = Date.now() + args.wait * 1000;

  let live = new Map();
  let keyServed = false;
  let urls = [];
  for (;;) {
    const xml = await fetchText(`${site}/sitemap.xml`);
    if (xml) live = parseSitemap(xml);
    keyServed = (await fetchText(`${site}/${key}.txt`))?.trim() === key;
    urls = before ? changedUrls(before, live) : [...live.keys()];
    if (keyServed && urls.length > 0) break;
    if (Date.now() >= deadline) break;
    console.log(
      `Waiting for the deploy: key file ${keyServed ? "served" : "not served yet"}, ` +
        `${before ? `${urls.length} changed page(s)` : `${live.size} page(s)`} in the live sitemap.`,
    );
    await sleep(POLL_SECONDS);
  }

  if (before && urls.length === 0 && args.since) {
    urls = urlsSince(live, args.since);
    console.log(`The live sitemap did not change; using the ${urls.length} page(s) with a lastmod on or after ${args.since}.`);
  }
  if (urls.length === 0) {
    console.log("No changed pages to send.");
    return;
  }

  const payload = buildPayload(site, key, urls);
  if (args.dryRun) {
    console.log(`Dry run: would POST to ${INDEXNOW_ENDPOINT}:`);
    console.log(JSON.stringify(payload, null, 2));
    if (!keyServed) console.log(`Note: ${payload.keyLocation} is not served yet, so a real run would stop here.`);
    return;
  }
  if (!keyServed) throw new Error(`${payload.keyLocation} is not served (or does not hold the key); not sending`);

  const res = await fetch(INDEXNOW_ENDPOINT, {
    method: "POST",
    headers: { "content-type": "application/json; charset=utf-8" },
    body: JSON.stringify(payload),
  });
  // 200: accepted. 202: accepted, key still being checked. Anything else is a failure (400 bad request, 403 key not
  // valid, 422 URLs not on the host, 429 too many requests).
  const body = (await res.text()).trim();
  console.log(`IndexNow answered ${res.status} for ${urls.length} page(s)${body ? `: ${body}` : ""}`);
  for (const u of urls) console.log(`  ${u}`);
  if (res.status !== 200 && res.status !== 202) process.exitCode = 1;
}

main().catch((err) => {
  console.error(`indexnow: ${err.message}`);
  process.exitCode = 1;
});
