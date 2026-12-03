import { readdirSync, readFileSync, statSync } from "node:fs";
import path from "node:path";
import { renderToStaticMarkup } from "react-dom/server";
import { createElement } from "react";
import { Footer } from "@/components/Footer";
import { SOUNDCHECKPLAYER_URL } from "@/lib/site";

// soundcheckplayer.app is the sister site: SoundcheckPlayer plays a ShowRecorder Take back into the mixer. It links
// here three times; this site links back from the footer, so search engines and visitors can find it. Like every
// link we write, it is tagged, so PostHog (Owned Sites) shows the visits this site sent.

const ROOT = path.resolve(__dirname, "..");

function sources(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const file = path.join(dir, name);
    if (statSync(file).isDirectory()) return sources(file);
    return /\.(tsx?|mdx)$/.test(name) ? [file] : [];
  });
}

describe("the link to soundcheckplayer.app", () => {
  it("carries the showrecorder source and the footer campaign, and ends cleanly", () => {
    expect(SOUNDCHECKPLAYER_URL).toBe("https://soundcheckplayer.app/?utm_source=showrecorder&utm_campaign=footer");
  });

  it("is in the footer on every page, under the app's name", () => {
    const html = renderToStaticMarkup(createElement(Footer));
    expect(html).toContain(`<a href="${SOUNDCHECKPLAYER_URL.replace(/&/g, "&amp;")}">SoundcheckPlayer</a>`);
  });

  it("is never written as a bare, untagged address anywhere on the site", () => {
    for (const file of ["app", "components", "lib"].flatMap((d) => sources(path.join(ROOT, d)))) {
      for (const [url] of readFileSync(file, "utf8").matchAll(/https:\/\/soundcheckplayer\.app[^\s"'`)<]*/g)) {
        // A fixed campaign, or the one place that builds the link: soundcheckPlayerLink(campaign) in lib/site.ts.
        expect(url, file).toMatch(/\?utm_source=showrecorder&utm_campaign=([a-z0-9-]+|\$\{campaign\})$/);
      }
    }
  });

  it("never calls the app Virtual Soundcheck", () => {
    const html = renderToStaticMarkup(createElement(Footer));
    expect(html).not.toMatch(/Virtual Soundcheck/);
  });
});
