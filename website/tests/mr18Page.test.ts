import { readFileSync } from "node:fs";
import path from "node:path";
import { PAGES } from "@/lib/metadata";
import { MR18_FAQS } from "@/lib/mixerFaqs";
import { worksNow } from "@/lib/mixers";

// The MR18's own landing page. MR18 searchers used to land on the joint XR18 page; the MR18's USB facts are
// maker-confirmed identical to the XR18's (Midas MR18/MR12 manual: 18x18 USB, type B, 44.1/48 kHz), so the page
// is written from maker sources. ShowRecorder has recorded all 18 channels on a real XR18; no equivalent
// real-hardware MR18 recording claim exists, and this page must never make one.

const ROOT = path.resolve(__dirname, "..");
const page = readFileSync(path.join(ROOT, "app", "mixers", "mr18", "page.tsx"), "utf8");
const body = readFileSync(path.join(ROOT, "app", "mixers", "mr18", "content.mdx"), "utf8");
const xr18Body = readFileSync(path.join(ROOT, "app", "mixers", "xr18", "content.mdx"), "utf8");

describe("the MR18 page", () => {
  it("has an app title that fits a share card and names the MR18", () => {
    expect(PAGES.mixersMR18.path).toBe("/mixers/mr18");
    expect(PAGES.mixersMR18.title.length).toBeLessThanOrEqual(60);
    expect(PAGES.mixersMR18.title).toMatch(/MR18/);
    expect(PAGES.mixersMR18.description).toMatch(/MR18/);
    expect(PAGES.mixersMR18.description.length).toBeLessThanOrEqual(155);
  });

  it("opens with the mixer hero and closes with the get band, like the other mixer pages", () => {
    const hero = page.indexOf("<MixerHero");
    const content = page.indexOf("<Content");
    const band = page.indexOf("<GetBand");
    expect(hero).toBeGreaterThan(-1);
    expect(content).toBeGreaterThan(hero);
    expect(band).toBeGreaterThan(content);
    expect(page).toMatch(/title="MR18 multitrack recording on iPhone and iPad"/);
    expect(page).toMatch(/campaign="site-mr18"/);
  });

  it("has the same sections in the same order as the XR18 page", () => {
    const headings = (mdx: string) => [...mdx.matchAll(/^## (.+)$/gm)].map((m) => m[1]);
    expect(headings(body)).toEqual(headings(xr18Body));
  });

  it("covers what is only true of the MR18: 18 USB Channels, its own Wi-Fi, and the MR12 sending none", () => {
    expect(body).toMatch(/18 USB Channels/);
    expect(body).toMatch(/Wi-Fi/);
    expect(body).toMatch(/MR12 sends no multichannel USB audio/);
  });

  it("never claims real-hardware MR18 testing", () => {
    for (const s of [page, body, ...MR18_FAQS.map((f) => `${f.q} ${f.a}`)]) {
      expect(s).not.toMatch(/recorded all 18 (MR18 )?channels on an iPhone from the MR18/);
      expect(s).not.toMatch(/run on a real MR18|tested on (a |the )?MR18|real MR18/);
    }
    // The one hardware sentence is explicitly about the XR18.
    expect(MR18_FAQS[0].a).toMatch(/from the XR18, the MR18's Behringer counterpart/);
  });

  it("says 96 kHz only on mixers that send it", () => {
    expect(body).toMatch(/96 kHz on mixers that send it/);
    expect(body).not.toMatch(/report, a Reaper project, 96 kHz,/);
  });

  it("is linked from the MR18 entry in Supported mixers", () => {
    expect(worksNow.find((m) => /MR18/.test(m.name))?.href).toBe("/mixers/mr18");
  });
});
