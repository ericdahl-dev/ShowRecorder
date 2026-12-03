// Writes lib/pageDates.ts: each route's last-edit date, from `git log -1` of the files that make up the page (its
// page.tsx or page.mdx, the MDX next to it, and the lib/ file that holds its copy). The sitemap's lastmod, the guides'
// "Last checked" line and their dateModified read it.
//
//   node scripts/page-dates.mjs --changed <base>  the routes edited since <base>; every other route keeps the date it
//                                                 has. `yarn build` runs this first, with origin/main: commit the
//                                                 file it changes with the page change.
//   node scripts/page-dates.mjs --check <base>    writes nothing; fails if a route edited since <base> kept its old
//                                                 date. CI runs it on pull requests, scripts/verify.sh before one.
//   node scripts/page-dates.mjs                   every route's date, edited on this branch or not.
//
// It needs the full git history, so a build leaves the committed file as it is in a shallow clone (CI's Website job)
// or with no git at all (the Docker build Coolify deploys): the site shows the committed dates.
// A source file with changes not yet committed counts as edited today.
import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { capDay, datesToWrite, localDay, parseDates, renderDates, routesTouched, sourcesByRoute, staleRoutes } from "./pageDatesLib.mjs";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const OUT = path.join(ROOT, "lib", "pageDates.ts");
const TODAY = localDay(new Date());
const [mode, baseRef] = process.argv.slice(2);
const check = mode === "--check";
if (mode && !((check || mode === "--changed") && baseRef)) {
  console.error("usage: node scripts/page-dates.mjs [--changed <base> | --check <base>]");
  process.exit(2);
}

const git = (...args) => execFileSync("git", args, { cwd: ROOT, encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
const tryGit = (...args) => {
  try {
    return git(...args);
  } catch {
    return null;
  }
};

// The check fails when it can't tell; a build goes on with the committed file.
function cannot(why) {
  if (check) {
    console.error(`page-dates: ${why}, and --check needs it`);
    process.exit(1);
  }
  console.log(`page-dates: ${why}; keeping the committed lib/pageDates.ts`);
  process.exit(0);
}

function lastEdit(files) {
  if (git("status", "--porcelain", "--", ...files)) return TODAY;
  return capDay(git("log", "-1", "--format=%cs", "--", ...files), TODAY);
}

if (tryGit("rev-parse", "--is-shallow-repository") !== "false") cannot("no full git history here");

const sources = sourcesByRoute(ROOT);
const current = parseDates(readFileSync(OUT, "utf8"));

// The routes edited since the base: committed on this branch, changed in the working tree, or not yet tracked.
let touched = null;
let before = {};
if (mode) {
  const base = tryGit("merge-base", baseRef, "HEAD");
  if (!base) cannot(`no common commit with ${baseRef}`);
  const changed = `${git("diff", "--name-only", "--relative", base)}\n${git("ls-files", "--others", "--exclude-standard")}`;
  touched = routesTouched(sources, changed.split("\n").filter(Boolean));
  before = parseDates(tryGit("show", `${base}:./lib/pageDates.ts`) ?? "");
}

// Dated from git: every route, or with a base the edited ones and any with no date yet.
const fresh = Object.fromEntries(
  Object.keys(sources).map((route) => [route, !touched || touched.includes(route) || !current[route] ? lastEdit(sources[route]) : current[route]]),
);

if (check) {
  const stale = staleRoutes({ touched, before, after: current, edited: fresh });
  if (stale.length) {
    console.error(`page-dates: this change edits ${stale.length} page(s) and leaves the date in lib/pageDates.ts behind:`);
    for (const route of stale) console.error(`  ${route}  ${current[route] ?? "no date"} (edited ${fresh[route]})`);
    console.error("Run in website/:  node scripts/page-dates.mjs --changed origin/main   (or the branch this one is based on)");
    console.error('and commit lib/pageDates.ts. That moves these pages\' dates only (the sitemap\'s lastmod and the guides\' "Last checked").');
    process.exit(1);
  }
  console.log(`page-dates: ${touched.length} edited page(s), none with its date left behind`);
  process.exit(0);
}

const dates = datesToWrite({ current, fresh, touched });
writeFileSync(OUT, renderDates(dates));
console.log(`page-dates: wrote ${Object.keys(dates).length} routes${touched ? `, ${touched.length} of them edited since ${baseRef}` : ""}`);
