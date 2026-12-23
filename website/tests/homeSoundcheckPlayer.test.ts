import { readFileSync } from "node:fs";
import path from "node:path";
import { soundcheckPlayerLink } from "@/lib/site";

// The home page's SoundcheckPlayer section: after the features, one tagged button, no App Store link while both
// SoundcheckPlayer versions are in App Review, and the same words the guides use, saying it is in testing.

const ROOT = path.resolve(__dirname, "..");
const home = readFileSync(path.join(ROOT, "app", "page.tsx"), "utf8");
const start = home.indexOf('<section id="soundcheckplayer"');
// JSX wraps its text over lines: compare with the whitespace collapsed.
const section = (start < 0 ? "" : home.slice(start, home.indexOf("</section>", start))).replace(/\s+/g, " ");

describe("the home page's SoundcheckPlayer section", () => {
  it("comes right after the features and before the pricing", () => {
    expect(start).toBeGreaterThan(home.indexOf('<section id="features"'));
    expect(start).toBeLessThan(home.indexOf('<section id="pricing"'));
  });

  it("has one button, to the virtual soundcheck guide, tagged home-section", () => {
    expect(section.match(/<a /g)).toHaveLength(1);
    expect(section).toContain('soundcheckPlayerLink("home-section", "/virtual-soundcheck")');
    expect(soundcheckPlayerLink("home-section", "/virtual-soundcheck")).toBe(
      "https://soundcheckplayer.app/virtual-soundcheck?utm_source=showrecorder&utm_campaign=home-section",
    );
  });

  it("has no App Store link", () => {
    expect(section).not.toMatch(/apps\.apple\.com|AppStoreBadge|appStoreLink/);
  });

  it("uses the guides' paragraph and says it is in testing", () => {
    expect(section).toContain(
      "SoundcheckPlayer, from the maker of ShowRecorder, plays the tracks back from an iPhone or Mac into a mixer that takes them back over USB, each on its own channel. You switch the channels on the mixer by hand, from a list it shows. It is in testing now.",
    );
  });

  it("shows one real SoundcheckPlayer screenshot", () => {
    expect(section).toContain("SHOTS.soundcheckPlayer");
  });
});
