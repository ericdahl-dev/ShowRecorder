import { readFileSync } from "node:fs";
import path from "node:path";
import type { Metadata } from "next";
import { metadata as layoutMetadata } from "@/app/layout";
import { PAGES, pageMetadata } from "@/lib/metadata";

// The <title> a visitor's tab and a search result show, for the pages whose titles Eric picked by hand (2026-12-03).
// Each was too long to show in full in a search result. The test resolves the title the way Next does: a page's
// `absolute` title is used as it is, and a plain string goes through the layout's "%s - ShowRecorder" template, so a
// page can never end up with the suffix twice or lose it by accident.

const ROOT = path.resolve(__dirname, "..");

type Info = { path: string; title: string; description: string };

// The page's metadata, read from its source as tests/metadata.test.ts does: PAGES.<key> or an inline object.
function metadataOf(route: string): Metadata {
  const source = readFileSync(path.join(ROOT, "app", ...route.split("/").filter(Boolean), "page.tsx"), "utf8");
  const byKey = source.match(/export const metadata = pageMetadata\(PAGES\.(\w+)\)/);
  if (byKey) return pageMetadata((PAGES as Record<string, Info>)[byKey[1]]);
  const inline = source.match(
    /export const metadata = pageMetadata\(\{\s*path: "([^"]+)",\s*title: "([^"]+)",\s*description: "([^"]+)",\s*\}\)/,
  );
  if (!inline) throw new Error(`${route} does not set its metadata with pageMetadata()`);
  return pageMetadata({ path: inline[1], title: inline[2], description: inline[3] });
}

// The final <title> string: Next's rule for a page title under the root layout's template.
function renderedTitle(page: Metadata): string {
  const layoutTitle = layoutMetadata.title;
  const template = layoutTitle && typeof layoutTitle === "object" && "template" in layoutTitle ? layoutTitle.template : null;
  const title = page.title;
  if (title && typeof title === "object" && "absolute" in title) return title.absolute;
  if (typeof title === "string") return template ? template.replace("%s", title) : title;
  throw new Error("the page has no title");
}

const PICKED = [
  ["/guides/best-app-record-digital-mixer-iphone", "Best iPhone app to multitrack record a digital mixer"],
  ["/compare", "ShowRecorder vs Manytrack, Reaper, X-Live and Auria"],
  ["/guides/record/zoom-l12", "Zoom L-12 and L-20 multitrack recording - ShowRecorder"],
  ["/changelog", "What's new in ShowRecorder"],
] as const;

describe("the hand-picked page titles", () => {
  it("the layout adds ' - ShowRecorder' to a plain title", () => {
    expect(renderedTitle({ title: "Support" })).toBe("Support - ShowRecorder");
  });

  it.each(PICKED)("%s renders <title> as exactly '%s'", (route, title) => {
    expect(renderedTitle(metadataOf(route))).toBe(title);
  });

  it.each(PICKED)("%s uses the same string for og:title and twitter:title", (route, title) => {
    const meta = metadataOf(route);
    expect(meta.openGraph?.title).toBe(title);
    expect(meta.twitter?.title).toBe(title);
  });

  it("the L-12 title ends with ' - ShowRecorder' once", () => {
    expect(renderedTitle(metadataOf("/guides/record/zoom-l12")).match(/ - ShowRecorder/g)).toHaveLength(1);
  });
});
