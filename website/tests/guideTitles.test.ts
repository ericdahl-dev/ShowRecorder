import { PAGES, pageMetadata } from "@/lib/metadata";
import { MIXER_GUIDES, makerOf, titleOf } from "@/lib/mixerGuides";

// Guide titles for search (audit 2026-12-12, item 1): the maker and model as people search them, "multitrack
// recording" and the guide's key topic, in 60 characters or fewer so a result doesn't cut it off, with no
// " - ShowRecorder" ending (Google shows the site name on its own line).
//
// The six guides changed on 2026-12-12 (#1364-#1366) keep their titles until their new descriptions and FAQs have
// been read in Search Console (about 2026-12-26): their titles are pinned here as they are, so they can't change by
// accident, and they are the only ones allowed past 60 characters or without the maker.
const DEC_12_TITLES: Record<string, string> = {
  wing: "WING USB multitrack recording: settings and routing - ShowRecorder",
  m32: "M32 USB multitrack recording: settings and routing - ShowRecorder",
  "yamaha-dm3": "DM3 USB multitrack recording: settings and routing - ShowRecorder",
  ui24r: "Ui24R USB multitrack recording: settings and routing - ShowRecorder",
  "zoom-l12": "Zoom L-12 and L-20 multitrack recording - ShowRecorder",
  "signature-mtk": "Signature MTK USB multitrack recording: settings and routing - ShowRecorder",
};

// Each title checked against the guide's own facts (its MIXER_ROWS rows and docs/research/mixer-recording/).
const SEARCH_TITLES: Record<string, string> = {
  "ah-sq": "Allen & Heath SQ multitrack recording: USB and SQ-Drive",
  x32: "Behringer X32 multitrack recording: X-USB, X-LIVE settings",
  xr18: "Behringer XR18 multitrack recording: USB settings, routing",
  "ah-cq": "Allen & Heath CQ multitrack recording: USB and SD card",
  "yamaha-tf": "Yamaha TF multitrack recording: USB settings and routing",
  "yamaha-mgx": "Yamaha MGX multitrack recording: USB, microSD, settings",
  qu: "Allen & Heath Qu multitrack recording: USB, SD card, drive",
  "mackie-dl32r": "Mackie DL32R multitrack recording: USB and drive settings",
  "mackie-dl32s": "Mackie DL32S multitrack recording: USB settings and routing",
  "presonus-studiolive-iii": "PreSonus StudioLive III multitrack recording: USB and SD",
  "ah-avantis": "Allen & Heath Avantis recording: option cards, no USB audio",
  "xr12-xr16-mr12": "How to record a Behringer XR12, XR16 or Midas MR12",
  "yamaha-mg-xu": "How to record a Yamaha MG XU (stereo USB only)",
  "pioneer-djm": "Pioneer DJ DJM multitrack recording: USB pairs, drivers",
};

describe("mixer guide titles", () => {
  it("covers every guide exactly once", () => {
    expect([...Object.keys(DEC_12_TITLES), ...Object.keys(SEARCH_TITLES)].sort()).toEqual(MIXER_GUIDES.map((g) => g.slug).sort());
  });

  it.each(Object.entries(DEC_12_TITLES))("keeps the 2026-12-12 guide %s at its title", (slug, title) => {
    expect(titleOf(MIXER_GUIDES.find((g) => g.slug === slug)!)).toBe(title);
  });

  it.each(Object.entries(SEARCH_TITLES))("titles %s as '%s'", (slug, title) => {
    const g = MIXER_GUIDES.find((x) => x.slug === slug)!;
    expect(titleOf(g)).toBe(title);
    const meta = pageMetadata((PAGES as Record<string, (typeof PAGES)["home"]>)[g.pageKey]);
    expect(meta.title).toEqual({ absolute: title });
    expect(meta.openGraph?.title).toBe(title);
  });

  it.each(MIXER_GUIDES.filter((g) => !(g.slug in DEC_12_TITLES)))(
    "the $slug title is 60 characters or fewer, names the maker and has no ShowRecorder ending",
    (g) => {
      const title = titleOf(g);
      expect(title.length).toBeLessThanOrEqual(60);
      expect(title).toContain(makerOf(g));
      expect(title).not.toMatch(/ShowRecorder/);
    },
  );

  it("knows the maker of every guide", () => {
    for (const g of MIXER_GUIDES) expect(g.mixer.startsWith(makerOf(g))).toBe(true);
  });

  it("says 'multitrack recording' on every guide for a mixer that can multitrack", () => {
    for (const g of MIXER_GUIDES.filter((x) => !x.noMultitrack)) expect(titleOf(g)).toMatch(/multitrack recording/);
  });
});
