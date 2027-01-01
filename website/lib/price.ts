// Pro's price in the US: the one place it is written. The pages, the structured data and llms.txt all read it (through
// lib/site.ts), so a price change is an edit here (docs/app-store/app-store-connect-steps.md).
// It has its own file, with no imports, because lib/docs.ts needs it and lib/site.ts imports lib/docs.ts.
//
// Pro cost less at launch and is $9.99 from January 1, 2027 (Eric, 2026-12-19). The site is a static export, so the
// price is plain text everywhere: no banner, no switch in the browser. The App Store campaign "price-deadline" stays
// in lib/site.ts, for the downloads the banner counted.

// PRO_PRICE is the schema.org number; PRO_PRICE_TEXT is for copy.
export const PRO_PRICE = "9.99";
export const PRO_PRICE_TEXT = `$${PRO_PRICE}`;
