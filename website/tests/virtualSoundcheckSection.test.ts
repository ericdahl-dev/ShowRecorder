import { readFileSync } from "node:fs";
import path from "node:path";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import GuidesHubPage from "@/app/guides/record/page";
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
    expect(read("app", "guides", "record", "xr18", "content.mdx")).toMatch(/^## XR18 playback for virtual soundcheck$/m);
    expect(read("app", "guides", "record", "x32", "content.mdx")).toMatch(/^## X32 playback for virtual soundcheck$/m);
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
      const playback = mdx.match(/^## \w+ playback for virtual soundcheck$[\s\S]*?(?=^## )/m)?.[0] ?? "";
      expect(playback, slug).toContain("(/guides/record#virtual-soundcheck)");
    }
  });
});
