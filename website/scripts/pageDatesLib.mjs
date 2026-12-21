// Helpers for scripts/page-dates.mjs, kept apart so tests can import them without writing lib/pageDates.ts.
import { readdirSync, statSync } from "node:fs";
import path from "node:path";

// The day of `date` in the build machine's own time zone, as YYYY-MM-DD. toISOString() would give the UTC day, which
// in the evening in the Americas is already tomorrow (a guide edited on 2026-11-06 showed 2026-11-07).
export function localDay(date) {
  const pad = (n) => String(n).padStart(2, "0");
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
}

// A page's date, never later than the build day: a commit made in a time zone ahead of the build machine's could
// otherwise date a page in the future.
export function capDay(day, today) {
  return day > today ? today : day;
}

// The lib/ files whose text a page shows, by route.
const EXTRA = {
  "/": ["lib/features.ts", "lib/mixers.ts"],
  "/features": ["lib/features.ts", "lib/mixers.ts"],
  "/compare": ["lib/compare.ts"],
  "/changelog": ["lib/changelog.ts"],
  "/mixers/xr18": ["lib/mixerFaqs.ts"],
  "/mixers/mr18": ["lib/mixerFaqs.ts"],
  "/mixers/x32": ["lib/mixerFaqs.ts"],
  "/docs": ["lib/docs.ts"],
  "/guides/record": ["lib/mixerGuides.ts"],
  "/guides/best-app-record-digital-mixer-iphone": ["lib/bestApp.ts"],
};

const extraFor = (route) => EXTRA[route] ?? [];

// The mixer recording guides keep their entries and questions in one file, lib/mixerGuides.ts. A guide's date follows
// its own part of that file (its entry in MIXER_GUIDES and the lists the entry names), not the whole file: an edit to
// one guide's entry once moved all 20 guides' dates. A guide with no entry names its lists here.
const GUIDES_FILE = "lib/mixerGuides.ts";
const GUIDE_PREFIX = "/guides/record/";
const SLICE_NAMES = { "/guides/record/pre-or-post-fader": ["TAP_POINT_FAQS"] };

// Which part of lib/mixerGuides.ts a route shows: null for every page but a mixer guide.
export function sliceFor(route) {
  if (!route.startsWith(GUIDE_PREFIX)) return null;
  const names = SLICE_NAMES[route] ?? [];
  return { file: GUIDES_FILE, slug: names.length ? null : route.slice(GUIDE_PREFIX.length), names };
}

// A top-level `export const NAME ... = [ ... ];` (or `{ ... };`, or one line) in `text`, or "" when there is none.
function namedBlock(text, name) {
  const start = text.search(new RegExp(`^export const ${name}\\b`, "m"));
  if (start < 0) return "";
  const rest = text.slice(start);
  const firstLine = rest.slice(0, rest.indexOf("\n") + 1 || rest.length);
  if (/;\s*$/.test(firstLine)) return firstLine;
  const end = rest.search(/^[\]}].*;$/m);
  return end < 0 ? rest : rest.slice(0, rest.indexOf("\n", end) + 1 || rest.length);
}

// The text of one guide's part of the file: its entry (by `slug`) and each list the entry or `names` names. Null when
// the file holds none of it.
export function guideSlice(text, { slug, names }) {
  let entry = "";
  if (slug) {
    // The entry opens at the `  {` above its slug line; a comment may sit between the two.
    const at = text.indexOf(`\n    slug: ${JSON.stringify(slug)},\n`);
    const start = at < 0 ? -1 : text.lastIndexOf("\n  {\n", at) + 1;
    if (start < 1) return null;
    const end = text.indexOf("\n  },\n", start);
    entry = end < 0 ? text.slice(start) : text.slice(start, end + 6);
  }
  const named = [...new Set([...names, ...(entry.match(/\b[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+\b/g) ?? [])])];
  const out = entry + named.map((name) => namedBlock(text, name)).join("");
  return out || null;
}

// The day of the newest change to a guide's part. `history` is the file at each commit that changed it, newest first,
// as { day, text }. Null with no history.
export function lastSliceDay(history, slice) {
  for (let i = 0; i < history.length; i++) {
    const older = history[i + 1];
    if (!older || guideSlice(history[i].text, slice) !== guideSlice(older.text, slice)) return history[i].day;
  }
  return null;
}

// Of `routes`, the mixer guides whose part differs between two copies of the file, sorted.
export function guidesTouched(beforeText, afterText, routes) {
  return routes
    .filter((route) => {
      const slice = sliceFor(route);
      return slice && guideSlice(beforeText ?? "", slice) !== guideSlice(afterText ?? "", slice);
    })
    .sort();
}

// Each page directory and the files in it (not the pages below it).
function pages(dir) {
  const names = readdirSync(dir);
  const here = names.some((n) => /^page\.(tsx|mdx)$/.test(n))
    ? [{ dir, files: names.filter((n) => /\.(tsx|mdx)$/.test(n) && statSync(path.join(dir, n)).isFile()) }]
    : [];
  return here.concat(names.filter((n) => statSync(path.join(dir, n)).isDirectory()).flatMap((n) => pages(path.join(dir, n))));
}

// Every route of the site in `root` (the website folder) and the files that make up its page, as paths from `root`
// with forward slashes, the way git prints them.
export function sourcesByRoute(root) {
  const app = path.join(root, "app");
  const slashed = (p) => p.split(path.sep).join("/");
  const out = {};
  for (const { dir, files } of pages(app)) {
    const rel = path.relative(app, dir);
    const route = rel ? `/${slashed(rel)}` : "/";
    // The home page's own files only: app/ also holds the layout, which every page shares.
    const own = route === "/" ? ["page.tsx", "home.css"] : files;
    out[route] = own.map((f) => slashed(path.relative(root, path.join(dir, f)))).concat(extraFor(route));
  }
  return out;
}

// The routes with a source among the `changed` paths, sorted.
export function routesTouched(sources, changed) {
  const set = new Set(changed);
  return Object.keys(sources)
    .filter((route) => sources[route].some((f) => set.has(f)))
    .sort();
}

// Of the routes a change touched, those whose date it left behind. `before` and `after` are the dates in
// lib/pageDates.ts at the change's base and with the change; `edited` is each touched route's last-edit day from git.
// A date passes when the change moved it forward, or when it is already the edit day (a second change to a page on
// one day). The first rule compares only the two copies of the file, so a rebase or a squash merge, which give the
// same edit a later commit day, cannot fail a change that passed.
export function staleRoutes({ touched, before, after, edited }) {
  return touched.filter((route) => {
    const day = after[route];
    if (!day) return true;
    return !(!before[route] || day > before[route] || day >= edited[route]);
  });
}

// The dates to write: `fresh` (from git) for the `touched` routes and for a page with no date yet, the `current` date
// for every other page, and nothing for a page that is gone. `touched` null writes every page's fresh date.
export function datesToWrite({ current, fresh, touched }) {
  if (!touched) return { ...fresh };
  const set = new Set(touched);
  return Object.fromEntries(Object.keys(fresh).map((route) => [route, set.has(route) ? fresh[route] : (current[route] ?? fresh[route])]));
}

// The text of lib/pageDates.ts for these dates, and the dates read back from that text.
export function renderDates(dates) {
  const lines = Object.keys(dates)
    .sort()
    .map((r) => `  ${JSON.stringify(r)}: ${JSON.stringify(dates[r])},`);
  return (
    `// Written by scripts/page-dates.mjs from git history: each route's last-edit date, for the sitemap's lastmod and\n` +
    `// the guides' "Last updated" line. \`yarn build\` moves the dates of the pages a branch edits: commit the file with\n` +
    `// the page change. CI's "Page dates" check fails a pull request that leaves an edited page at its old date\n` +
    `// (website/README.md, "Page dates").\n` +
    `export const PAGE_DATES: Record<string, string> = {\n${lines.join("\n")}\n};\n`
  );
}

export function parseDates(text) {
  return Object.fromEntries([...text.matchAll(/^\s*("[^"]+"): ("\d{4}-\d{2}-\d{2}"),$/gm)].map((m) => [JSON.parse(m[1]), JSON.parse(m[2])]));
}
