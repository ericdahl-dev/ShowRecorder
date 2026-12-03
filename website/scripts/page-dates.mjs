// Writes lib/pageDates.ts: each route's last-edit date, from `git log -1` of the files that make up the page (its
// page.tsx or page.mdx, the MDX next to it, and the lib/ file that holds its copy). The sitemap's lastmod, the guides'
// "Last updated" line and their dateModified read it. A mixer guide's date follows its own part of lib/mixerGuides.ts
// (its entry and its questions), not every edit to that file.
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
import {
  capDay,
  datesToWrite,
  guideSlice,
  guidesTouched,
  lastSliceDay,
  localDay,
  parseDates,
  renderDates,
  routesTouched,
  sliceFor,
  sourcesByRoute,
  staleRoutes,
} from "./pageDatesLib.mjs";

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

const readOr = (file) => {
  try {
    return readFileSync(path.join(ROOT, file), "utf8");
  } catch {
    return "";
  }
};

// The shared guides file at each commit that changed it, newest first. Read once, on first use.
const histories = {};
function historyOf(file) {
  histories[file] ??= git("log", "--format=%H %cs", "--", file)
    .split("\n")
    .filter(Boolean)
    .map((line) => line.split(" "))
    .map(([hash, day]) => ({ day, text: tryGit("show", `${hash}:./${file}`) ?? "" }));
  return histories[file];
}

// A route's last-edit day: its own files, and for a mixer guide its part of the shared file.
function lastEdit(route) {
  const files = sources[route];
  const slice = sliceFor(route);
  if (git("status", "--porcelain", "--", ...files)) return TODAY;
  let day = git("log", "-1", "--format=%cs", "--", ...files);
  if (slice) {
    if (guideSlice(readOr(slice.file), slice) !== guideSlice(tryGit("show", `HEAD:./${slice.file}`) ?? "", slice)) return TODAY;
    const sliceDay = lastSliceDay(historyOf(slice.file), slice);
    if (sliceDay && sliceDay > day) day = sliceDay;
  }
  return capDay(day, TODAY);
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
  const guides = guidesTouched(tryGit("show", `${base}:./lib/mixerGuides.ts`), readOr("lib/mixerGuides.ts"), Object.keys(sources));
  touched = [...new Set([...routesTouched(sources, changed.split("\n").filter(Boolean)), ...guides])].sort();
  before = parseDates(tryGit("show", `${base}:./lib/pageDates.ts`) ?? "");
}

// Dated from git: every route, or with a base the edited ones and any with no date yet.
const fresh = Object.fromEntries(
  Object.keys(sources).map((route) => [route, !touched || touched.includes(route) || !current[route] ? lastEdit(route) : current[route]]),
);

if (check) {
  const stale = staleRoutes({ touched, before, after: current, edited: fresh });
  if (stale.length) {
    console.error(`page-dates: this change edits ${stale.length} page(s) and leaves the date in lib/pageDates.ts behind:`);
    for (const route of stale) console.error(`  ${route}  ${current[route] ?? "no date"} (edited ${fresh[route]})`);
    console.error("Run in website/:  node scripts/page-dates.mjs --changed origin/main   (or the branch this one is based on)");
    console.error('and commit lib/pageDates.ts. That moves these pages\' dates only (the sitemap\'s lastmod and the guides\' "Last updated").');
    process.exit(1);
  }
  console.log(`page-dates: ${touched.length} edited page(s), none with its date left behind`);
  process.exit(0);
}

const dates = datesToWrite({ current, fresh, touched });
writeFileSync(OUT, renderDates(dates));
console.log(`page-dates: wrote ${Object.keys(dates).length} routes${touched ? `, ${touched.length} of them edited since ${baseRef}` : ""}`);
