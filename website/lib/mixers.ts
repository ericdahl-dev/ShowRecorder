// Which mixers work today, which are in the public beta and which are planned. Shown on /features (#mixers) and summed up in the
// home page FAQ. Planned entries carry no dates and stay off the App Store listing.
// Sources: ericdahl-dev/ShowRecorder issues #199 (X32/M32), #364, #366, #367 (Pioneer DJM), #374 (Mac),
// and #416 to #425 (the mixer families being checked).

// `href`, when set, is the mixer's own page. `guides` are the slugs of its recording guides (lib/mixerGuides.ts),
// linked under its name on /features (audit 2026-12-12).
export type MixerEntry = { name: string; body: string; href?: string; guides?: readonly string[] };

export const worksNow: MixerEntry[] = [
  {
    name: "Behringer X Air XR18",
    href: "/mixers/xr18",
    guides: ["xr18"],
    body: "18 USB Channels over USB, with channel names and colors read from the mixer over Wi-Fi (Mixer Link).",
  },
  {
    name: "Midas MR18",
    href: "/mixers/mr18",
    guides: ["xr18"],
    body: "18 USB Channels over USB, with channel names and colors read from the mixer over Wi-Fi (Mixer Link).",
  },
  {
    name: "Behringer X32 and Midas M32",
    href: "/mixers/x32",
    guides: ["x32", "m32"],
    body: "All 32 USB Channels from the X-USB or DN32-USB card, names and colors from the mixer over Mixer Link, and each file named after what is patched to that USB Channel. Run on real desks; the X-LIVE and DN32-LIVE cards are untested.",
  },
  {
    name: "Other class-compliant USB audio interfaces",
    body: "Every channel the interface sends is recorded. Names don't come from the mixer; with Pro you can type them.",
  },
];

// The mixers in the public beta (TestFlight) only, not in the App Store version. Empty since the X32 and M32 reached
// the App Store in 1.1.18 (no availability rule on MixerFamily or X32Driver in release/1.1); the features page
// hides the heading while it is empty.
export const inBeta: MixerEntry[] = [];

// In the order they are being worked on.
export const planned: MixerEntry[] = [
  {
    name: "Pioneer DJM mixers",
    body: "Stems named from each model's own USB layout (Deck 1, Deck 2, Mic, Master and so on). Later, Markers where the track changes.",
  },
  {
    name: "ShowRecorder for Mac",
    body: "Not a mixer: the same recorder on a Mac. In the public TestFlight beta now, and on the Mac App Store after 1.0.",
  },
];

// Being checked, not promised: each needs USB audio that an iPhone or iPad accepts without a driver.
// One issue each (#417 to #425). Move an entry up to planned only once that check passes. `guides` are the slugs of
// the recording guides for that family, which say how to record it today with any app; a guide is not support.
export type ConsideredMixer = { name: string; guides?: readonly string[] };
export const considering: ConsideredMixer[] = [
  { name: "Behringer Wing, Wing Compact and Wing Rack", guides: ["wing"] },
  { name: "Allen & Heath Qu, SQ and CQ", guides: ["qu", "ah-sq", "ah-cq"] },
  { name: "PreSonus StudioLive Series III", guides: ["presonus-studiolive-iii"] },
  { name: "Mackie DL16S, DL32S and DL32R", guides: ["mackie-dl32s", "mackie-dl32r"] },
  { name: "Yamaha TF and DM series", guides: ["yamaha-tf", "yamaha-dm3"] },
  { name: "Midas HD96-24" },
  { name: "TASCAM Sonicview" },
  { name: "QSC TouchMix-30" },
  { name: "Soundcraft Ui24R", guides: ["ui24r"] },
];
