// Pro's price in the US: the one place it is written. The pages, the structured data and llms.txt all read it (through
// lib/site.ts), so a price change is an edit here (docs/app-store/app-store-connect-steps.md).
// It has its own file, with no imports, because lib/docs.ts needs it and lib/site.ts imports lib/docs.ts.
//
// Pro goes from its launch price, $4.99, to $9.99 on January 1, 2027 (Eric, 2026-12-19). The site is a static export
// and nothing deploys on the day, so the browser makes the switch:
// - PRICE_SWITCH_SCRIPT runs inline in <head>, before the first paint, and puts PRICE_RAISED_CLASS on <html> from
//   PRICE_RAISE_AT on.
// - The banner (components/PriceBanner.tsx) is in the static HTML, so the visitors before the cutoff see it with no
//   layout shift; the class hides it.
// - Every price a page shows goes through components/PriceText.tsx, which writes both wordings; the class picks one.
// - Text that is fixed in the static files (the structured data, llms.txt, meta descriptions) still reads PRO_PRICE,
//   the launch price, until a decision on them.

export const PRO_LAUNCH_PRICE = "4.99";
export const PRO_REGULAR_PRICE = "9.99";

// The end of Dec 31, 2026 in US Pacific. December is PST (UTC-8), so 11:59:59 PM there is 07:59:59Z on Jan 1.
export const PRICE_RAISE_AT = Date.UTC(2027, 0, 1, 8, 0, 0);

// PRO_PRICE is the schema.org number; PRO_PRICE_TEXT is for copy. Both are the price in the static files.
export const PRO_PRICE = PRO_LAUNCH_PRICE;
export const PRO_PRICE_TEXT = `$${PRO_PRICE}`;
const REGULAR_TEXT = `$${PRO_REGULAR_PRICE}`;

export function isPriceRaised(now: number): boolean {
  return now >= PRICE_RAISE_AT;
}

export function proPrice(now: number): string {
  return isPriceRaised(now) ? PRO_REGULAR_PRICE : PRO_LAUNCH_PRICE;
}

export function proPriceText(now: number): string {
  return `$${proPrice(now)}`;
}

export function showPriceBanner(now: number): boolean {
  return !isPriceRaised(now);
}

export const PRICE_BANNER_TEXT = `ShowRecorder Pro goes from ${PRO_PRICE_TEXT} to ${REGULAR_TEXT} on January 1. Get it now for ${PRO_PRICE_TEXT}.`;

// The class on <html> from the cutoff on, and the script that sets it before the first paint. Date.now() is read in
// the browser; the tests run the script with their own clock.
export const PRICE_RAISED_CLASS = "pro-price-raised";
export const PRICE_SWITCH_SCRIPT = `if(Date.now()>=${PRICE_RAISE_AT})document.documentElement.classList.add(${JSON.stringify(PRICE_RAISED_CLASS)});`;

// Each way the copy states the price, with its wording before and after the cutoff, longest first. After the cutoff
// "launch price" goes too, since $9.99 is not one.
const PHRASES: readonly { launch: string; regular: string }[] = [
  { launch: `purchase, at a launch price of ${PRO_PRICE_TEXT}`, regular: `purchase of ${REGULAR_TEXT}` },
  { launch: `at a launch price of ${PRO_PRICE_TEXT}`, regular: `at ${REGULAR_TEXT}` },
  { launch: `${PRO_PRICE_TEXT} in the US at its launch price`, regular: `${REGULAR_TEXT} in the US` },
  { launch: `${PRO_PRICE_TEXT} purchase at its launch price`, regular: `${REGULAR_TEXT} purchase` },
  { launch: `${PRO_PRICE_TEXT} at its launch price`, regular: `${REGULAR_TEXT} purchase` },
  { launch: "At a launch price, shared", regular: "Shared" },
  { launch: PRO_PRICE_TEXT, regular: REGULAR_TEXT },
];

export type PriceSegment = string | { launch: string; regular: string };

// A line of copy, split into plain text and the parts that change at the cutoff.
export function priceSegments(text: string): PriceSegment[] {
  const out: PriceSegment[] = [];
  let rest = text;
  while (rest) {
    let best: { index: number; phrase: (typeof PHRASES)[number] } | null = null;
    for (const phrase of PHRASES) {
      const index = rest.indexOf(phrase.launch);
      if (index >= 0 && (!best || index < best.index)) best = { index, phrase };
    }
    if (!best) {
      out.push(rest);
      break;
    }
    if (best.index > 0) out.push(rest.slice(0, best.index));
    out.push(best.phrase);
    rest = rest.slice(best.index + best.phrase.launch.length);
  }
  return out;
}

// A line of copy as it reads at `now`.
export function priceCopy(text: string, now: number): string {
  const raised = isPriceRaised(now);
  return priceSegments(text)
    .map((s) => (typeof s === "string" ? s : raised ? s.regular : s.launch))
    .join("");
}
