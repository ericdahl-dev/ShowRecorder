// Tells IndexNow (Bing, and the search engines that share it) which pages of the live site changed, so they are
// crawled again soon. No packages: Node's own fetch.
//
//   node scripts/indexnow.mjs --before <commit> [--wait <s>]
//       The routes whose date in lib/pageDates.ts moved between <commit> and the file as it is now (new routes too).
//       It waits, polling every 15 seconds for up to <s> seconds (default 0), until the live sitemap shows each of
//       them at its new date and the key file is served, then sends exactly those pages. If they aren't all live by
//       then, it fails and sends nothing: the deploy didn't land. If no date moved (only a fingerprint, or no page),
//       it sends nothing and exits at once. If <commit> isn't in the clone (a first push, or all zeros), it sends
//       every page, as --all does.
//   node scripts/indexnow.mjs --all [--wait <s>]
//       Every page in the live sitemap, once the key file is served. For the first run, or after a big change.
//   --dry-run    looks once and prints the request it would send; waits for nothing and sends nothing.
//   --site <url> the site (default: SITE_URL in lib/site.ts).
//
// The key is the name of the one <32 hex characters>.txt file in public/, which the site serves at /<key>.txt.
// .github/workflows/indexnow.yml runs this after each push to main (README, "IndexNow").
import { execFileSync } from "node:child_process";
import { readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  INDEXNOW_ENDPOINT,
  buildPayload,
  keyFromFiles,
  makeFetchText,
  movedRoutes,
  parsePageDates,
  pollUntilLive,
} from "./indexNowLib.mjs";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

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
    else if (a === "--wait") args.wait = Number(value());
    else if (a === "--site") args.site = value();
    else throw new Error(`unknown argument ${a}`);
  }
  if (args.all === (args.before !== undefined)) throw new Error("give exactly one of --all and --before <commit>");
  if (!Number.isFinite(args.wait) || args.wait < 0) throw new Error("--wait takes a number of seconds");
  return args;
}

function siteUrl() {
  const m = /SITE_URL\s*=\s*"([^"]+)"/.exec(readFileSync(path.join(ROOT, "lib/site.ts"), "utf8"));
  if (!m) throw new Error("no SITE_URL in lib/site.ts; pass --site");
  return m[1];
}

// lib/pageDates.ts as it was at `commit`, or null if the clone doesn't have that commit.
function pageDatesAt(commit) {
  if (commit === "" || /^0+$/.test(commit) || commit.startsWith("-")) return null;
  try {
    return execFileSync("git", ["show", `${commit}:./lib/pageDates.ts`], { cwd: ROOT, encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] });
  } catch {
    return null;
  }
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const site = (args.site ?? siteUrl()).replace(/\/$/, "");
  const key = keyFromFiles(readdirSync(path.join(ROOT, "public")));

  // null: every page.
  let moved = null;
  if (args.before !== undefined) {
    const before = pageDatesAt(args.before);
    if (before === null) {
      console.log(`${args.before} is not in this clone: sending every page.`);
    } else {
      moved = movedRoutes(parsePageDates(before), parsePageDates(readFileSync(path.join(ROOT, "lib/pageDates.ts"), "utf8")));
      if (moved.size === 0) {
        console.log("No page's date moved in lib/pageDates.ts: nothing to send.");
        return;
      }
      console.log(`Moved: ${[...moved].map(([r, d]) => `${r} (${d})`).join(", ")}`);
    }
  }

  const result = await pollUntilLive({
    site,
    key,
    moved,
    fetchText: makeFetchText(fetch),
    sleep: (s) => new Promise((r) => setTimeout(r, s * 1000)),
    now: Date.now,
    deadline: Date.now() + (args.dryRun ? 0 : args.wait * 1000),
    log: console.log,
  });

  if (args.dryRun) {
    // Not live yet: show the URLs the moved routes will have.
    const urls = [...result.urls, ...result.pending.filter((r) => r.startsWith("/") && r !== "/sitemap.xml").map((r) => (r === "/" ? site : `${site}${r}`))];
    console.log(`Dry run: would POST to ${INDEXNOW_ENDPOINT}:`);
    console.log(JSON.stringify(buildPayload(site, key, urls), null, 2));
    if (!result.keyServed) console.log(`Note: ${site}/${key}.txt is not served yet; a real run would wait for it.`);
    if (result.pending.length) console.log(`Note: not live yet: ${result.pending.join(", ")}; a real run would wait for them.`);
    return;
  }
  if (!result.done) {
    const why = [!result.keyServed && `${site}/${key}.txt is not served`, result.pending.length && `not live yet: ${result.pending.join(", ")}`];
    throw new Error(`the deploy did not land within ${args.wait} s (${why.filter(Boolean).join("; ")}); sent nothing`);
  }
  if (result.urls.length === 0) {
    console.log("No pages to send.");
    return;
  }

  const payload = buildPayload(site, key, result.urls);
  const res = await fetch(INDEXNOW_ENDPOINT, {
    method: "POST",
    headers: { "content-type": "application/json; charset=utf-8" },
    body: JSON.stringify(payload),
  });
  // 200: accepted. 202: accepted, key still being checked. Anything else is a failure (400 bad request, 403 key not
  // valid, 422 URLs not on the host, 429 too many requests).
  const body = (await res.text()).trim();
  console.log(`IndexNow answered ${res.status} for ${payload.urlList.length} page(s)${body ? `: ${body}` : ""}`);
  for (const u of payload.urlList) console.log(`  ${u}`);
  if (res.status !== 200 && res.status !== 202) process.exitCode = 1;
}

main().catch((err) => {
  console.error(`indexnow: ${err.message}`);
  process.exitCode = 1;
});
