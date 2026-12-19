import { trackAttrs } from "@/lib/analytics";
import { PRICE_BANNER_TEXT } from "@/lib/price";
import { APP_STORE_URL, appStoreLink } from "@/lib/site";

// The App Store link in the banner, tagged ct=price-deadline so App Analytics counts the downloads it sends.
export function priceBannerLink(): string {
  return appStoreLink("price-deadline") ?? APP_STORE_URL ?? "/docs/pricing";
}

// The slim banner at the top of every page until Pro's price goes up (lib/price.ts). It is in the static HTML, so a
// visitor before the cutoff gets it in the first paint with nothing moving; from the cutoff on, the class the head
// script puts on <html> hides it before the first paint (app/globals.css, "Pro price banner").
export function PriceBanner() {
  return (
    <p className="price-banner">
      <a className="price-banner__link" href={priceBannerLink()} {...trackAttrs("app_store_clicked", "price_banner")}>
        {PRICE_BANNER_TEXT}
      </a>
    </p>
  );
}
