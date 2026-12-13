import { readFileSync } from "node:fs";
import path from "node:path";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import FeaturesPage from "@/app/features/page";
import { RelatedMixers } from "@/components/RelatedMixers";
import { considering, worksNow } from "@/lib/mixers";
import { GUIDES_HUB, MIXER_GUIDES, familyOf, guideBySlug, guideFamilies, guideName, makerOf } from "@/lib/mixerGuides";

// Links between the guides (audit 2026-12-12, item 4): most guides had a single internal link, from the hub. Each
// guide now ends with a "Related mixers" block built from MIXER_GUIDES, grouped by family, and /features links the
// guides of the mixers it names.

const ROOT = path.resolve(__dirname, "..");
const shell = (slug: string) => readFileSync(path.join(ROOT, "app", "guides", "record", slug, "page.tsx"), "utf8");
const html = (slug: string) => renderToStaticMarkup(createElement(RelatedMixers, { slug }));
const hrefs = (markup: string) => [...markup.matchAll(/href="([^"]+)"/g)].map((m) => m[1]);

describe("guide families", () => {
  it("puts the Behringer and Midas mixers in one family, and every other maker in its own", () => {
    expect(familyOf(guideBySlug("x32")!)).toBe("Behringer and Midas");
    expect(familyOf(guideBySlug("m32")!)).toBe("Behringer and Midas");
    expect(familyOf(guideBySlug("ah-sq")!)).toBe("Allen & Heath");
    expect(familyOf(guideBySlug("zoom-l12")!)).toBe("Zoom");
  });

  it("lists every guide once, in MIXER_GUIDES order within a family", () => {
    const all = guideFamilies().flatMap((f) => f.guides.map((g) => g.slug));
    expect([...all].sort()).toEqual(MIXER_GUIDES.map((g) => g.slug).sort());
    for (const f of guideFamilies()) {
      const order = f.guides.map((g) => MIXER_GUIDES.indexOf(g));
      expect(order).toEqual([...order].sort((a, b) => a - b));
    }
  });

  it("names each guide with its maker and short name", () => {
    expect(guideName(guideBySlug("wing")!)).toBe("Behringer WING");
    expect(guideName(guideBySlug("ah-sq")!)).toBe("Allen & Heath SQ");
    // The MR12 is a Midas, so this guide's link names both makers, as its full name does.
    expect(guideName(guideBySlug("xr12-xr16-mr12")!)).toBe("Behringer XR12, XR16 or Midas MR12");
    for (const g of MIXER_GUIDES) expect(guideName(g).startsWith(makerOf(g))).toBe(true);
  });
});

describe.each(MIXER_GUIDES)("the $slug guide's related mixers", (guide) => {
  const markup = html(guide.slug);
  const links = hrefs(markup);

  it("is in the guide's page, after its questions", () => {
    const src = shell(guide.slug);
    expect(src).toContain(`<RelatedMixers slug="${guide.slug}" />`);
    expect(src.indexOf("<RelatedMixers")).toBeGreaterThan(src.indexOf("<MixerFaq"));
  });

  it("links every other guide once, never its own page, and the hub", () => {
    expect(markup).toContain(">Related mixers</h2>");
    expect(links).not.toContain(guide.path);
    expect([...links.filter((l) => l !== GUIDES_HUB)].sort()).toEqual(
      MIXER_GUIDES.filter((g) => g !== guide).map((g) => g.path).sort(),
    );
    expect(links).toContain(GUIDES_HUB);
  });

  it("lists its own family first, with each mixer's full name as the link text", () => {
    const own = MIXER_GUIDES.filter((g) => g !== guide && familyOf(g) === familyOf(guide));
    for (const g of own) expect(markup).toContain(`href="${g.path}">${guideName(g).replace(/&/g, "&amp;")}</a>`);
    if (own.length) expect(markup.indexOf(own[0].path)).toBeLessThan(markup.indexOf("Other makers"));
  });
});

describe("/features links the guides of the mixers it names", () => {
  const markup = renderToStaticMarkup(createElement(FeaturesPage));

  it("gives each guide slug it names a real guide", () => {
    for (const m of [...worksNow, ...considering]) for (const s of m.guides ?? []) expect(guideBySlug(s), s).toBeDefined();
  });

  it("links the XR18, X32 and M32 guides from the works-now cards", () => {
    for (const s of ["xr18", "x32", "m32"]) expect(markup).toContain(`href="/guides/record/${s}"`);
  });

  it("links the guides of the mixers being looked at, without calling them supported", () => {
    for (const s of ["wing", "qu", "ah-sq", "ah-cq", "presonus-studiolive-iii", "mackie-dl32s", "mackie-dl32r", "yamaha-tf", "yamaha-dm3", "ui24r"]) {
      expect(markup).toContain(`href="/guides/record/${s}"`);
    }
    expect(markup).toMatch(/how that mixer records today without ShowRecorder/);
  });
});
