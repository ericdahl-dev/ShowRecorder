import { existsSync, readdirSync, readFileSync } from "node:fs";
import path from "node:path";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import GuidesHubPage from "@/app/guides/record/page";
import { useMDXComponents as mdxComponents } from "@/mdx-components";
import { KEPT_HEADING_IDS, headingId, pageHeadingId } from "@/lib/headingId";
import { TAP_POINT_GUIDE } from "@/lib/mixerGuides";
import { SOUNDCHECKPLAYER_URL, soundcheckPlayerLink } from "@/lib/site";

// "Virtual soundcheck" is what people search for (Eric, 2026-12-03). The guides hub has a section on recording the
// multitrack for one, which links to SoundcheckPlayer, the app that plays it back. The XR18 and X32 guides' playback
// sections link to it, so the facts live in one place.

const ROOT = path.resolve(__dirname, "..");
const read = (...p: string[]) => readFileSync(path.join(ROOT, ...p), "utf8");
const hub = renderToStaticMarkup(createElement(GuidesHubPage));
const section = hub.match(/<section aria-labelledby="virtual-soundcheck"[\s\S]*?<\/section>/)?.[0] ?? "";
const text = section.replace(/<[^>]+>/g, " ").replace(/&#x27;/g, "'").replace(/\s+/g, " ");

describe("the hub's section on recording for a virtual soundcheck", () => {
  it("has its own heading, which other pages can link to", () => {
    expect(section).toMatch(/<h2 id="virtual-soundcheck">Record the multitrack for a virtual soundcheck<\/h2>/);
  });

  it("says what a virtual soundcheck is and what to record for one", () => {
    expect(text).toMatch(/plays a recorded show back through the mixer's channels/);
    expect(text).toMatch(/no band on stage/);
    expect(text).toMatch(/every channel to its own track/i);
    expect(text).toMatch(/raw input/);
    expect(text).toMatch(/Marker/);
    expect(section).toContain(`href="${TAP_POINT_GUIDE}"`);
  });

  it("claims of ShowRecorder only what the hub already says: every USB Channel to its own WAV, on iPhone or iPad", () => {
    expect(text).toMatch(/every USB Channel to its own WAV file/);
    expect(text).toMatch(/iPhone or iPad/);
    expect(text).not.toMatch(/\$\d|free trial|best|only app/i);
  });

  it("links to the playback sections of the XR18 and X32 guides, not a copy of them", () => {
    expect(section).toContain('href="/guides/record/xr18#xr18-playback-for-virtual-soundcheck"');
    expect(section).toContain('href="/guides/record/x32#x32-playback-for-virtual-soundcheck"');
    expect(read("app", "guides", "record", "xr18", "content.mdx")).toMatch(/^## Record for a virtual soundcheck on an XR18$/m);
    expect(read("app", "guides", "record", "x32", "content.mdx")).toMatch(/^## Record for a virtual soundcheck on an X32$/m);
  });

  it("links to SoundcheckPlayer with a tagged link, in a paragraph of its own", () => {
    const link = soundcheckPlayerLink("guides-virtual-soundcheck");
    expect(link).toBe("https://soundcheckplayer.app/?utm_source=showrecorder&utm_campaign=guides-virtual-soundcheck");
    expect(section).toMatch(new RegExp(`<p><a href="${link.replace(/[.?]/g, "\\$&").replace(/&/g, "&amp;")}">[^<]+</a></p>`));
    expect(SOUNDCHECKPLAYER_URL).toBe(soundcheckPlayerLink("footer"));
  });

  // soundcheckplayer.app/virtual-soundcheck is that site's step-by-step guide (live since 2026-12-03).
  it("links to SoundcheckPlayer's virtual soundcheck guide, tagged, in a paragraph of its own", () => {
    const link = soundcheckPlayerLink("guides-virtual-soundcheck", "/virtual-soundcheck");
    expect(link).toBe(
      "https://soundcheckplayer.app/virtual-soundcheck?utm_source=showrecorder&utm_campaign=guides-virtual-soundcheck",
    );
    expect(section).toMatch(new RegExp(`<p><a href="${link.replace(/[.?]/g, "\\$&").replace(/&/g, "&amp;")}">[^<]*virtual soundcheck[^<]*</a></p>`));
  });

  it("says of SoundcheckPlayer only what its own page says, and that it is in testing", () => {
    expect(text).toMatch(/each one on its own channel/);
    expect(text).toMatch(/XR18 or MR18/);
    expect(text).toMatch(/in testing/);
    expect(text).not.toMatch(/App Store/);
  });

  it("uses virtual soundcheck as a description, never as an app's name, and names no trademark owner", () => {
    expect(section).not.toMatch(/Virtual Soundcheck/);
    expect(text).not.toMatch(/Yamaha/);
  });
});

describe("the XR18 and X32 guides", () => {
  it("link from their playback sections to the hub's section", () => {
    for (const slug of ["xr18", "x32"]) {
      const mdx = read("app", "guides", "record", slug, "content.mdx");
      const playback = mdx.match(/^## Record for a virtual soundcheck on [^\n]+$[\s\S]*?(?=^## )/m)?.[0] ?? "";
      expect(playback, slug).toContain("(/guides/record#virtual-soundcheck)");
    }
  });
});

// Every mixer guide's playback section links to SoundcheckPlayer's guide for that mixer (Eric, 2026-12-05): the XR18
// and MR18, the X32 and M32 and the WING have their own page there; every other mixer gets the general guide. Each link
// carries the guide's own campaign, sits in a paragraph of its own, and the words say only what that page says.
describe("each mixer guide's link to SoundcheckPlayer's virtual soundcheck guide", () => {
  const GUIDES_DIR = path.join(ROOT, "app", "guides", "record");
  const slugs = readdirSync(GUIDES_DIR).filter((d) => existsSync(path.join(GUIDES_DIR, d, "content.mdx")) && d !== "pre-or-post-fader");
  const SP_PAGE: Record<string, string> = { xr18: "/virtual-soundcheck/xr18", x32: "/virtual-soundcheck/x32", m32: "/virtual-soundcheck/x32", wing: "/virtual-soundcheck/wing" };
  const playbackOf = (slug: string) => {
    const mdx = read("app", "guides", "record", slug, "content.mdx");
    return mdx.match(/^## Record for a virtual soundcheck on [^\n]+$[\s\S]*?(?=^## )/m)?.[0] ?? "";
  };
  const plain = (s: string) => s.replace(/\]\([^)]*\)/g, "]").replace(/\s+/g, " ");

  // These three can't take a full multitrack back over USB, so they don't link (Eric, 2026-12-06). The DJM guide
  // doesn't link either: Pioneer doesn't say a DJM takes a recording back over USB, and SoundcheckPlayer's pages
  // name no DJM (#1089).
  const NO_LINK = ["xr12-xr16-mr12", "yamaha-mg-xu", "zoom-l12", "pioneer-djm"];
  const linked = slugs.filter((s) => !NO_LINK.includes(s));

  it("links 16 of the 20 mixer guides", () => {
    expect(slugs).toHaveLength(20);
    expect(linked).toHaveLength(16);
  });

  it.each(NO_LINK)("%s, which can't take a full multitrack back, has no link to SoundcheckPlayer", (slug) => {
    const mdx = read("app", "guides", "record", slug, "content.mdx");
    expect(mdx).not.toMatch(/soundcheckplayer\.app|SoundcheckPlayer/);
  });

  it.each(linked)("%s links to the matching page, tagged with its own campaign, in a paragraph of its own", (slug) => {
    const link = soundcheckPlayerLink(`guide-${slug}`, SP_PAGE[slug] ?? "/virtual-soundcheck");
    const playback = playbackOf(slug);
    const urls = [...playback.matchAll(/https:\/\/soundcheckplayer\.app[^\s)]*/g)].map((m) => m[0]);
    expect(urls).toEqual([link]);
    expect(playback).toMatch(new RegExp(`\\n\\n\\[[^\\]\\n]+\\]\\(${link.replace(/[.?]/g, "\\$&")}\\)\\n\\n`));
  });

  it.each(linked)("%s says of SoundcheckPlayer only what that page says", (slug) => {
    const playback = playbackOf(slug);
    // The part about SoundcheckPlayer: from the paragraph that names it to the end of the section.
    const text = plain(playback.slice(playback.lastIndexOf("\n\n", playback.indexOf("SoundcheckPlayer"))));
    expect(text).toMatch(/SoundcheckPlayer, from the maker of ShowRecorder/);
    expect(text).toMatch(/in testing/);
    expect(text).not.toMatch(/App Store|Virtual Soundcheck|\$\d|free/);
    // SoundcheckPlayer's pages say playing from an iPad is not confirmed yet; the X32 beta is the one place they name it.
    if (slug !== "x32" && slug !== "m32") expect(text).not.toMatch(/iPad/);
    if (slug === "xr18") {
      expect(text).toMatch(/switches the channels to USB for you/);
    } else if (slug === "x32" || slug === "m32") {
      expect(text).toMatch(/hand-set list/);
      expect(text).toMatch(/in the iPhone and iPad beta/);
      expect(text).toMatch(/not been run on a real desk/);
    } else if (slug === "wing") {
      expect(text).toMatch(/hand-set list/);
      expect(text).toMatch(/doesn't switch/);
      expect(text).toMatch(/not been run on a WING/);
    } else {
      expect(text).toMatch(/by hand/);
      expect(text).not.toMatch(/switches the channels|for you|beta/);
    }
  });
});

// The guides' virtual soundcheck sections are about recording for one; SoundcheckPlayer's site covers playing it back
// (SEO audit, 2026-12-12: the WING guide ranked above soundcheckplayer.app for "virtual sound check"). Each heading
// says "Record for a virtual soundcheck on ...", and the section says what to record, and at which tap, before it
// says how to play it back and points to SoundcheckPlayer.
describe("each mixer guide's virtual soundcheck section", () => {
  const GUIDES_DIR = path.join(ROOT, "app", "guides", "record");
  const slugs = readdirSync(GUIDES_DIR).filter((d) => existsSync(path.join(GUIDES_DIR, d, "content.mdx")) && d !== "pre-or-post-fader");
  const mdxOf = (slug: string) => read("app", "guides", "record", slug, "content.mdx");
  const sectionOf = (mdx: string) => mdx.match(/^## Record for a virtual soundcheck on [^\n]+$[\s\S]*?(?=^## )/m)?.[0] ?? "";

  it.each(slugs)("%s has a recording heading, and no playback heading", (slug) => {
    const mdx = mdxOf(slug);
    expect(mdx.match(/^## Record for a virtual soundcheck on (a|an) [^\n]+$/gm)).toHaveLength(1);
    expect(mdx).not.toMatch(/^## .*playback for virtual soundcheck$/im);
  });

  it.each(slugs)("%s says what to record, linking its tap points, before the playback and SoundcheckPlayer", (slug) => {
    const mdx = mdxOf(slug);
    const sec = sectionOf(mdx);
    const record = sec.indexOf("**What to record");
    expect(record).toBeGreaterThan(0);
    const tapLink = sec.match(/\]\(#([a-z0-9-]+-tap-points)\)/)?.[1];
    const tapIds = [...mdx.matchAll(/^## (.+ tap points)$/gm)].map((m) => headingId(m[1]));
    expect(tapIds, slug).toContain(tapLink);
    const play = sec.indexOf("**To play it back");
    if (play >= 0) expect(play).toBeGreaterThan(record);
    const player = sec.indexOf("SoundcheckPlayer");
    if (player >= 0) expect(player).toBeGreaterThan(Math.max(record, play));
  });

  it("keeps the XR18 and X32 sections' old ids, which the hub links to", () => {
    const H2 = mdxComponents({}).h2 as (p: { children?: string }) => ReturnType<typeof createElement>;
    for (const slug of ["xr18", "x32"]) {
      const heading = mdxOf(slug).match(/^## (Record for a virtual soundcheck on [^\n]+)$/m)?.[1] ?? "";
      const id = pageHeadingId(heading);
      expect(id).toBe(`${slug}-playback-for-virtual-soundcheck`);
      expect(section).toContain(`href="/guides/record/${slug}#${id}"`);
      // The id the page renders, through mdx-components.tsx.
      expect(renderToStaticMarkup(createElement(H2, null, heading))).toBe(`<h2 id="${id}">${heading}</h2>`);
    }
    expect(Object.keys(KEPT_HEADING_IDS)).toHaveLength(2);
  });

  it("gives the other renamed headings the id of their text", () => {
    expect(pageHeadingId("Record for a virtual soundcheck on a WING")).toBe("record-for-a-virtual-soundcheck-on-a-wing");
  });
});
