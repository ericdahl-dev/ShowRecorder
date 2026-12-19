import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { COMPARE_FAQS } from "@/lib/compare";
import { DOCS } from "@/lib/docs";
import { llmsFullTxt, llmsTxt } from "@/lib/llms";
import { X32_FAQS, XR18_FAQS } from "@/lib/mixerFaqs";
import * as price from "@/lib/price";
import { pageMetadata } from "@/lib/metadata";
import { APP_STORE_CAMPAIGNS, PRO_PRICE, PRO_PRICE_TEXT } from "@/lib/site";
import { faqPageJsonLd, softwareApplicationJsonLd } from "@/lib/structuredData";

// Pro went from its launch price, $4.99, to $9.99 on January 1, 2027 (Eric, 2026-12-19). Until then the browser made
// the switch; from the cutoff the site just says $9.99, with no banner, no head script and no launch wording. The one
// place the old price stays is the changelog's note on an old release.

const ROOT = path.resolve(__dirname, "..");
const SOURCES = ["app", "components", "lib", "mdx-components.tsx"];
const read = (f: string) => readFileSync(path.join(ROOT, f), "utf8");

function files(p: string): string[] {
  const full = path.join(ROOT, p);
  if (statSync(full).isFile()) return [p];
  return readdirSync(full).flatMap((name) => files(path.join(p, name)));
}

const OLD = /(?<![\d.])4\.99|launch price/i;

describe("Pro is $9.99", () => {
  it("is the one price, as text and as the schema number", () => {
    expect(PRO_PRICE).toBe("9.99");
    expect(PRO_PRICE_TEXT).toBe("$9.99");
  });

  it("has no launch price, cutoff or switch left in lib/price.ts", () => {
    for (const name of ["PRO_LAUNCH_PRICE", "PRO_REGULAR_PRICE", "PRICE_RAISE_AT", "PRICE_SWITCH_SCRIPT", "PRICE_BANNER_TEXT", "priceCopy", "isPriceRaised"]) {
      expect(price, name).not.toHaveProperty(name);
    }
  });
});

describe("the static outputs say $9.99 and no launch price", () => {
  it('never says "a one-time $9.99" without the noun "purchase"', () => {
    for (const f of ["app/features/page.tsx", "lib/compare.ts"]) {
      expect(read(f), f).not.toMatch(/one-time (\$\{PRO_PRICE_TEXT\}|\{PRO_PRICE_TEXT\})(?! purchase)/);
    }
    expect(llmsFullTxt()).not.toMatch(/one-time \$9\.99(?! purchase)/);
  });

  it("the JSON-LD Pro offer is 9.99, one time, without 'launch price'", () => {
    const data = softwareApplicationJsonLd();
    const pro = data.offers.find((o) => o.name === "Pro");
    expect(pro?.price).toBe("9.99");
    expect(pro?.description).toMatch(/^One-time/);
    expect(JSON.stringify(data)).not.toMatch(OLD);
  });

  it("the FAQPage JSON-LD (home, /compare, /mixers/x32, /mixers/xr18) has no old price", () => {
    for (const faqs of [XR18_FAQS, X32_FAQS, COMPARE_FAQS]) {
      expect(JSON.stringify(faqPageJsonLd(faqs))).not.toMatch(OLD);
    }
    expect([...XR18_FAQS, ...X32_FAQS].some((f) => f.a.includes("$9.99"))).toBe(true);
  });

  it("llms.txt and llms-full.txt say $9.99 and no launch price", () => {
    // llms-full.txt lists every release, so it carries the changelog's note on the old one: the one allowed line.
    const full = llmsFullTxt().replace("Pro shows its launch price.", "");
    for (const text of [llmsTxt(), full]) {
      expect(text).toContain("$9.99");
      expect(text).not.toMatch(OLD);
    }
  });

  it("the /docs/pricing meta, Open Graph and Twitter descriptions have no launch price", () => {
    const pricing = DOCS.find((d) => d.slug === "pricing")!;
    expect(pricing.description).not.toMatch(OLD);
    const line = read("app/docs/pricing/page.mdx")
      .split("\n")
      .find((l) => l.includes("description:"))!;
    expect(line).not.toMatch(OLD);
    const meta = pageMetadata({ path: "/docs/pricing", title: "Pricing", description: pricing.description });
    expect(JSON.stringify(meta)).not.toMatch(OLD);
  });

  it("no source file shows $4.99 or 'launch price', except the changelog's note on an old release", () => {
    const hits = SOURCES.flatMap(files)
      .filter((f) => /\.(tsx?|mdx?)$/.test(f))
      .filter((f) => f !== path.join("lib", "changelog.ts"))
      .filter((f) => OLD.test(read(f)));
    expect(hits).toEqual([]);
    expect(read("lib/changelog.ts")).toContain("Pro shows its launch price.");
  });
});

describe("the banner and the switch are gone", () => {
  it("has no banner or PriceText component", () => {
    expect(existsSync(path.join(ROOT, "components/PriceBanner.tsx"))).toBe(false);
    expect(existsSync(path.join(ROOT, "components/PriceText.tsx"))).toBe(false);
  });

  it("the layout, the header and the CSS no longer mention them", () => {
    expect(read("app/layout.tsx")).not.toMatch(/PRICE_SWITCH_SCRIPT|pro-price-raised/);
    expect(read("components/Header.tsx")).not.toMatch(/PriceBanner/);
    expect(read("app/globals.css")).not.toMatch(/price-banner|pro-price-raised|data-pro-price/);
  });

  it("leaves the header height to the kit, with Skip to content still in the header", () => {
    expect(read("app/globals.css")).not.toMatch(/--nav:\s*calc\(/);
    expect(read("components/Header.tsx")).toContain('className="skip-link"');
  });

  it("keeps price-deadline in the App Store campaigns, for the downloads it counted", () => {
    expect(APP_STORE_CAMPAIGNS).toContain("price-deadline");
  });
});
