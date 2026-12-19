import type { Metadata, Viewport } from "next";
import Script from "next/script";
import { Header } from "@/components/Header";
import { postCampaignScript } from "@/lib/adCampaign";
import { OG_IMAGE, PAGES } from "@/lib/metadata";
import { APP_STORE_ID, SITE_NAME, SITE_URL } from "@/lib/site";
import { THEME_SCRIPT } from "@/lib/theme";
import { PRICE_SWITCH_SCRIPT } from "@/lib/price";
import { posthogInitScript } from "@/lib/analytics";
import { errorReportingScript } from "@/lib/errors";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import path from "node:path";

// Defaults for every page. Each page also sets its own title, description, canonical, Open Graph
// and Twitter card with pageMetadata() (lib/metadata.ts), which repeats the OG image, because a
// page's openGraph replaces the layout's rather than merging with it.
export const metadata: Metadata = {
  metadataBase: new URL(SITE_URL),
  title: {
    default: PAGES.home.title,
    template: `%s - ${SITE_NAME}`,
  },
  description: PAGES.home.description,
  applicationName: SITE_NAME,
  openGraph: {
    siteName: SITE_NAME,
    type: "website",
    url: "/",
    title: PAGES.home.title,
    description: PAGES.home.description,
    images: [OG_IMAGE],
  },
  twitter: {
    card: "summary_large_image",
    title: PAGES.home.title,
    description: PAGES.home.description,
    images: [{ url: OG_IMAGE.url, alt: OG_IMAGE.alt }],
  },
  // Safari on iPhone and iPad shows a "Get the app" banner.
  itunes: { appId: APP_STORE_ID },
  // The taste kit's page declaration (its checker reads these): a software page.
  other: { "site-kind": "software", "page-type": "software" },
};

export const viewport: Viewport = {
  // The site is Dark by default; the light theme is a choice in the header.
  themeColor: "#0e1013",
  colorScheme: "dark light",
};

// The design system is the taste kit's (public/assets, copied unchanged from the design-taste-frontend skill): its tokens,
// grid, sections, buttons, nav, cards and motion. Its files load as plain files. The palette is the app's own colors,
// laid out like soundcheckplayer.app's (the same near-black, surfaces and light band), with one difference: the
// accent and action are the record red, #ff453a, the red of the app icon and of the record button in Dark (iOS's
// system red), where SoundcheckPlayer has its play green. On the near-black, red with near-black ink is 5.6:1. The
// light theme (the header's sun button, the app's Sunlight look) uses #d70015, iOS's higher-contrast system red,
// with white ink: 5.4:1. Outfit, the face both sites share, is served from this site (public/fonts, OFL), so no font
// request goes to another company and the CSP needs no change.
export const KIT_CSS = [
  "/assets/system.css",
  "/assets/ui/base.css",
  "/assets/ui/cards.css",
  "/assets/motion/motion.css",
  "/assets/backgrounds/backgrounds.css",
  "/assets/layout/layout.css",
  "/assets/icons/icon.css",
];

// The site's own CSS, public/site.css, built from app/globals.css and app/home.css by scripts/site-css.mjs and linked
// after the kit's stylesheets so it wins at equal weight. The version is a hash of its sources, for caching.
const PAGE_CSS_VERSION = createHash("sha256")
  .update(["globals.css", "home.css"].map((file) => readFileSync(path.join(process.cwd(), "app", file), "utf8")).join("\n"))
  .digest("hex")
  .slice(0, 10);

const PALETTE = `
@font-face { font-family: "Outfit"; font-style: normal; font-weight: 400 600; font-display: swap;
  src: url("/fonts/outfit-latin.woff2") format("woff2"); }
:root {
  --p-bg: #0e1013; --p-surface: #171a20; --p-ink: #f2f4f6; --p-muted: #a9adb6;
  --p-accent: #ff453a; --p-accent-ink: #0e1013; --p-action: #ff453a; --p-action-ink: #0e1013;
  --p-inv-bg: #f2f4f6; --p-inv-surface: #e0e2e4; --p-inv-ink: #0e1013; --p-inv-muted: #5a5c5f;
  --p-inv-accent: #0e1013; --p-inv-accent-ink: #f2f4f6; --p-inv-action: #0e1013; --p-inv-action-ink: #f2f4f6;
  --font-display: "Outfit", system-ui, sans-serif;
  --font-text: "Outfit", system-ui, sans-serif;
  --font-mono: ui-monospace, "SFMono-Regular", Menlo, Consolas, monospace;
  --display-weight: 400;
  --display-tracking: -0.03em;
  --display-tracking-xl: -0.04em;
  --ly-scale: 1.04;
}
:root[data-theme="light"] {
  --p-bg: #ffffff; --p-surface: #f2f4f6; --p-ink: #0e1013; --p-muted: #4a4a50;
  --p-accent: #d70015; --p-accent-ink: #ffffff; --p-action: #d70015; --p-action-ink: #ffffff;
  --p-inv-bg: #0e1013; --p-inv-surface: #171a20; --p-inv-ink: #f2f4f6; --p-inv-muted: #a9adb6;
  --p-inv-accent: #f2f4f6; --p-inv-accent-ink: #0e1013; --p-inv-action: #f2f4f6; --p-inv-action-ink: #0e1013;
}`;

// The hero's entrance and the moment's guard, before the first paint (the kit's motion.md and moments.md).
const ENTER =
  "document.documentElement.classList.add('m-enter','mo-js');setTimeout(()=>document.documentElement.classList.add('m-enter-done'),700);setTimeout(()=>document.documentElement.classList.add('mo-safe'),2500)";

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    // The inline script sets data-theme and data-js on <html> before React hydrates.
    <html lang="en" data-type="software" data-radius="soft" data-buttons="arrow" data-motion="" suppressHydrationWarning>
      <head>
        <script dangerouslySetInnerHTML={{ __html: THEME_SCRIPT }} />
        {/* From the day Pro's price goes up, marks <html> before the first paint: the banner hides and the new price shows (lib/price.ts). */}
        <script dangerouslySetInnerHTML={{ __html: PRICE_SWITCH_SCRIPT }} />
        <link rel="preload" href="/fonts/outfit-latin.woff2" as="font" type="font/woff2" crossOrigin="" />
        {KIT_CSS.map((href) => (
          <link key={href} rel="stylesheet" href={href} precedence="kit" />
        ))}
        <link rel="stylesheet" href={`/site.css?v=${PAGE_CSS_VERSION}`} precedence="page" />
        <style dangerouslySetInnerHTML={{ __html: PALETTE }} />
        <script dangerouslySetInnerHTML={{ __html: ENTER }} />
      </head>
      <body suppressHydrationWarning>
        <Header />
        {/* Each page renders its own <main> and footer (components/SitePage.tsx), so its close carries its own campaign. */}
        {children}
        {/* Click-to-load support chat on every page; nothing loads from the chat server until it is pressed. */}
        {/* The kit's scripts, after React has hydrated so their changes to the DOM never meet React's: the nav's
            phone sheet and menus, the hero's entrance, hover and press, and the dealt moment. */}
        <Script type="module" src="/assets/system.js" strategy="afterInteractive" />
        <Script type="module" src="/assets/motion/motion.js" strategy="afterInteractive" />
        <Script type="module" src="/assets/layout/layout.js" strategy="afterInteractive" />
        {/* Cookieless visit counts; see lib/analytics.ts and the privacy page. */}
        <Script id="posthog-init" strategy="afterInteractive">
          {posthogInitScript()}
        </Script>
        {/* A visit from a tagged post or ad: App Store links carry its campaign for the whole visit; see lib/adCampaign.ts. */}
        <Script id="post-campaign" strategy="afterInteractive">
          {postCampaignScript()}
        </Script>
        {/* Errors in this browser go to GlitchTip; see lib/errors.ts and the privacy page. */}
        <Script id="error-reports" strategy="afterInteractive">
          {errorReportingScript()}
        </Script>
      </body>
    </html>
  );
}
