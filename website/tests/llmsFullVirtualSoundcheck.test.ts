import { readFileSync } from "node:fs";
import path from "node:path";
import { llmsFullTxt } from "@/lib/llms";
import { HUB_COPY, VIRTUAL_SOUNDCHECK_COPY } from "@/lib/mixerGuides";
import { soundcheckPlayerLink } from "@/lib/site";

// The guides hub has a section on recording the multitrack for a virtual soundcheck (#1308, #1312). llms-full.txt
// carries it too, built from the same words as the page (VIRTUAL_SOUNDCHECK_COPY), so the two can't drift.

const ROOT = path.resolve(__dirname, "..");
const full = llmsFullTxt();
// A line of the page's copy as llms-full.txt shows it: links to the site's own pages are absolute.
const asText = (line: string) => line.replace(/\]\(\//g, "](https://showrecorder.app/");
// The section: from its #### heading to the next #### heading.
const start = full.indexOf(`#### ${VIRTUAL_SOUNDCHECK_COPY.title}\n`);
const rest = start < 0 ? "" : full.slice(start + 5);
const section = rest.slice(0, Math.max(rest.search(/^#### /m), 0));

describe("llms-full.txt carries the hub's virtual soundcheck section", () => {
  it("has the section under the hub, where the page has it: after the ShowRecorder section, before the glossary", () => {
    expect(start).toBeGreaterThan(-1);
    expect(start).toBeGreaterThan(full.indexOf(`#### ${HUB_COPY.fitsTitle}\n`));
    expect(start).toBeLessThan(full.indexOf(`#### ${HUB_COPY.glossaryTitle}\n`));
  });

  it("has every paragraph and step of the page's section, word for word", () => {
    expect(section).toContain(`\n${VIRTUAL_SOUNDCHECK_COPY.intro}\n`);
    for (const s of VIRTUAL_SOUNDCHECK_COPY.steps) expect(section).toContain(`\n- ${asText(s)}\n`);
    expect(section).toContain(`\n${asText(VIRTUAL_SOUNDCHECK_COPY.playback)}\n`);
    expect(section).toContain(`\n${VIRTUAL_SOUNDCHECK_COPY.player}\n`);
  });

  it("makes the links to this site's own pages absolute", () => {
    expect(section).toContain("](https://showrecorder.app/guides/record/pre-or-post-fader)");
    expect(section).toContain("](https://showrecorder.app/guides/record/xr18#xr18-playback-for-virtual-soundcheck)");
    expect(section).toContain("](https://showrecorder.app/guides/record/x32#x32-playback-for-virtual-soundcheck)");
    expect(section).not.toMatch(/\]\(\//);
  });

  // The llms files tag their links with the llms campaign, as the SoundcheckPlayer line in llms.txt does.
  it("links to SoundcheckPlayer and its guide, tagged, each on a line of its own with a blank line after", () => {
    const home = soundcheckPlayerLink("llms");
    const guide = soundcheckPlayerLink("llms", "/virtual-soundcheck");
    expect(home).toBe("https://soundcheckplayer.app/?utm_source=showrecorder&utm_campaign=llms");
    expect(guide).toBe("https://soundcheckplayer.app/virtual-soundcheck?utm_source=showrecorder&utm_campaign=llms");
    expect(section).toContain(`\n[${VIRTUAL_SOUNDCHECK_COPY.playerLink}](${home})\n\n`);
    expect(section).toContain(`\n[${VIRTUAL_SOUNDCHECK_COPY.guideLink}](${guide})\n\n`);
    for (const [url] of section.matchAll(/https:\/\/soundcheckplayer\.app[^\s)]*/g)) {
      expect(url).toMatch(/\?utm_source=showrecorder&utm_campaign=llms$/);
    }
  });

  it("says of SoundcheckPlayer only what the page says: in testing, and nothing about a mixer it was tested on", () => {
    expect(section).toMatch(/It is in testing now\./);
    expect(section).not.toMatch(/tested (on|with|against)/i);
    expect(section).not.toMatch(/App Store/);
    expect(section).not.toMatch(/Virtual Soundcheck/);
  });

  it("is built from the page's own copy, not a second copy typed into lib/llms.ts", () => {
    const src = readFileSync(path.join(ROOT, "lib", "llms.ts"), "utf8");
    expect(src).toMatch(/VIRTUAL_SOUNDCHECK_COPY/);
    expect(src).not.toContain(VIRTUAL_SOUNDCHECK_COPY.title);
    expect(src).not.toContain("plays a recorded show back");
  });
});
