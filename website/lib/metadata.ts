import type { Metadata } from "next";
import { BEST_APP_GUIDE } from "@/lib/bestApp";
import { MIXER_GUIDES, titleOf } from "@/lib/mixerGuides";
import { SITE_DESCRIPTION, SITE_NAME } from "@/lib/site";

// Per-page titles and descriptions, kept in one place so tests can check every route has them
// and so the MDX pages share the same Open Graph and Twitter card as the home page.

export type ShareImage = { url: string; width: number; height: number; alt: string };

export const OG_IMAGE = {
  url: "/og-image.png",
  width: 1200,
  height: 630,
  alt: "ShowRecorder: record every channel of your mixer on iPhone and iPad.",
} as const;

export type PageInfo = {
  path: string;
  // The full <title>. Inner pages use "Name - ShowRecorder" (a spaced hyphen), except a title that already names
  // ShowRecorder or was picked to stand alone (tests/pageTitles.test.ts).
  title: string;
  description: string;
  // The page's own share image (1200x630, in public/); the site's OG_IMAGE when absent.
  image?: ShareImage;
};

const STATIC_PAGES = {
  home: {
    path: "/",
    title: "Live multitrack recorder for iPhone and iPad - ShowRecorder",
    description:
      SITE_DESCRIPTION,
  },
  features: {
    path: "/features",
    title: `Multitrack recording features and supported mixers - ${SITE_NAME}`,
    description:
      "Every feature, marked Free or Pro, and which mixers work: XR18, MR18, X32 and M32, and any class-compliant USB interface.",
  },
  changelog: {
    path: "/changelog",
    title: `What's new in ${SITE_NAME}`,
    description:
      "Every ShowRecorder version for iPhone and iPad, newest first: what changed, when, and whether it's in the App Store or the TestFlight beta.",
  },
  mixersXR18: {
    path: "/mixers/xr18",
    // An app title, so the XR18 guide owns "multitrack recording" searches (audit 2026-12-12).
    title: "XR18 app for iPhone and iPad: record all 18 channels",
    description:
      "Multitrack all 18 USB Channels of a Behringer XR18 to iPhone or iPad, each file named from the mixer over its Wi-Fi. No laptop needed.",
    image: {
      url: "/og-mixers-xr18.png",
      width: 1200,
      height: 630,
      alt: "ShowRecorder for the XR18 and MR18: all 18 USB Channels on iPhone and iPad.",
    },
  },
  mixersMR18: {
    path: "/mixers/mr18",
    // An app title, so the XR18 and MR18 guide owns "multitrack recording" searches (audit 2026-12-12).
    title: "MR18 app for iPhone and iPad: record all 18 channels",
    description:
      "Multitrack all 18 USB Channels of a Midas MR18 to iPhone or iPad, each file named from the mixer over its Wi-Fi. No laptop needed.",
  },
  mixersX32: {
    path: "/mixers/x32",
    // An app title, so the X32 and M32 guides own "multitrack recording" searches (audit 2026-12-12).
    title: "X32 and M32 app for iPhone and iPad: record 32 channels",
    description:
      "Multitrack all 32 USB Channels of an X32 or M32 to iPhone or iPad, named from the mixer with Pro. On the App Store, run on real desks.",
    image: {
      url: "/og-mixers-x32.png",
      width: 1200,
      height: 630,
      alt: "ShowRecorder for the X32 and M32: all 32 USB Channels on iPhone and iPad.",
    },
  },
  guideNoLaptop: {
    path: "/guides/record-gig-without-laptop",
    title: "Record an XR18 or X32 gig without a laptop - ShowRecorder",
    description:
      "Multitrack an XR18, MR18, X32 or M32 to an iPhone or iPad with no laptop: what you need, the steps, the files you get and the limits.",
  },
  guidesHub: {
    path: "/guides/record",
    title: "How to multitrack record a digital mixer - ShowRecorder",
    description:
      "Every way to multitrack record a digital mixer, mixer by mixer: USB channels, recording with no computer, and Mac, iPad and iPhone status.",
  },
  guideTapPoints: {
    path: "/guides/record/pre-or-post-fader",
    title: "Pre or post fader: which tap point to record - ShowRecorder",
    description:
      "Which tap point to multitrack record from a digital mixer: raw input, pre-EQ, post-EQ or post-fader, with pros, cons and the gain and HPF caveats.",
  },
  guideBestApp: {
    path: BEST_APP_GUIDE,
    title: "Best iPhone app to multitrack record a digital mixer",
    description:
      "Nine iPhone and iPad apps for recording a digital mixer, compared from each maker's own page: files per channel, inputs, price model, editing.",
  },
  privacy: {
    path: "/privacy",
    title: `Privacy policy - ${SITE_NAME}`,
    description:
      "ShowRecorder sends crash reports and usage, never your recordings or names, and you can turn that off in Settings. Recordings stay with you.",
  },
  support: {
    path: "/support",
    title: `Support - ${SITE_NAME}`,
    description:
      "Help with ShowRecorder: getting started, where your recordings are, channel names from the mixer, and how to report a problem.",
  },
} satisfies Record<string, PageInfo>;

// The pages above, plus one entry per mixer recording guide, built from MIXER_GUIDES (lib/mixerGuides.ts) so a new
// guide can't be missed. A guide page reads its entry by key: pageMetadata(PAGES.guideX32).
export const PAGES: typeof STATIC_PAGES & Record<string, PageInfo> = { ...STATIC_PAGES, ...guidePages() };

function guidePages(): Record<string, PageInfo> {
  return Object.fromEntries(
    MIXER_GUIDES.map((g) => [g.pageKey, { path: g.path, title: titleOf(g), description: g.description }]),
  );
}

export function pageMetadata(page: PageInfo): Metadata {
  const image = page.image ?? OG_IMAGE;
  return {
    title: { absolute: page.title },
    description: page.description,
    alternates: { canonical: page.path },
    openGraph: {
      title: page.title,
      description: page.description,
      url: page.path,
      siteName: SITE_NAME,
      type: "website",
      locale: "en_US",
      images: [image],
    },
    twitter: {
      card: "summary_large_image",
      title: page.title,
      description: page.description,
      images: [{ url: image.url, alt: image.alt }],
    },
  };
}
