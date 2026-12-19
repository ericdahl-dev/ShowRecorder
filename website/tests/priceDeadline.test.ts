import { readFileSync } from "node:fs";
import path from "node:path";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { PriceBanner, priceBannerLink } from "@/components/PriceBanner";
import { PriceText } from "@/components/PriceText";
import { APP_ROWS } from "@/lib/bestApp";
import { COMPARE_FAQS, ROWS } from "@/lib/compare";
import { X32_FAQS, XR18_FAQS } from "@/lib/mixerFaqs";
import {
  PRICE_BANNER_TEXT,
  PRICE_RAISED_CLASS,
  PRICE_RAISE_AT,
  PRICE_SWITCH_SCRIPT,
  PRO_LAUNCH_PRICE,
  PRO_PRICE,
  PRO_PRICE_TEXT,
  PRO_REGULAR_PRICE,
  isPriceRaised,
  priceCopy,
  proPrice,
  proPriceText,
  showPriceBanner,
} from "@/lib/price";
import { APP_STORE_CAMPAIGNS, APP_STORE_PROVIDER_TOKEN, APP_STORE_URL } from "@/lib/site";

// Pro goes from $4.99 to $9.99 on January 1, 2027 (Eric, 2026-12-19). The site is a static export and nothing deploys
// on the day, so the browser makes the switch: the banner shows until Dec 31, 2026, 11:59:59 PM US Pacific, and every
// price the pages show reads $9.99 from the same instant. In December Pacific is PST (UTC-8), so that instant is
// 2027-01-01T08:00:00Z. Every check here passes the clock in; Date is never stubbed.

const at = (iso: string) => Date.parse(iso);
const BEFORE = at("2026-12-19T18:00:00Z");
const ONE_MS_BEFORE = at("2027-01-01T07:59:59.999Z");
const CUTOFF = at("2027-01-01T08:00:00Z");
const ELEVEN_PM_PACIFIC = at("2027-01-01T07:00:00Z");
const ONE_AM_PACIFIC = at("2027-01-01T09:00:00Z");

describe("the cutoff", () => {
  it("is 2027-01-01T08:00:00Z, the end of Dec 31, 2026 in US Pacific (PST)", () => {
    expect(PRICE_RAISE_AT).toBe(CUTOFF);
    expect(new Date(PRICE_RAISE_AT).toISOString()).toBe("2027-01-01T08:00:00.000Z");
  });

  it("the prices are 4.99 before and 9.99 after", () => {
    expect(PRO_LAUNCH_PRICE).toBe("4.99");
    expect(PRO_REGULAR_PRICE).toBe("9.99");
  });

  it("the static price (structured data, llms.txt, meta) is still the launch price until a decision", () => {
    expect(PRO_PRICE).toBe(PRO_LAUNCH_PRICE);
    expect(PRO_PRICE_TEXT).toBe("$4.99");
  });
});

describe.each([
  ["2026-12-19, before the cutoff", BEFORE, false],
  ["07:00Z, 11 PM Pacific on Dec 31", ELEVEN_PM_PACIFIC, false],
  ["1 ms before the cutoff", ONE_MS_BEFORE, false],
  ["exactly at the cutoff", CUTOFF, true],
  ["09:00Z, 1 AM Pacific on Jan 1", ONE_AM_PACIFIC, true],
])("at %s", (_label, now, raised) => {
  it(raised ? "the price is $9.99" : "the price is $4.99", () => {
    expect(isPriceRaised(now)).toBe(raised);
    expect(proPrice(now)).toBe(raised ? "9.99" : "4.99");
    expect(proPriceText(now)).toBe(raised ? "$9.99" : "$4.99");
  });

  it(raised ? "the banner is hidden" : "the banner shows", () => {
    expect(showPriceBanner(now)).toBe(!raised);
  });

  it(raised ? "the pre-paint script marks the page raised" : "the pre-paint script leaves the page alone", () => {
    expect(runSwitchScript(now)).toBe(raised);
  });

  it("copy says the matching price, and no launch price after the cutoff", () => {
    const text = "Pro is a one-time purchase, at a launch price of $4.99, with a 14-day Trial.";
    expect(priceCopy(text, now)).toBe(
      raised
        ? "Pro is a one-time purchase of $9.99, with a 14-day Trial."
        : "Pro is a one-time purchase, at a launch price of $4.99, with a 14-day Trial.",
    );
  });
});

// The inline script in <head> sets the class before the first paint. It is run here with a fake document and a
// clock passed in, not the global Date.
function runSwitchScript(now: number): boolean {
  const classes = new Set<string>();
  const document = { documentElement: { classList: { add: (c: string) => classes.add(c) } } };
  const FakeDate = { now: () => now };
  new Function("document", "Date", PRICE_SWITCH_SCRIPT)(document, FakeDate);
  return classes.has(PRICE_RAISED_CLASS);
}

describe("priceCopy rewrites every way the site states the price", () => {
  const after = (s: string) => priceCopy(s, CUTOFF);
  const before = (s: string) => priceCopy(s, ONE_MS_BEFORE);

  it.each([
    ["Pro is a one-time purchase at a launch price of $4.99, and the Trial", "Pro is a one-time purchase at $9.99, and the Trial"],
    ["Pro is a one-time $4.99 at its launch price, with a 14-day Trial.", "Pro is a one-time $9.99 purchase, with a 14-day Trial."],
    ["Pro is a one-time $4.99 purchase at its launch price, with no subscription.", "Pro is a one-time $9.99 purchase, with no subscription."],
    ["Pro is a one-time in-app purchase, $4.99 in the US at its launch price.", "Pro is a one-time in-app purchase, $9.99 in the US."],
    ["At a launch price, shared with Family Sharing and across your devices", "Shared with Family Sharing and across your devices"],
    ["$4.99, once", "$9.99, once"],
    // The Pricing page's body (coordinator, 2026-12-19): no "launch" wording from the cutoff on.
    ["Pro is a one-time purchase, at a launch price of $4.99 in the US.", "Pro is a one-time purchase of $9.99 in the US."],
  ])("%s", (launch, regular) => {
    expect(before(launch)).toBe(launch);
    expect(after(launch)).toBe(regular);
  });

  it("leaves every shown string that states the price with no $4.99 and no launch price after the cutoff", () => {
    const shown = [
      ...ROWS.flatMap((r) => Object.values(r.cells)),
      ...COMPARE_FAQS.map((f) => f.a),
      ...XR18_FAQS.map((f) => f.a),
      ...X32_FAQS.map((f) => f.a),
      ...APP_ROWS.map((r) => r.price),
    ].filter((s) => s.includes(PRO_PRICE_TEXT) || /launch price/i.test(s));
    expect(shown.length).toBeGreaterThanOrEqual(5);
    for (const s of shown) {
      expect(after(s)).not.toContain("4.99");
      expect(after(s)).not.toMatch(/launch price/i);
      expect(after(s)).toContain("$9.99");
    }
  });
});

describe("the banner", () => {
  const html = renderToStaticMarkup(createElement(PriceBanner));
  const href = priceBannerLink();
  const params = new URL(href).searchParams;

  it("has the exact text", () => {
    expect(PRICE_BANNER_TEXT).toBe("ShowRecorder Pro goes from $4.99 to $9.99 on January 1. Get it now for $4.99.");
    expect(html).toContain(PRICE_BANNER_TEXT);
  });

  it("links to the App Store listing with ct=price-deadline, the site's pt and mt=8", () => {
    expect(APP_STORE_CAMPAIGNS).toContain("price-deadline");
    expect(href.startsWith(`${APP_STORE_URL}?`)).toBe(true);
    expect(params.get("ct")).toBe("price-deadline");
    expect(params.get("pt")).toBe(APP_STORE_PROVIDER_TOKEN);
    expect(params.get("mt")).toBe("8");
    expect(html).toContain(`href="${href.replace(/&/g, "&amp;")}"`);
  });

  it("is marked so the raised class hides it", () => {
    expect(html).toContain('class="price-banner"');
  });
});

describe("PriceText", () => {
  it("renders both prices, the launch one shown and the regular one for the raised class to reveal", () => {
    const html = renderToStaticMarkup(createElement(PriceText, { text: "Pro is $4.99, once" }));
    expect(html).toBe(
      'Pro is <span data-pro-price="launch">$4.99</span><span data-pro-price="regular">$9.99</span>, once',
    );
  });

  it("renders text with no price unchanged", () => {
    expect(renderToStaticMarkup(createElement(PriceText, { text: "Free" }))).toBe("Free");
  });
});

describe("the page wiring", () => {
  const ROOT = path.resolve(__dirname, "..");
  const read = (f: string) => readFileSync(path.join(ROOT, f), "utf8");

  it("the layout runs the switch script in <head> and shows the banner on every page", () => {
    const layout = read("app/layout.tsx");
    expect(layout).toContain("PRICE_SWITCH_SCRIPT");
    expect(read("components/Header.tsx")).toContain("<PriceBanner />");
  });

  it("keeps Skip to content as the first tab stop, before the banner link", () => {
    const header = read("components/Header.tsx");
    expect(header.indexOf('className="skip-link"')).toBeGreaterThan(-1);
    expect(header.indexOf('className="skip-link"')).toBeLessThan(header.indexOf("<PriceBanner />"));
  });

  it("the CSS hides the banner and swaps the prices under the raised class", () => {
    const css = read("app/globals.css");
    expect(css).toMatch(/:root\.pro-price-raised \.price-banner\s*\{[^}]*display:\s*none/);
    expect(css).toMatch(/:root\.pro-price-raised \[data-pro-price="launch"\]\s*\{[^}]*display:\s*none/);
    expect(css).toMatch(/\[data-pro-price="regular"\]\s*\{[^}]*display:\s*none/);
  });

  it.each([
    "app/page.tsx",
    "app/features/page.tsx",
    "app/compare/page.tsx",
    "app/docs/pricing/page.mdx",
    "app/mixers/x32/content.mdx",
    "app/mixers/xr18/content.mdx",
    "components/MixerFaq.tsx",
    "components/BestAppTable.tsx",
  ])("%s shows the price through PriceText", (f) => {
    expect(read(f)).toContain("<PriceText");
  });
});
