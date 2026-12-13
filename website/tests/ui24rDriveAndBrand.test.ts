import { readFileSync } from "node:fs";
import path from "node:path";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { GuideJsonLd } from "@/components/GuideJsonLd";
import { UI24R_GUIDE_FAQS } from "@/lib/mixerGuides";
import { webSiteJsonLd } from "@/lib/structuredData";

// Audit 2026-12-12, items 5 and 7: the Ui24R guide answers the USB drive queries just off page one, and the home page
// tells search engines the site's name and its other spelling.

const ROOT = path.resolve(__dirname, "..");
const read = (...p: string[]) => readFileSync(path.join(ROOT, ...p), "utf8");

describe("the Ui24R guide's USB drive questions", () => {
  const faq = (q: string) => UI24R_GUIDE_FAQS.find((f) => f.q === q);

  // Facts: docs/research/mixer-recording/soundcraft-ui24r.md section 3 (the manual and Harman's FAQ).
  it("says how to multitrack record to a USB drive: 22 tracks, FAT32, 32 GB or less, 25 MB/s", () => {
    const a = faq("How do I multitrack record a Ui24R to a USB drive?")?.a ?? "";
    for (const fact of ["MEDIA - REC", "up to 22 tracks", "FAT32", "32 GB or less", "25 MB/s", "USB 3.0", "SD or microSD"]) {
      expect(a).toContain(fact);
    }
  });

  it("says what format the drive needs", () => {
    const a = faq("What format does a USB drive need for the Ui24R?")?.a ?? "";
    expect(a).toMatch(/^FAT32 only, 32 GB or less/);
    expect(a).toContain("25 MB/s");
  });

  it("puts both in the guide's FAQPage data", () => {
    const ld = renderToStaticMarkup(createElement(GuideJsonLd, { slug: "ui24r" }));
    expect(ld).toContain("How do I multitrack record a Ui24R to a USB drive?");
    expect(ld).toContain("What format does a USB drive need for the Ui24R?");
  });
});

describe("the home page's WebSite data", () => {
  it("names the site ShowRecorder, with 'Show Recorder' as its other name, at the home URL", () => {
    expect(webSiteJsonLd()).toEqual({
      "@context": "https://schema.org",
      "@type": "WebSite",
      name: "ShowRecorder",
      alternateName: ["Show Recorder"],
      url: "https://showrecorder.app/",
    });
  });

  it("is on the home page, as valid JSON", () => {
    const src = read("app", "page.tsx");
    expect(src).toContain("jsonLdScript(webSiteJsonLd())");
    expect(JSON.parse(JSON.stringify(webSiteJsonLd()))["@type"]).toBe("WebSite");
  });

  it("is on no other page", () => {
    for (const file of ["features/page.tsx", "mixers/x32/page.tsx", "mixers/xr18/page.tsx", "guides/record/page.tsx"]) {
      expect(read("app", ...file.split("/"))).not.toContain("webSiteJsonLd");
    }
  });
});
