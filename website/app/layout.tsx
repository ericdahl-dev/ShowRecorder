import type { Metadata, Viewport } from "next";
import Script from "next/script";
import { Header } from "@/components/Header";
import { postCampaignScript } from "@/lib/adCampaign";
import { OG_IMAGE, PAGES } from "@/lib/metadata";
import { APP_STORE_ID, SITE_NAME, SITE_URL } from "@/lib/site";
import { THEME_SCRIPT } from "@/lib/theme";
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
  themeColor: "#111318",
  colorScheme: "dark light",
};

// The design system is the taste kit's (public/assets, copied unchanged from the design-taste-frontend skill): its tokens,
// grid, sections, buttons, nav, cards and motion. Its files load as plain files. The palette is the app's own colors,
// set through the kit's `start.mjs brand`: the icon's charcoal and the record button's red for Dark, and the app's
// Sunlight appearance (white, black text, a deep red) for the light theme the header's sun button picks. Outfit is
// served from this site (public/fonts, OFL), so no font request goes to another company and the CSP needs no change.
export const KIT_CSS = [
  "/assets/system.css",
  "/assets/ui/base.css",
  "/assets/ui/cards.css",
  "/assets/motion/motion.css",
  "/assets/layout/layout.css",
  "/assets/icons/icon.css",
  "/assets/moments/iris-opens/moment.css",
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
  --p-bg: #111318; --p-surface: #1b1e25; --p-ink: #f7f7fa; --p-muted: #bdbfc7;
  --p-accent: #ff453a; --p-accent-ink: #111318; --p-action: #ff453a; --p-action-ink: #111318;
  --p-inv-bg: #f7f7fa; --p-inv-surface: #e4e5e8; --p-inv-ink: #111318; --p-inv-muted: #5e5f64;
  --p-inv-accent: #b30000; --p-inv-accent-ink: #ffffff; --p-inv-action: #b30000; --p-inv-action-ink: #ffffff;
  --font-display: "Outfit", system-ui, sans-serif;
  --font-text: "Outfit", system-ui, sans-serif;
  --font-mono: ui-monospace, "SFMono-Regular", Menlo, Consolas, monospace;
  --display-weight: 400;
  --display-tracking: -0.03em;
  --display-tracking-xl: -0.04em;
}
:root[data-theme="light"] {
  --p-bg: #ffffff; --p-surface: #f2f2f5; --p-ink: #0b0c0f; --p-muted: #4a4a50;
  --p-accent: #b30000; --p-accent-ink: #ffffff; --p-action: #b30000; --p-action-ink: #ffffff;
  --p-inv-bg: #111318; --p-inv-surface: #1b1e25; --p-inv-ink: #f7f7fa; --p-inv-muted: #bdbfc7;
  --p-inv-accent: #ff453a; --p-inv-accent-ink: #111318; --p-inv-action: #ff453a; --p-inv-action-ink: #111318;
}`;

// The hero's entrance and the moment's guard, before the first paint (the kit's motion.md and moments.md).
const ENTER =
  "document.documentElement.classList.add('m-enter','mo-js');setTimeout(()=>document.documentElement.classList.add('m-enter-done'),700);setTimeout(()=>document.documentElement.classList.add('mo-safe'),2500)";

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    // The inline script sets data-theme and data-js on <html> before React hydrates.
    <html lang="en" data-type="software" data-radius="soft" data-buttons="tonal" data-motion="" suppressHydrationWarning>
      <head>
        <script dangerouslySetInnerHTML={{ __html: THEME_SCRIPT }} />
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
