// The mixer recording guides (#1061): the hub at /guides/record lists every mixer
// with what it can record and how, and each mixer with a guide links to it.
//
// Every fact here comes from docs/research/mixer-recording/README.md (the summary table) and its detail files, where
// each one has a source and a confidence label, or from what Eric saw on his own mixer (an owner fact, labeled in the
// research). Never add a number or a capability that isn't there. Where the research says "unknown", the cell says so
// in plain words. "Maker" means the mixer maker's own manual, spec page or staff post.
//
// This file must not import lib/site.ts or lib/metadata.ts at run time: both build their lists from MIXER_GUIDES.

import type { Faq } from "@/lib/mixerFaqs";
import type { AppStoreCampaign } from "@/lib/site";
import type { Crumb } from "@/lib/structuredData";

export const GUIDES_HUB = "/guides/record";
// The shared guide every mixer guide links to (#1062).
export const TAP_POINT_GUIDE = "/guides/record/pre-or-post-fader";
// The best-app comparison (#1085). Its facts live in lib/bestApp.ts, which re-exports this; it is here because the
// hub's words (HUB_COPY) link to it, and lib/bestApp.ts already imports this file.
export const BEST_APP_GUIDE = "/guides/best-app-record-digital-mixer-iphone";

// Where the facts come from and how sure each one is: the research README in the app's public repository.
export const RESEARCH_URL = "https://github.com/ericdahl-dev/ShowRecorder/blob/main/docs/research/mixer-recording/README.md";

export type MixerRow = {
  name: string;
  // A short line under the name: other models it covers, or how sure a fact is.
  note?: string;
  // What the mixer sends over USB to a computer, iPhone or iPad.
  usb: string;
  // Recording with no computer: a card, a USB stick or a drive.
  onboard: string;
  // Mac, iPad and iPhone, each in plain words: maker-confirmed, a forum report, or not known yet.
  mac: string;
  ipad: string;
  iphone: string;
  // This mixer's guide, once it has one.
  guide?: string;
};

export const MIXER_ROWS: readonly MixerRow[] = [
  {
    name: "Behringer X32",
    note: "With the X-USB or X-LIVE card. Full size, Compact, Producer, Rack and Core.",
    usb: "Up to 32 in and 32 out through the card, at 44.1 or 48 kHz, 24-bit. With no card, no multitrack USB audio.",
    onboard: "X-LIVE card: 8, 16 or 32 channels to two SD cards. X-USB card: none. The console's USB stick port records stereo, 16-bit WAV.",
    mac: "Works with no driver (maker), though Behringer's own OS lists are years old.",
    ipad: "Not documented by the maker, and not tested yet.",
    iphone: "Not documented by the maker, and not tested yet.",
    guide: "/guides/record/x32",
  },
  {
    name: "Midas M32 and M32R",
    note: "With the DN32-USB or DN32-LIVE card.",
    usb: "DN32-USB: 32 in and 32 out, 48 kHz, 24-bit. DN32-LIVE: 32, 16, 8 or 2 channels.",
    onboard: "DN32-LIVE card: the same SD recorder as the X-LIVE. The console's USB stick port records stereo, 16-bit.",
    mac: "Works with no driver (maker).",
    ipad: "Not documented by the maker, and not tested yet.",
    iphone: "Not documented by the maker, and not tested yet.",
    guide: "/guides/record/m32",
  },
  {
    name: "Behringer WING, WING Rack and WING Compact",
    usb: "2 x 2 up to 48 x 48, 24-bit. The console runs at 44.1 or 48 kHz; USB at 44.1 kHz is not stated.",
    onboard: "WING-LIVE card: 64 channels on two SD cards. Front USB stick: 2 or 4 tracks.",
    mac: "One forum user reports it works with no driver; Behringer doesn't say.",
    ipad: "Reports differ; not tested yet.",
    iphone: "Not tested yet.",

    guide: "/guides/record/wing",
  },
  {
    name: "Behringer XR18 and Midas MR18",
    note: "Also the X18. Midas's own manual gives the MR18 the same USB specs and systems.",
    usb: "18 in and 18 out, or 2 x 2, at 44.1 or 48 kHz (48 by default). Each USB send has its own source and tap point.",
    onboard: "None for multitrack.",
    mac: "Works with no driver (maker).",
    ipad: "Yes, iOS 7 or later (Behringer for the XR18, Midas for the MR18).",
    iphone: "Not named by the maker. ShowRecorder (the app this site makes) has recorded all 18 XR18 channels on an iPhone.",
    guide: "/guides/record/xr18",
  },
  {
    name: "Behringer XR12 and XR16, Midas MR12",
    usb: "No USB audio interface, so no multitrack over USB.",
    onboard: "Stereo recording, 2 tracks, to a USB stick.",
    mac: "No multitrack: no USB audio interface.",
    ipad: "No multitrack: no USB audio interface.",
    iphone: "No multitrack: no USB audio interface.",
    guide: "/guides/record/xr12-xr16-mr12",
  },
  {
    name: "Allen & Heath SQ-5, SQ-6, SQ-7 and SQ-Rack",
    usb: "32 in and 32 out, 48 or 96 kHz.",
    onboard: "SQ-Drive: 16 channels at 96 kHz or 32 at 48 kHz, 24-bit WAV, to a fast USB drive (the maker says most sticks are too slow). Or stereo.",
    mac: "Class compliant (maker).",
    ipad: "Not named. Allen & Heath says no driver is needed on any system that supports class-compliant audio. Not tested yet.",
    iphone: "Not named. Allen & Heath says no driver is needed on any system that supports class-compliant audio. Not tested yet.",
    guide: "/guides/record/ah-sq",
  },
  {
    name: "Allen & Heath Qu-5, Qu-6 and Qu-7",
    note: "The new Qu.",
    usb: "32 in and 32 out over USB-C, 48 or 96 kHz.",
    onboard: "SD card: 16 channels at 96 kHz or 32 at 48 kHz. USB stick: stereo.",
    mac: "Class compliant.",
    ipad: "Allen & Heath says tablets and phones can work, but not every device is tested or officially supported; set USB Stream Mode to Multitrack. Not tested yet.",
    iphone: "Allen & Heath says tablets and phones can work, but not every device is tested or officially supported; set USB Stream Mode to Multitrack. Not tested yet.",
    guide: "/guides/record/qu",
  },
  {
    name: "Allen & Heath Qu-16, Qu-24, Qu-32, Qu-SB and Qu-Pac",
    note: "Qu Classic.",
    usb: "48 kHz. The Qu-16 sends 24 channels; the Qu-24, Qu-32, Qu-SB and Qu-Pac send 32.",
    onboard: "Qu-Drive: 18 tracks to a USB drive.",
    mac: "Works.",
    ipad: "iOS sees it as class compliant, says an Allen & Heath staff member on their forum. The iPad isn't named; not tested yet.",
    iphone: "Not named; not tested yet.",
    guide: "/guides/record/qu",
  },
  {
    name: "Allen & Heath CQ-12T, CQ-18T and CQ-20B",
    usb: "CQ-12T 16 in, 16 out. CQ-18T 24 in, 22 out. CQ-20B 24 in, 24 out. 48 or 96 kHz.",
    onboard: "SD card: as many channels as USB at 48 kHz; 16 at 96 kHz on the CQ-18T and CQ-20B. USB stick: stereo.",
    mac: "Works.",
    ipad: "Yes, says Allen & Heath staff, with Stream Mode set to Multitrack.",
    iphone: "Not tested yet.",
    guide: "/guides/record/ah-cq",
  },
  {
    name: "Allen & Heath Avantis and Avantis Solo",
    usb: "No USB audio interface. Multitrack needs an option card, such as Dante (64x64 or 128x128) or Waves.",
    onboard: "Stereo only, as 24-bit 96 kHz WAV.",
    mac: "No multitrack over USB.",
    ipad: "No multitrack over USB. Through an option card: not tested yet.",
    iphone: "No multitrack over USB. Through an option card: not tested yet.",
    guide: "/guides/record/ah-avantis",
  },
  {
    name: "Soundcraft Ui24R",
    usb: "32 in and 32 out, 48 kHz. Bit depth not stated.",
    onboard: "22 channels to a USB stick (FAT32, up to 32 GB). The file format is not stated by the maker; a 2017 review says WAV or FLAC.",
    mac: "Works with no driver (maker).",
    ipad: "Not stated by the maker; not tested yet.",
    iphone: "Not stated by the maker; not tested yet.",
    guide: "/guides/record/ui24r",
  },
  {
    name: "Soundcraft Signature 12 MTK and 22 MTK",
    note: "Discontinued.",
    usb: "12 MTK: 14 in, 12 out. 22 MTK: 24 in, 22 out. 44.1 or 48 kHz, 24-bit.",
    onboard: "None.",
    mac: "Uses Core Audio; current macOS not listed by Soundcraft.",
    ipad: "Named by the maker, with a camera adapter; not tested yet.",
    iphone: "Not tested yet.",
    guide: "/guides/record/signature-mtk",
  },
  {
    name: "Yamaha TF1, TF3, TF5 and TF-Rack",
    usb: "34 in and 34 out, 48 kHz only, 24-bit.",
    onboard: "Stereo WAV to a USB hard disk or SSD (not a stick).",
    mac: "Class compliant (maker).",
    ipad: "Not stated by the maker; not tested yet.",
    iphone: "Not stated by the maker; not tested yet.",
    guide: "/guides/record/yamaha-tf",
  },
  {
    name: "Yamaha DM3 and DM3 Standard",
    usb: "Up to 18 in and 18 out, 48 or 96 kHz.",
    onboard: "Stereo WAV or MP3 to USB storage.",
    mac: "Yamaha says its driver is required.",
    ipad: "Not stated by Yamaha; not tested yet.",
    iphone: "Not stated by Yamaha; not tested yet.",
    guide: "/guides/record/yamaha-dm3",
  },
  {
    name: "Yamaha MG10XU, MG12XU, MG16XU and MG20XU",
    note: "Analog. Not the newer MGX, in the next row.",
    usb: "Stereo only: 2 in and 2 out, up to 192 kHz. Not multitrack.",
    onboard: "None.",
    mac: "USB Audio Class 2.0 compliant (maker).",
    ipad: "Yes with a camera adapter, stereo only (maker). A USB-C iPad: not tested yet.",
    iphone: "Not named by Yamaha: not tested yet.",
    guide: "/guides/record/yamaha-mg-xu",
  },
  {
    name: "Yamaha MGX12, MGX16, MGX12V and MGX16V",
    note: "Digital. The V models add video.",
    usb: "USB MAIN: 18 in and 16 out on the MGX16 (14 in, 12 out on the MGX12) with no driver; up to 22 x 22 (18 x 18) with Yamaha's driver. 44.1 to 96 kHz, 32-bit. The MGX16 sends 12 channel tracks at 88.2 or 96 kHz.",
    onboard: "microSD card: 16 tracks at 44.1 or 48 kHz, 8 at 88.2 or 96 kHz, 24-bit WAV.",
    mac: "Yamaha's guide installs its driver (TOOLS for MGX/URX). Yamaha also lists a class-compliant mode with fewer channels.",
    ipad: "Yes, named by Yamaha: recognized with no settings, over USB-C or a Lightning to USB 3 Camera Adapter. 16 channels plus a stereo pair on the MGX16.",
    iphone: "Yes, named by Yamaha: recognized with no settings, over USB-C or a Lightning to USB 3 Camera Adapter. 16 channels plus a stereo pair on the MGX16.",
    guide: "/guides/record/yamaha-mgx",
  },
  {
    name: "PreSonus StudioLive Series III",
    note: "Consoles, 32R, 24R and 16R.",
    usb: "64 in and 64 out (Native) or 34 x 34 (Compatibility), 44.1 or 48 kHz. 16R: 18 or more, depending on firmware.",
    onboard: "Consoles: 34 tracks to an SD or SDHC card (up to 32 GB; SDXC not supported). Racks: stereo only.",
    mac: "Works.",
    ipad: "Class compliant (PreSonus support). In 2021 the 64 x 64 mode crashed two iPad apps; PreSonus says both have since been fixed.",
    iphone: "PreSonus lists the iPhone in a general statement; not tested by us.",
    guide: "/guides/record/presonus-studiolive-iii",
  },
  {
    name: "Mackie DL32S, DL16S, DL32SE and DL16SE",
    usb: "32 in and 32 out (DL16S: 16 x 16), 48 kHz.",
    onboard: "None.",
    mac: "Class compliant. DL32S/DL16S: current macOS not listed by Mackie; SE: macOS 10.15 or higher.",
    ipad: "Not tested yet.",
    iphone: "Not tested yet.",
    guide: "/guides/record/mackie-dl32s",
  },
  {
    name: "Mackie DL32R",
    usb: "32 in and 32 out, 48 kHz.",
    onboard: "Up to 32 tracks with current firmware (older units may show 24 until updated; our reading), 16 or 24-bit at 48 kHz, as one multichannel WAV per take, split into files under 2 GB, to a spinning USB hard drive formatted by the DL32R (no thumb drive, no hub). The drive and a computer can't be used at the same time.",
    mac: "Class compliant; current macOS not listed by Mackie.",
    ipad: "Yes, with a camera adapter (manual).",
    iphone: "Not tested yet.",
    guide: "/guides/record/mackie-dl32r",
  },
  {
    name: "Zoom LiveTrak L-12, L-20 and L-20R",
    usb: "L-12: 14 in, 4 out. L-20: 22 in, 4 out. 44.1 or 48 kHz only; no USB audio at 96 kHz.",
    onboard: "SD card: 14 tracks (L-12) or 22 (L-20), WAV up to 24-bit 96 kHz (L-12: 12 tracks at 96 kHz).",
    mac: "Install Zoom's driver.",
    ipad: "Yes, named by Zoom, with the rear Class Compliant Mode switch on (we suggest setting it before power-on) and a Lightning camera adapter. USB-C: not tested yet.",
    iphone: "Yes, named by Zoom, with the rear Class Compliant Mode switch on (we suggest setting it before power-on) and a Lightning camera adapter. USB-C: not tested yet.",

    guide: "/guides/record/zoom-l12",
  },
  {
    name: "Pioneer DJ DJM-A9, V10, 900NXS2, 750MK2, 450 and 250MK2",
    note: "DJ mixers. Every USB send is a stereo pair.",
    usb: "6 stereo pairs (12 channels) on the A9, V10, 900NXS2 and 750MK2; 4 pairs (8 channels) on the 450 and 250MK2. What each pair carries is set in Pioneer's Setting Utility; the FX Send pair is fixed, except on the V10 and V10-LF.",
    onboard: "None for multitrack. Pioneer's DJM-REC iPhone app records the stereo mix.",
    mac: "A9: Pioneer installs only its Setting Utility on a Mac, no audio driver; class compliance not stated. The other five install Pioneer's audio driver (maker).",
    ipad: "No multitrack support from Pioneer. The A9 manual says not to connect mobile devices to its computer USB ports; the other five need a Mac driver.",
    iphone: "No multitrack support from Pioneer. The A9 manual says not to connect mobile devices to its computer USB ports; the other five need a Mac driver.",
    guide: "/guides/record/pioneer-djm",
  },
];

// The hub's own questions, from the hub's text and table. The page shows them and its FAQPage JSON-LD repeats them.
export const HUB_FAQS: readonly Faq[] = [
  {
    q: "Which digital mixers can multitrack record without a computer?",
    a: "Some can, with a card or a drive: the X32 with an X-LIVE card and the M32 with a DN32-LIVE card (SD cards), the WING with its WING-LIVE card, the SQ to a fast USB drive, the new Qu and the CQ to an SD card, the Qu Classic to a USB drive, the Ui24R to a USB stick, the StudioLive Series III consoles to an SD card, the Mackie DL32R to a hard drive and the Zoom LiveTrak to an SD card. Many others, such as the XR18, record only stereo or nothing by themselves.",
  },
  {
    q: "Can I multitrack record a mixer on an iPad or iPhone?",
    a: "Often, if the mixer sends its channels over USB as a class-compliant interface. Some makers say their mixers work with an iPad or iPhone; the table shows which, and says not tested yet where nobody has checked. The XR12, XR16, MR12 and Avantis have no USB audio interface, so they can't.",
  },
  {
    q: "Do I need a driver to record a mixer on a Mac?",
    a: "Usually not: most mixers in the table work on a Mac with no driver. The Yamaha DM3 needs Yamaha's driver, and for the Zoom LiveTrak, install Zoom's driver.",
  },
  {
    q: "How do I keep an iPhone or iPad charged while it records a mixer?",
    a: "The mixer powers nothing on the phone or tablet through its USB audio port. For a long show, use a powered USB-C hub, or a camera adapter that passes power through.",
  },
];

// The hub's own words, as Markdown with only **bold** and [links](...). The page renders them with InlineMarkdown and
// llms-full.txt prints them as they are, so the two never differ.
export const HUB_COPY = {
  title: "How to multitrack record a digital mixer",
  lede: "Most digital mixers can record every channel to its own track. How they do it differs a lot: over USB to a computer, to a card or stick in the mixer, or to an iPad or iPhone. This page lists what each mixer can do, and each guide shows the settings and routing step by step.",
  method: `Facts come from the makers' own manuals and spec pages where we could find them. Where only a forum or a retailer says it, we say so. Where nobody says, we write "not stated" or "unknown" instead of guessing. Researched November 2026; check your mixer's manual and firmware before a show. [Sources and method](${RESEARCH_URL}).`,
  pickTitle: "Pick your mixer",
  pickOthers: "Every other mixer, in the table",
  tableTitle: "What each mixer can record",
  tableIntro: `"Over USB" is what the mixer sends to a computer, iPad or iPhone. "With no computer" is what it records by itself. Words like card out and class compliant are in the [glossary](#glossary).`,
  waysTitle: "Three ways to record every channel",
  ways: [
    "**To a computer over USB.** The mixer acts as a USB audio interface, and a recording app on the computer (a [DAW](#glossary)) records each channel to its own track. On a Mac, most of the mixers above need no driver.",
    "**To a card or stick in the mixer.** Some mixers, or an option card in them, record many tracks to an SD card or a USB drive with no computer at all. Many others record only a stereo mix this way.",
    `**To an iPad, iPhone or Mac with an app.** A [class-compliant](#glossary) mixer can send its channels to an iPad or iPhone over a USB cable. Some makers say their class-compliant mixers work with an iPad or iPhone; the table shows which, and says "not tested yet" where nobody has checked.`,
  ],
  waysAfter: [
    `Whichever way you record, you also choose where in each channel the recording is taken: before or after the gain, the EQ and the fader. [Pre or post fader](${TAP_POINT_GUIDE}) explains each tap point, with pros and cons.`,
    "The mixer powers nothing on the phone or tablet through its USB audio port. For a long show, use a powered USB-C hub, or a camera adapter that passes power through, so the iPhone or iPad charges while it records.",
    `To record a gig on an iPhone or iPad with no laptop, see [Record a gig without a laptop](/guides/record-gig-without-laptop). To choose the app, [the best app to multitrack record a digital mixer on iPhone and iPad](${BEST_APP_GUIDE}) compares nine of them.`,
  ],
  fitsTitle: "Where ShowRecorder fits",
  fits: "ShowRecorder records every USB Channel from any class-compliant mixer, one WAV file per channel, on a USB-C iPhone or iPad. Names and colors from the mixer (Mixer Link) work only with the [XR18 and MR18](/mixers/xr18) and the [X32 and M32](/mixers/x32). Its X32 and M32 support has run only against an X32 emulator so far.",
  glossaryTitle: "Glossary",
} as const;

// The hub's section on recording the multitrack for a virtual soundcheck (#virtual-soundcheck). The XR18 and X32
// guides' virtual soundcheck sections link here. "Virtual soundcheck" describes the job; it is never an app's name. What it says
// of ShowRecorder is what `fits` above and lib/guide.ts say; what it says of SoundcheckPlayer is what soundcheckplayer.app
// says. The link to that site is added by the page (lib/site.ts imports this file, so it can't be built here).
export const VIRTUAL_SOUNDCHECK_ID = "virtual-soundcheck";
export const VIRTUAL_SOUNDCHECK_COPY = {
  title: "Record the multitrack for a virtual soundcheck",
  intro:
    "A virtual soundcheck plays a recorded show back through the mixer's channels over USB, so you can set the mix with no band on stage. It starts with the recording: one track per channel, from a show or a rehearsal.",
  steps: [
    "**Record every channel to its own track.** Any of the three ways above does it. ShowRecorder does it on an iPhone or iPad: every USB Channel to its own WAV file.",
    `**Record the raw input.** The playback comes back in at the same point, so the channel's trim, EQ and dynamics work on it as they did on the live input. [Pre or post fader](${TAP_POINT_GUIDE}) explains each tap point.`,
    "**Mark the songs.** In ShowRecorder, tap the flag at each song to drop a Marker, so you can find the song again.",
  ],
  playback: `To play it back, the mixer's channels take the USB returns in place of the stage inputs. The guides show where: [XR18 playback](${GUIDES_HUB}/xr18#xr18-playback-for-virtual-soundcheck) and [X32 playback](${GUIDES_HUB}/x32#x32-playback-for-virtual-soundcheck), or pick your mixer above.`,
  player:
    "SoundcheckPlayer, from the maker of ShowRecorder, plays the tracks back from an iPhone, iPad or Mac, each one on its own channel. It opens a ShowRecorder Take with its Markers. On an XR18 or MR18 it switches the channels to USB, and puts them back when you're done. It is in testing now.",
  playerLink: "SoundcheckPlayer, the virtual soundcheck app",
  // soundcheckplayer.app/virtual-soundcheck, that site's guide for an XR18 or MR18.
  guideLink: "How to do a virtual soundcheck, step by step",
} as const;

// The line under a guide in "Pick your mixer" when ShowRecorder has Mixer Link for it, linking to its ShowRecorder page.
export function pickMixerLink(productPage: string): string {
  return `Mixer Link: ShowRecorder takes the channel names and colors from this mixer ([how it works](${productPage})).`;
}

// Words the guides use, defined once on the hub; each guide links here.
export const GLOSSARY: readonly { term: string; def: string }[] = [
  { term: "Tap point", def: "The place in a channel where the recording feed is taken: the raw input, before or after EQ, or after the fader." },
  { term: "+M", def: "A tap marked +M follows the channel mute: a muted channel records silence. The XR18 shows these on each USB send." },
  { term: "Card out", def: "On the X32, the routing page that picks what the USB card sends, in blocks of 8 channels." },
  { term: "AES50", def: "Behringer and Midas's digital link to a stage box. On the X32, the AES50 blocks are the stage box inputs." },
  { term: "P16", def: "Behringer's personal monitor output. On the X32 its 16 slots each have a tap point, so they can stage signals for card out." },
  { term: "Class compliant", def: "Works without a driver: the computer, iPad or iPhone sees the mixer as a standard USB audio device." },
  { term: "2 x 2, 18 x 18, 32/32", def: "How many channels USB sends to the computer and back. A mixer left at 2 x 2 sends only 2." },
  { term: "DAW", def: "Digital audio workstation: the app on a computer that records and mixes, such as Reaper, Logic or Pro Tools." },
  { term: "Virtual soundcheck", def: "Playing a recorded show back through the mixer's channels over USB, to set the mix with no band on stage." },
  {
    term: "Mixer Link",
    def: "ShowRecorder takes each channel's name and color from the mixer, so every track is named for you. It works only with the XR18 and MR18 and the X32 and M32; the X32 and M32 support has run only against an X32 emulator so far.",
  },
  { term: "CoreAudio", def: "Apple's audio system on the Mac. A mixer that is CoreAudio compatible works on a Mac with no driver." },
];

// A mixer guide at /guides/record/<slug>. Its route, PAGES entry, title, llms.txt line and hub link all come from here.
export type MixerGuide = {
  slug: string;
  path: string;
  // The key of its PAGES entry (lib/metadata.ts), which the page passes to pageMetadata().
  pageKey: string;
  // The mixer's short name, for the title, the breadcrumb and the section headings: "X32".
  short: string;
  // Its own <title>, without the " - ShowRecorder" ending, when the usual one is too long (the L-12 and L-20).
  title?: string;
  // Its full <title> for search, used as it is with no " - ShowRecorder" ending (audit 2026-12-12): the maker, the
  // model, "multitrack recording" and the key topic, 60 characters or fewer (tests/guideTitles.test.ts).
  searchTitle?: string;
  // Its name as a link elsewhere, when "<maker> <short>" would be wrong (the Midas MR12 is not a Behringer).
  linkName?: string;
  // The full name, for the H1 and the article headline: "Behringer X32".
  mixer: string;
  // Its short facts in plain words, under its name in the hub's "Pick your mixer" list. From its hub rows.
  pick: string;
  description: string;
  // The day the guide was first published.
  published: string;
  // The ShowRecorder page for this mixer, which links back. Only mixers with Mixer Link have one (not the Qu).
  productPage?: string;
  // How many hub rows link to this guide, when it covers more than one (the Qu: new Qu and Qu Classic).
  hubRows?: number;
  faqs: readonly Faq[];
  faqsName: string;
  // The URLs in its Sources section, which the TechArticle data cites.
  sources: readonly string[];
  campaign: AppStoreCampaign;
  // The setting the tap-point guide's short answer names for this mixer.
  tapPick: string;
  // True for a mixer that can't multitrack: the XR12, XR16 and MR12 (no USB audio), the Yamaha MG XU (stereo-only
  // USB) and the Avantis (no USB audio; it multitracks only through an option card). Its title and H1 say "How to
  // record", and it has no "every USB Channel" or Mixer Link line.
  noMultitrack?: true;
};

// "<mixer> USB multitrack recording: settings and routing - ShowRecorder", the <title> of every mixer guide. A guide
// for a mixer that can't multitrack passes its own headline instead (see noMultitrack).
export function guideTitle(short: string, headline?: string): string {
  return headline ? `${headline} - ShowRecorder` : `${short} USB multitrack recording: settings and routing - ShowRecorder`;
}

// "How to multitrack record a Behringer X32", "... an Allen & Heath Qu": the H1, the article headline and the
// llms.txt line of every mixer guide. "How to record a ..." for a mixer that can't multitrack (the XR12).
export function guideHeadline(mixer: string, noMultitrack = false): string {
  return `How to ${noMultitrack ? "record" : "multitrack record"} ${/^[AEIOU]/.test(mixer) ? "an" : "a"} ${mixer}`;
}

// A guide's own headline and <title>, with its noMultitrack override or its own title applied.
export const headlineOf = (g: MixerGuide) => guideHeadline(g.mixer, g.noMultitrack);
export const titleOf = (g: MixerGuide) =>
  g.searchTitle ?? guideTitle(g.short, g.title ?? (g.noMultitrack ? headlineOf(g) : undefined));

// The makers of the mixers with a guide, as the start of each guide's full name (its `mixer`).
export const MAKERS = ["Allen & Heath", "Behringer", "Mackie", "Midas", "Pioneer DJ", "PreSonus", "Soundcraft", "Yamaha", "Zoom"] as const;
export function makerOf(g: MixerGuide): string {
  const maker = MAKERS.find((m) => g.mixer.startsWith(`${m} `));
  if (!maker) throw new Error(`No maker for the ${g.slug} guide`);
  return maker;
}

// "Behringer WING", "Allen & Heath SQ": a guide's mixer as a link to it, in the related-mixers block and on /features.
// A guide whose short name spans two makers (the XR12, XR16 and Midas MR12) gives its own linkName.
export const guideName = (g: MixerGuide) => g.linkName ?? `${makerOf(g)} ${g.short}`;

// The family a guide's mixer belongs to, for the related-mixers block: the maker, except that Behringer and Midas
// mixers share one family (the X32 and M32, the XR18 and MR18 are the same platform under two names).
export function familyOf(g: MixerGuide): string {
  const maker = makerOf(g);
  return maker === "Behringer" || maker === "Midas" ? "Behringer and Midas" : maker;
}

// Every guide, grouped by family, families and guides in MIXER_GUIDES order.
export function guideFamilies(): { family: string; guides: MixerGuide[] }[] {
  const families = new Map<string, MixerGuide[]>();
  for (const g of MIXER_GUIDES) families.set(familyOf(g), [...(families.get(familyOf(g)) ?? []), g]);
  return [...families].map(([family, guides]) => ({ family, guides }));
}

// Home > Recording guides > the page.
export function guideTrail(name: string, path: string): Crumb[] {
  return [
    { name: "Recording guides", path: GUIDES_HUB },
    { name, path },
  ];
}

export const guideBySlug = (slug: string) => MIXER_GUIDES.find((g) => g.slug === slug);
// The questions on the tap-point guide. The page shows these exact strings and its FAQPage JSON-LD repeats them.
export const TAP_POINT_FAQS: readonly Faq[] = [
  {
    q: "Should I record pre-fader or post-fader?",
    a: "For channel tracks you will mix later, record pre-fader: from the raw input, or after gain and trim but before EQ. A post-fader tap follows every fader move, and a fader that is down or a muted channel records a silent track. Use post-fader for mixes and buses.",
  },
  {
    q: "Does changing the gain during the show change my recording?",
    a: "Yes. Even the earliest tap is after the analog preamp, so a gain change changes the track level, and a clip at the preamp is in the file for good. Trim, EQ and fader moves don't reach the raw input tap.",
  },
  {
    q: "Which tap is best for virtual soundcheck?",
    a: "The raw input, before the digital trim. The playback comes back in at the same point, so the channel's trim, EQ and dynamics work on it as they did on the live input.",
  },
  {
    q: "Should I record pre-EQ or post-EQ?",
    a: "Pre-EQ, if you want to mix the tracks later: EQ and compression after the tap are baked in and can't be undone. Post-EQ gives tracks that sound like front of house, which suits a quick release or a streaming feed.",
  },
];

// The questions on the X32 guide.
export const X32_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can an X32 multitrack record without a computer?",
    a: "Only with the X-LIVE card. It records 8, 16 or 32 channels to two SD or SDHC cards, up to 32 GB each, as one multichannel 32-bit WAV per session: up to 200 minutes at 32 channels and 44.1 kHz. The top-panel USB stick port records stereo only, and the X-USB card can't record by itself.",
  },
  {
    q: "How do I send the main mix or buses to USB on an X32?",
    a: "Card out works in blocks of 8. Put the main mix or a bus in an Out 1-16 or P16 slot, with its tap point, then pick that block (for example Out 9-16) on the card out tab. On firmware 4.0 or later you can also point single User Out slots at those staged slots (per user reports; no Behringer manual describes it).",
  },
  {
    q: "Does the X32 USB card need a driver?",
    a: "Not on a Mac: Behringer says the X-USB and X-LIVE are CoreAudio compatible with no driver. On Windows, install Behringer's ASIO driver.",
  },
  {
    q: "Are the card's Local inputs pre or post fader?",
    a: "Before everything in the channel. The Local and AES50 blocks on card out are the raw inputs, after the preamp and converter, so the channel's EQ, dynamics and fader don't change them. Preamp gain does.",
  },
];

// The questions on the XR18 and MR18 guide.
export const XR18_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can an XR18 multitrack record without a computer?",
    a: "Not by itself. The XR18 has no USB port for a stick or drive, only the type-B audio port. Plug it into something that records over USB, such as a computer or an iPad, and it sends up to 18 channels, once the USB interface is set to 18 x 18.",
  },
  {
    q: "Does the XR18 need a driver on a Mac?",
    a: "No. Behringer says it is CoreAudio compatible on a Mac, and Midas says the same of the MR18. On Windows, install the maker's ASIO driver.",
  },
  {
    q: "How do I choose what goes to each USB channel on an XR18?",
    a: "Open Routing (the up and down arrow icon at the top of the Main View) and use the Inputs/USB grid: tap a box to move the orange dots, or pick the USB sends from the menu under the folder icon. Each USB send has its own source.",
  },
  {
    q: "Can I choose pre or post fader for each USB channel on an XR18?",
    a: "Yes. On the USB Sends page of Routing, each USB Send has its own Signal Source and Signal Tap: Analog, Input, Pre EQ, Post EQ, Pre Fader and Post Fader, most with a +M version that goes silent when the channel is muted. For a recording you will remix, pick Input. We saw this on a real XR18; Behringer's V1.0 manual doesn't describe it.",
  },
  {
    q: "Can the XR18 record to a USB stick?",
    a: "No. The XR18 and MR18 have no USB Type-A port for a stick or drive: the spec lists only one USB Type-B port, for audio and MIDI. To record with no laptop, plug it into an iPhone or iPad over USB instead. The XR12 and XR16 do record a stereo WAV to a USB stick.",
  },
  {
    q: "Can the XR12 or XR16 multitrack record?",
    a: "Not over USB. They have no USB audio interface. They record stereo to a USB stick.",
  },
  {
    q: "Why does my recorder see only 2 channels from the XR18?",
    a: "The USB interface can be set to 18 x 18 or 2 x 2 in Setup, on the Audio/MIDI tab. At 2 x 2 it sends only 2 channels. Set it to 18 x 18 for a multitrack.",
  },
  {
    q: "What sample rate does the XR18 record at?",
    a: "48 kHz by default, or 44.1 kHz, set in Setup on the Audio/MIDI tab. Mute the main LR fader before you change it, because pops can occur.",
  },
];

// The questions on the Qu guide, from docs/research/mixer-recording/ah-qu.md. There is no Qu product page, so the
// guide owns the iPad question. The first one is the question AI answers found nothing for (baseline 2026-11-06).
export const QU_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I multitrack record a Qu-16 to an iPad?",
    a: "Allen & Heath staff say yes: iOS sees a Qu as a class-compliant multichannel device, so a multichannel recording app sees its channels (a stereo app may see only the first two). We haven't tested it yet, and Allen & Heath doesn't name the iPad. The Qu-16 sends 24 channels over USB at 48 kHz; the Qu-24, Qu-32, Qu-SB and Qu-Pac send 32. The new Qu-5, Qu-6, Qu-7 and Qu-3 send 32 at 48 or 96 kHz with USB Stream Mode set to Multitrack.",
  },
  {
    q: "Can a Qu multitrack record without a computer?",
    a: "Yes. The new Qu records up to 16 channels at 96 kHz or 32 at 48 kHz to an SDHC card (up to 32 GB), one 24-bit WAV per channel. A Qu Classic records 18 tracks (16 mono plus a stereo pair), 48 kHz 24-bit WAV, to a USB drive with Qu-Drive; Allen & Heath says most USB sticks are too slow.",
  },
  {
    q: "Why does my app see only 2 channels from a Qu?",
    a: "On a new Qu, USB Stream Mode is probably on Stereo, which sends only USB 1 and 2. Set it to Multitrack in SETUP > Audio > Sync & USB. A Qu Classic has no stream mode, but a stereo app may see only the first two channels; use a multichannel recording app.",
  },
  {
    q: "Does a Qu need a driver?",
    a: "Not on a Mac: both generations work there with no driver. On Windows, install Allen & Heath's driver; on a new Qu, all 32 channels need ASIO.",
  },
  {
    q: "Is a Qu's USB recording pre or post fader?",
    a: "On a Qu Classic, USB takes each channel's Insert Send by default: directly after the preamp, with no channel processing. You can switch it to Direct Outs with one global source point. On a new Qu, patch the input direct outs to USB; they include all processing before the Direct Out Source point you pick.",
  },
];

// The questions on the Zoom LiveTrak L-12 and L-20 guide (#1080). Facts: docs/research/mixer-recording/zoom-livetrak-l12-l20.md.
export const ZOOM_L12_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I record a Zoom L-12 or L-20 to an iPhone or iPad?",
    a: "Yes, Zoom names both. Set the rear CLASS COMPLIANT MODE switch to ON and the MODE switch to AUDIO INTERFACE, at 44.1 or 48 kHz, before you turn the mixer on, and connect with Apple's Lightning to USB Camera Adapter. A USB-C iPhone or iPad is not named by Zoom and not tested yet.",
  },
  {
    q: "Can the L-12 or L-20 multitrack record without a computer?",
    a: "Yes, to an SD card: 14 tracks on the L-12 (12 at 96 kHz) and 22 on the L-20, as WAV files at 16 or 24-bit, up to 96 kHz. Each file starts a new one when it passes 2 GB, with no gap.",
  },
  {
    q: "Does the L-12 or L-20 need a driver on a Mac?",
    a: "Install Zoom's driver. Zoom's manual has you install it on a Mac and on Windows, and ties the driver-free Class Compliant Mode only to iOS. Whether a Mac works with no driver is not stated by Zoom.",
  },
  {
    q: "Can I record the L-12 or L-20 at 96 kHz over USB?",
    a: "No. At 96 kHz the audio interface is off; only the SD card records. Over USB the L-12 and L-20 run at 44.1 or 48 kHz, 24-bit.",
  },
  {
    q: "Can I choose which channels go to each USB channel on the L-12 or L-20?",
    a: "No. The order is fixed: each input channel goes to the USB channel with the same number, and the master L/R comes last. No monitor mix can go to USB or the SD card. Zoom's driver version 2 can move the master to computer channels 1 and 2, on a Mac or Windows only.",
  },
  {
    q: "Are L-12 and L-20 recordings pre or post fader?",
    a: "Pre-fader and after each channel's compressor; before the EQ too, per Zoom's block diagrams (our reading). Leave the COMP knob at zero for clean tracks. On the L-20, MENU > REC/PLAY > REC SOURCE = PRE COMP gives uncompressed SD tracks; USB tracks still follow the compressor (per Zoom's block diagram).",
  },
  {
    q: "Why does my iPhone or computer see no audio from the L-12 or L-20?",
    a: "Check the rear switches: MODE must be AUDIO INTERFACE, SAMPLE RATE 44.1 or 48 kHz (at 96 kHz the audio interface is off), and for an iPhone or iPad CLASS COMPLIANT MODE must be ON. MODE and SAMPLE RATE are read at power-on (Zoom); set CLASS COMPLIANT MODE before power-on too (our advice). Change them with the mixer off, then turn it on again.",
  },
  {
    q: "Where do I get the Zoom L-12 driver for a Mac or Windows?",
    a: "From the L-12 support page on Zoom's site. Zoom lists an L-12 Driver for the Mac (macOS 10.14 to 26) and for Windows (64-bit Windows 10 and 11). Install it, then connect the L-12 with the MODE switch on AUDIO INTERFACE. An iPhone or iPad needs no driver: set CLASS COMPLIANT MODE to ON instead.",
  },
  {
    q: "What SD card does the Zoom L-12 or L-20 need?",
    a: "SD (16 MB to 2 GB), SDHC (4 to 32 GB) or SDXC (64 to 512 GB), per Zoom's specifications for both mixers. The L-12 manual says to format a new card, or one formatted on a computer, in the mixer first (MENU > SD CARD > FORMAT), and again before you record at 96 kHz. Zoom's support page also lists compatible SDHC and SDXC cards.",
  },
];

// The questions on the Mackie DL32R guide (#1079). Facts: docs/research/mixer-recording/mackie-dl32r.md.
export const DL32R_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I multitrack record a Mackie DL32R to an iPad or iPhone?",
    a: "Mackie's manual names the iPad: \"you may stream audio directly to and from an iPad using the iPad camera connection kit.\" The DL32R sends 32 channels at 48 kHz as a class-compliant USB device. Mackie doesn't name the iPhone, and nobody has tested one with a DL32R yet. The manual dates from 2015, so a USB-C iPad is not tested yet either.",
  },
  {
    q: "Can a DL32R multitrack record without a computer?",
    a: "Yes, to a USB hard drive on its USB A port: 16 or 24-bit at 48 kHz, as one multichannel WAV per take, split into files under 2 GB with no gap. Mackie's 2026 Master Fader guide (V5.1) says 1 to 32 tracks; the 2015 spec table says 1 to 24 (see the guide). Mackie says to use a spinning hard drive or a Pro SSD, formatted by the DL32R, not a thumb drive, and no USB hub.",
  },
  {
    q: "Can the DL32R record to a drive and a computer at the same time?",
    a: "No. Mackie: \"USB A and USB B connectors may NOT be used simultaneously.\" A drive on USB A takes priority and interrupts a computer recording, and the computer won't see the DL32R again until you unplug and replug USB B.",
  },
  {
    q: "Does the DL32R need a driver?",
    a: "Not on a Mac: it is USB Audio Class 2.0 compliant, and Mackie says a Mac should work with no extra driver. Mackie's 2015 list stops at OS X 10.11, so current macOS is not listed. On Windows, Mackie says a driver installation is required.",
  },
  {
    q: "Is DL32R USB recording pre or post fader?",
    a: "For the channels, pre-fader either way. The default source, Mic Pre, is straight after the analog preamp: before digital trim, HPF, gate, compressor, EQ, mute and fader. Channel Post-DSP comes after the HPF, gate, compressor and EQ, before mute and fader (per Mackie's block diagram). You pick one per USB slot in I/O Patch > USB.",
  },
  {
    q: "How do I record the main mix along with the channels on a DL32R?",
    a: "In Master Fader, open I/O Patch, the USB tab, and patch Main L/R (post-fader, or Pre-Fader) to two USB slots. With all 32 inputs in use there are no spare slots, so a stereo mix costs two input tracks.",
  },
];

// The questions on the Behringer WING guide (#1066). Facts: docs/research/mixer-recording/wing.md.
export const WING_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I record a Behringer WING to an iPhone or iPad?",
    a: "Not tested yet. Behringer names no iPhone or iPad for USB audio. For the iPad, forum reports differ: one user says their iPads work with a WING Rack, another says three iPads on iOS 18 did not. Nobody has reported an iPhone. Test yours before a show.",
  },
  {
    q: "Does the WING need a driver on a Mac?",
    a: "One forum user reports it works on a Mac with no driver; Behringer doesn't say. Behringer offers an ASIO driver for Windows only.",
  },
  {
    q: "Can the WING multitrack record without a computer?",
    a: "Yes. Every WING model comes with the WING-LIVE card: up to 64 channels at 48 kHz, 32-bit, onto two SD cards (32 each). Each card writes one multichannel WAV per session, which Behringer's LiveSessions app splits into tracks. The front USB port also records 2 or 4 tracks to a USB stick.",
  },
  {
    q: "How do I route channels to USB on a WING?",
    a: "On ROUTING > OUTPUTS, pick the USB output group and choose a source for each slot, 1 to 48. Any source can go in any slot: raw inputs, buses, the mains, or a User Signal copy of a channel. Behringer doesn't say what the slots carry out of the box, so check and patch every slot yourself.",
  },
  {
    q: "Why does my computer see only 2 or 8 channels from the WING?",
    a: "Check SETUP > AUDIO > USB AUDIO: it sets 2 x 2, 8 x 8, 16 x 16, 32 x 32 or 48 x 48 channels. If the WING shows up as a disk instead (a red OS or DATA tag on its screen), eject that disk on the computer to get USB audio back.",
  },
  {
    q: "Can I record a WING over USB while it records to the SD cards?",
    a: "Behringer doesn't say outright. Its manual describes USB AUDIO only as the number of channels a computer sees, and the USB and WLIVE REC groups on ROUTING > OUTPUTS as separate outputs with their own sources, so patching the USB slots leaves the SD recording's slots as they were (our reading). Make the change before the show, not during an SD recording, and check that the WING-LIVE meters still move.",
  },
  {
    q: "Are WING recordings pre or post fader?",
    a: "You choose. A raw input (Local In, AES50) on a USB slot is taken after the preamp gain, with no channel processing. For a channel, make a User Signal: it copies the channel at its TAP point (INPUT, FILTER, TAP 3 to 5, PRE FDR, POST FDR or POST PROC) or post-fader.",
  },
  {
    q: "How do I do a virtual soundcheck on a WING?",
    a: "Each channel has a MAIN and an ALT input. Patch the live source to MAIN and the playback (USB Audio from a computer, WLIVE PLAY from the SD cards) to ALT on ROUTING > CHANNELS, then switch all channels at once with SETUP > AUDIO > INPUT SELECT.",
  },
  {
    q: "What format does a USB stick or SD card need for the WING?",
    a: "SD cards for WING-LIVE: FAT32, with a 32 kB cluster (allocation unit) size. The WING can format cards of up to 32 GB itself. For the USB stick recorder, Behringer's manual names no file system. It asks for a FAT32 stick for firmware updates, so FAT32 is the safe choice (our advice). The stick recorder writes WAV files.",
  },
  {
    q: "Can I record a WING to a USB stick?",
    a: "Yes, but only 2 or 4 tracks: the front USB port records WAV files at 16 or 24-bit, at the console's sample rate. For 4 tracks or 24-bit, set SETUP > GENERAL > USB HOST SPEED to HS; on FS it records 2 tracks at 16-bit. For every channel, record over the rear USB port to a computer (up to 48 channels) or to the WING-LIVE SD cards (up to 64).",
  },
];

// The questions on the Midas M32 guide (#1065). Facts: docs/research/mixer-recording/m32.md, and x32.md where it
// says the X32 facts apply (labeled).
export const M32_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can an M32 multitrack record without a computer?",
    a: "Only with the DN32-LIVE card, fitted to the M32 LIVE and M32R LIVE. It records 8, 16 or 32 channels to two SD or SDHC cards (FAT32, up to 32 GB each), as uncompressed multichannel 32-bit WAV at the console's 44.1 or 48 kHz: up to 200 minutes at 32 channels and 44.1 kHz on two 32 GB cards. The top-panel USB stick port records stereo only, and the DN32-USB card can't record by itself.",
  },
  {
    q: "Is recording an M32 the same as recording an X32?",
    a: "Mostly. The M32 shares the X32's routing and firmware family, and its manual describes the same card out tab, in blocks of 8. The differences are the cards: Klark Teknik's DN32-USB (USB only) and DN32-LIVE (USB plus two SD slots) instead of Behringer's X-USB and X-LIVE.",
  },
  {
    q: "Does the DN32-USB card need a driver on a Mac?",
    a: "No. Klark Teknik calls the DN32-USB class compliant and CoreAudio compatible, with no driver required. On Windows, install the ASIO driver.",
  },
  {
    q: "Can I record an M32 to an iPhone or iPad?",
    a: "Not documented, and not tested yet. No Midas or Klark Teknik document lists iOS or iPadOS for the DN32-USB or DN32-LIVE. The DN32-USB is class compliant, which suggests it may work, but that is not a confirmation.",
  },
  {
    q: "How do I send the main mix or buses to USB on an M32?",
    a: "Card out works in blocks of 8. Put the main mix or a bus in an Out 1-16 or P16 slot, with its tap point, then pick that block (for example Out 9-16) on the card out tab. User Out routing on firmware 4.x probably works as on the X32, per user reports (our reading); no Midas document describes it.",
  },
  {
    q: "What format does a USB stick need for an M32?",
    a: "FAT. The M32 manual asks for a FAT-formatted stick (FAT12, FAT16 or FAT32) in the top-panel USB port. It records stereo, 16-bit, at the console's 44.1 or 48 kHz, up to 2 GB per file: about three hours (M32 LIVE guide). The DN32-LIVE card's SD or SDHC cards are separate: FAT32, 1 to 32 GB per slot.",
  },
  {
    q: "Can I record an M32 to USB?",
    a: "Yes, two ways. The top-panel USB stick port records a stereo mix only (the main L and R by default). For every channel, fit a DN32-USB or DN32-LIVE card and record over its USB port to a computer: up to 32 channels at once. The DN32-LIVE also records to two SD cards with no computer.",
  },
];

// The questions on the Mackie DL32S and DL16S guide (#1078). Facts: docs/research/mixer-recording/mackie-dl32s.md.
export const MACKIE_DL32S_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I record a Mackie DL32S to an iPhone or iPad?",
    a: "Not tested yet. Mackie doesn't name the iPhone or iPad for the DL32S or DL16S. The mixer is a USB Audio Class 2.0 compliant device that works on a Mac with no driver, so an iPhone or iPad may work, but nobody has tested it. Master Fader, Mackie's iOS app, controls the mixer; Mackie says recording happens outside Master Fader, so you need a recording app.",
  },
  {
    q: "Can the DL32S multitrack record without a computer?",
    a: "No. The DL32S has no onboard recorder: Mackie's manual says recording and playback need a computer connected to its USB-B port. The DL32R is the Mackie DL mixer that records to a USB hard drive by itself.",
  },
  {
    q: "Does the DL32S need a driver?",
    a: "Not on a Mac: Mackie says it is an audio class 2.0 compliant device that should work with no additional drivers. Mackie lists macOS 10.13 and 10.14; newer macOS is not listed. On Windows, install Mackie's driver.",
  },
  {
    q: "How do I choose what goes to each USB channel on a DL32S?",
    a: "In Master Fader, open I/O Patch (upper right of the navigation bar) and the USB tab. Rows are sources and columns are destinations; tap a crosshair to patch. Any source can go to any USB channel. By default, Mic Pre 1-32 go to USB 1-32.",
  },
  {
    q: "Is the DL32S's USB recording pre or post fader?",
    a: "By default it is the Mic Pre: after the analog gain, before the Digital Trim, polarity, high pass filter, gate, compressor, EQ, mute and fader. Patch Channel Post-DSP instead for tracks after the EQ and dynamics, still before the mute and fader. Main L/R is offered pre-fader and post-fader.",
  },
  {
    q: "Can I record the main mix with the channels on a DL32S?",
    a: "Yes. Patch Main L/R (pre or post fader) to two USB channels in I/O Patch > USB, as Mackie's own example does. On the DL32S the mix takes two of the 32 USB channels, which leaves 30 for inputs.",
  },
  {
    q: "How do I play tracks back into a DL32S for a virtual soundcheck?",
    a: "Each channel has an Input A, the mic pres by default, and an Input B, the USB returns by default. Play the tracks from the computer over USB and switch the channels to Input B; switch back to Input A for the show.",
  },
  {
    q: "What sample rate does the DL32S record at?",
    a: "48 kHz only. USB carries 16 or 24-bit; the recording app picks which (our reading: Mackie doesn't say).",
  },
];

// The questions on the Soundcraft Ui24R guide (#1072). Facts: docs/research/mixer-recording/soundcraft-ui24r.md.
export const UI24R_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I record a Soundcraft Ui24R to an iPhone or iPad?",
    a: "Soundcraft doesn't say: not tested yet. Harman says a Mac sees the Ui24R as an audio interface with no driver, but no Soundcraft or Harman document names the iPhone or iPad.",
  },
  {
    q: "Can the Ui24R multitrack record without a computer?",
    a: "Yes, up to 22 tracks to a USB drive in the front MEDIA - REC socket. Harman asks for a FAT32 drive of 32 GB or less that reads and writes at 25 MB/s or faster. The file format is not stated by Soundcraft; a 2017 review says WAV or FLAC, set in the settings page.",
  },
  {
    q: "How do I multitrack record a Ui24R to a USB drive?",
    a: "Plug the drive into the front MEDIA - REC socket. The Ui24R records up to 22 tracks, which any DAW can import, and it also makes 2-track stereo recordings. Harman asks for a drive formatted FAT32, 32 GB or less, that reads and writes at 25 MB/s or faster; the manual says multitrack playback from the drive needs USB 3.0 at 25 MB/s. An SD or microSD card in a USB adapter also works (FAT32, 32 GB or less, UHS-3 or V30).",
  },
  {
    q: "What format does a USB drive need for the Ui24R?",
    a: "FAT32 only, 32 GB or less, reading and writing at 25 MB/s or faster (Harman). A fast FAT32 stick of 32 GB or less is getting hard to find; an SD or microSD card in a USB adapter, FAT32 and 32 GB or less, also works.",
  },
  {
    q: "Does the Ui24R need a driver on a Mac?",
    a: "No. Harman: \"Yes, the Ui24R is Core Audio compliant. If you are using a Mac, the Mac will recognize the Ui24R as an Audio Interface automatically.\" Windows needs the Soundcraft Multi-Channel USB Audio Driver, V3.20 or later.",
  },
  {
    q: "Which USB channel is each input on the Ui24R?",
    a: "The map is fixed: USB 1-2 are the Master L/R, USB 3-10 are AUX 1-8, and USB 11-32 are inputs 1-22. So input 1 arrives on USB 11. No USB send patching is needed or possible.",
  },
  {
    q: "Are Ui24R recordings pre or post fader?",
    a: "Pre-fader. Harman: \"Recording from channels will only be pre-fader, pre-processing.\" Harman's quote comes from an article that covers the Si and Ui series. The preamp gain is in the recording; the channel EQ, dynamics and fader are not (our reading). For a post-fader or processed track, use an AUX set to POST and POST PROC as a group, and record its USB channel (3-10).",
  },
  {
    q: "What sample rate does the Ui24R record at?",
    a: "48 kHz over USB to a computer. Harman says Pro Tools \"Sample Rate NEEDS to be 48kHz\". The sample rate of the onboard USB drive recorder and the USB bit depth are not stated by Soundcraft.",
  },
  {
    q: "How do I play a Ui24R recording back for a virtual soundcheck?",
    a: "From a computer, go to SETTINGS > PATCHING > CHANNELS, pick USB DAW 1-16 or 17-32 at the top, and use Patch 1:1 or patch each channel. From the USB drive, turn on the Soundcheck patch in SETTINGS > PATCHING > OVERVIEW or on the PLAYER > MULTITRACK page.",
  },
];

// The questions on the Allen & Heath CQ guide (#1070). Facts: docs/research/mixer-recording/ah-cq.md.
export const AH_CQ_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I record an Allen & Heath CQ to an iPhone or iPad?",
    a: "An iPad, yes, says Allen & Heath staff: the CQ's USB-B audio interface is class compliant. Set Stream Mode to Multitrack first, or the iPad sees only 2 channels. Allen & Heath doesn't name the iPhone, and we haven't tested either yet.",
  },
  {
    q: "Why does my CQ show only 2 channels?",
    a: "Stream Mode is set to Stereo. Go to CONFIG > Digital Audio > USB/SD and set Stream Mode to Multitrack. Stereo sends only one stereo pair, for phones and tablets that can't take more.",
  },
  {
    q: "How many channels does a CQ send over USB?",
    a: "The CQ-12T sends 16 channels to the computer and takes 16 back. The CQ-18T sends 24 and takes 22. The CQ-20B sends 24 and takes 24. All three run at 48 or 96 kHz.",
  },
  {
    q: "Can the CQ multitrack record without a computer?",
    a: "Yes, to an SD card (SDHC, up to 32 GB, UHS-I, class 10). The CQ-12T records 16 tracks. The CQ-18T and CQ-20B record 24 at 48 kHz, or 16 at 96 kHz. Each track is a mono 24-bit WAV file. A USB stick in the USB-A port records only stereo.",
  },
  {
    q: "Which USB channel is each input on the CQ?",
    a: "Mono inputs are fixed: input 1 goes to USB 1, input 7 to USB 7, and so on. The last few USB channels are stereo pairs you choose in CONFIG > Digital Audio > USB/SD > Channel Assignment. The last pair is the main mix (Main LR) out of the box.",
  },
  {
    q: "Are CQ recordings pre or post fader?",
    a: "Pre-fader, users report. One setting, Source Point, chooses how much channel processing goes to USB and SD: none, some or all. Users say there's no post-fader option, and we couldn't confirm one. To record a mix after the faders, put Main LR or an output mix in one of the stereo pairs.",
  },
  {
    q: "How do I play a CQ recording back for a virtual soundcheck?",
    a: "Go to CONFIG > INPUTS, select the channels, and set Input Source to USB/SD. The channels then play from the computer over USB, or from the SD card while the CQ is playing a multitrack.",
  },
];

// The questions on the PreSonus StudioLive Series III guide (#1077). Facts: docs/research/mixer-recording/presonus-studiolive-iii.md.
export const STUDIOLIVE_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I record a StudioLive Series III to an iPhone or iPad?",
    a: "PreSonus says its USB mixers work with iPads and iPhones for recording, with no driver, and lists the StudioLive Series III. That is a general statement, not a test of each device, and we haven't tested a StudioLive yet. In 2021 some iPad apps crashed on launch with all 64 channels; PreSonus says the two it named have since been fixed. If yours crashes, try Compatibility Mode (our advice).",
  },
  {
    q: "Can a StudioLive Series III record without a computer?",
    a: "The consoles can: 34 tracks (channels 1-32 and a stereo mix) to an SD or SDHC card of up to 32 GB, formatted FAT32. PreSonus asks for Class 10 U3 cards and says SDXC cards are not supported. The rack mixers record only stereo to SD.",
  },
  {
    q: "Which USB channel is each input on a StudioLive?",
    a: "By default, USB 1-32 carry channels 1-32, and on the 32-channel models USB 39-40 carry the main mix. In Compatibility Mode the main mix moves to USB 33-34. You can change any USB channel in Home > Audio Routing > Digital Patching > USB Sends.",
  },
  {
    q: "Why does my StudioLive show 64 USB channels but only mix 32?",
    a: "The 64 x 64 is a pool of USB slots to choose from, not 64 mixing channels. The 32-channel models mix 32 inputs; only the 64S mixes 64. Compatibility Mode cuts USB to 34 x 34 for computers that struggle with 64.",
  },
  {
    q: "Are StudioLive recordings pre or post fader?",
    a: "PreSonus doesn't say where the default USB and SD input tracks are taken. Record a short test, move a fader and the EQ, and listen (our advice). For a known point, send a FlexMix set to Pre 1, Pre 2 or Post to a spare USB channel.",
  },
  {
    q: "What sample rate does a StudioLive Series III record at?",
    a: "48 kHz (the default) or 44.1 kHz, set in Home > System > Sample Rate. The converters are 24-bit; PreSonus doesn't state the USB bit depth.",
  },
  {
    q: "How do I play a StudioLive recording back for a virtual soundcheck?",
    a: "Over USB, press and hold a channel's USB Input Source button and press the Select button of each channel to play back. From the SD card, press Soundcheck, pick the session and press Recall. Press Soundcheck again, or switch the channels back to Analog, for the show.",
  },
];

// The questions on the Allen & Heath SQ guide (#1068). Facts: docs/research/mixer-recording/ah-sq.md.
export const AH_SQ_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I record an Allen & Heath SQ to an iPhone or iPad?",
    a: "Not tested yet. Allen & Heath says the SQ's USB-B interface needs no driver on any device that supports class-compliant audio, but it doesn't name the iPhone or iPad. A Mac works with no driver.",
  },
  {
    q: "Can an SQ multitrack record without a computer?",
    a: "Yes, with SQ-Drive: up to 16 tracks at 96 kHz or 32 at 48 kHz, one 24-bit WAV per track, to a drive in the SQ's USB-A socket. Use a fast external hard drive or SSD; Allen & Heath says most USB sticks are too slow. Only the USB channels you patched are recorded.",
  },
  {
    q: "How many channels does the SQ send over USB?",
    a: "32 to the computer and 32 back, at 48 or 96 kHz. Set the rate in Setup > Audio > Digital I/O > USB Sample Rate. A Mac needs no driver; Windows needs Allen & Heath's ASIO driver for all 32.",
  },
  {
    q: "Which USB channel is each input on the SQ?",
    a: "You choose, in the I/O screen. After a Standard reset (in Setup, on the Role tab), USB 1-2 carry the main mix and the channels follow. Other setups may differ, and Allen & Heath doesn't say which channel lands on USB 3, so check I/O before the show.",
  },
  {
    q: "Are SQ recordings pre or post fader?",
    a: "You choose. The channel direct outs have one Direct Out Source for every channel, from Post Preamp (only the preamp gain) to Post Delay (all processing), and switches for following the faders and mutes. For tracks you can mix later, pick Post Preamp and leave the fader and mute following off (our advice).",
  },
  {
    q: "How do I play an SQ recording back for a virtual soundcheck?",
    a: "Send each track out on its own USB output in your recording app. On the SQ, press I/O > Inputs > Input Channel and patch the USB sockets to the channels. Save that patch in an input patch library (press Library) so you can switch between the stage and USB in one step.",
  },
];

// The questions on the Soundcraft Signature MTK guide (#1073). Facts: docs/research/mixer-recording/soundcraft-signature-mtk.md.
export const SIGNATURE_MTK_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I record a Soundcraft Signature MTK to an iPhone or iPad?",
    a: "An iPad, yes, says Soundcraft: the USB port works with \"an iPad (using a Camera Connectivity Kit)\". Soundcraft doesn't name the iPhone. We haven't tested either one with a Signature MTK yet.",
  },
  {
    q: "How many channels does a Signature MTK send over USB?",
    a: "The Signature 12 MTK sends 14 channels to the computer and takes 12 back. The 22 MTK sends 24 and takes 22. Both run at 44.1 or 48 kHz, up to 24-bit, over USB 2.0.",
  },
  {
    q: "Why does my Signature mixer show only 2 channels over USB?",
    a: "Check that its name ends in MTK. The Signature 16 and 22 without MTK have only 2-track USB: the main mix or Aux 1-2. Only the 12 MTK and 22 MTK send every input.",
  },
  {
    q: "Can the Signature MTK record without a computer?",
    a: "No. It has no card slot or USB drive recorder. The USB-A socket on the 22 MTK is for power only, \"Not for data\". You need a computer or an iPad on its USB-B port.",
  },
  {
    q: "Which USB channel is each input on the Signature MTK?",
    a: "The map is fixed. Input channel 1 is USB 1, input 2 is USB 2, and so on. On a stereo channel, left is the odd number and right the even one. The Master L/R mix is on the last two USB channels: 13-14 on the 12 MTK, 23-24 on the 22 MTK.",
  },
  {
    q: "Are Signature MTK recordings pre or post fader?",
    a: "Pre-fader. Soundcraft: input channels \"ALWAYS send their post-gain, pre-EQ signal\" to USB. The gain knob changes the recording. The EQ and the fader don't, and on the 22 MTK the mute doesn't either. Only the Master L/R pair is post-fader.",
  },
  {
    q: "How do I play a Signature MTK recording back for a virtual soundcheck?",
    a: "Send each track out of the computer on the USB channel with the same number as its input. Then press the USB RTN button on each channel. The USB audio then replaces that channel's input (on the 22 MTK, just after the gain knob). Turn off record on your tracks before you press play.",
  },
];

// The questions on the Behringer XR12 / XR16 and Midas MR12 guide (#1067). Facts:
// docs/research/mixer-recording/xr12-xr16-mr12.md. These mixers have no USB audio, so the answers say so plainly.
export const XR12_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I multitrack record a Behringer XR12, XR16 or Midas MR12?",
    a: "No. These mixers have no USB audio interface, so they can't send each channel to a computer, iPhone or iPad. They record only a stereo mix (2 tracks) to a USB flash drive. To record every channel on its own track, use an XR18 or MR18.",
  },
  {
    q: "Can I record an XR12, XR16 or MR12 on an iPhone or iPad?",
    a: "Not the channels: there is no USB audio to send. The X AIR and M AIR apps (tablet, phone and computer) only control the mixer, over Wi-Fi or a network cable. To keep a recording, plug a USB flash drive into the mixer and record the stereo mix.",
  },
  {
    q: "What file does the XR12, XR16 or MR12 record to the USB stick?",
    a: "A stereo WAV file. Behringer gives the XR12 as 16-bit at 44.1 or 48 kHz. Midas gives the MR12 as 16-bit at 44.1 or 48 kHz, matching the mixer's sample rate. For the XR16, Behringer says only \"stereo files\".",
  },
  {
    q: "How do I change the sample rate on an XR12, XR16 or MR12?",
    a: "In the app, open the Setup page and the Audio/MIDI tab. The mixer runs at 48 kHz unless you change it to 44.1 kHz. Pull down or mute the main fader (Main LR) first, or the speakers may pop.",
  },
  {
    q: "Can I do a virtual soundcheck with an XR12, XR16 or MR12?",
    a: "Not with separate tracks. The mixer plays a stereo file from the USB stick back into one stereo channel, so you hear the whole mix, not each instrument on its own fader.",
  },
];

// The questions on the Yamaha TF guide (#1074). Facts: docs/research/mixer-recording/yamaha-tf.md.
export const YAMAHA_TF_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I record a Yamaha TF to an iPhone or iPad?",
    a: "Yamaha doesn't say, and we haven't tested it yet. Yamaha says a Mac needs no driver, but no Yamaha document names the iPhone or iPad for the USB TO HOST socket. The separate iPad socket on top plays music in from an iPhone or iPad, and records 2 tracks to a USB hard disk. It isn't a multitrack connection.",
  },
  {
    q: "How many tracks can a Yamaha TF record?",
    a: "34 over USB to a computer: channels 1-32 on USB 1-32, plus one stereo pair on USB 33-34: the main mix, a pair of AUX mixes (the monitor mixes) or a MATRIX pair (extra output mixes). Channels 33-40 and the stereo inputs can't be recorded. On its own, with no computer, the TF records only 2 tracks to a USB hard disk or SSD.",
  },
  {
    q: "Does the Yamaha TF need a driver on a Mac?",
    a: "No. Yamaha's TF recording guide says a Mac uses a class compliant driver, so nothing needs installing. Windows needs the Yamaha Steinberg USB Driver.",
  },
  {
    q: "What sample rate does the Yamaha TF record at?",
    a: "48 kHz, 24-bit. Set your computer or recording app to 48 kHz. If they don't match, the TF shows \"USB Sample Rate Mismatch\".",
  },
  {
    q: "Are Yamaha TF recordings pre or post fader?",
    a: "You choose, for each channel, in CH VIEW: Pre DG, Pre HPF, Pre Fader or Post ON. Yamaha's recording guide suggests Pre DG, which records the input with no EQ, dynamics or effects. Yamaha doesn't say which point a new console starts on, so check every channel before the show.",
  },
  {
    q: "How do I play a TF recording back for a virtual soundcheck?",
    a: "Play the tracks from your app on USB 1-32. On the TF, open the INPUT screen, press the Menu key and pick All USB. That switches the channels on the current layer to USB, so do it once for each layer.",
  },
];

// The questions on the Yamaha DM3 guide (#1075). Facts: docs/research/mixer-recording/yamaha-dm3.md.
export const YAMAHA_DM3_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I record a Yamaha DM3 to an iPhone or iPad?",
    a: "Yamaha doesn't say, and we haven't tested it yet. Yamaha says its Yamaha Steinberg USB Driver is needed to work with a computer, and it offers that driver only for the Mac and Windows. An iPhone or iPad works only with a mixer that is class compliant (works without a driver). The DM3 StageMix iPad app controls the mixer over Wi-Fi; it doesn't record.",
  },
  {
    q: "How many tracks can a Yamaha DM3 record?",
    a: "18 over USB to a computer: inputs 1-16 plus the main stereo mix, out of the box. Each USB port can be repatched, for example to a MIX bus (one of the monitor mixes). On its own, with no computer, the DM3 records only 2 tracks to a USB drive.",
  },
  {
    q: "Does the Yamaha DM3 need a driver on a Mac?",
    a: "Yamaha says so: \"It is necessary to install Yamaha Steinberg USB Driver in order to communicate with a computer.\" The DM3 downloads page has it for the Mac (V3.1.7 for macOS 11 to 26) and for Windows (V2.1.9).",
  },
  {
    q: "Why does my DM3 show only 12 tracks?",
    a: "The USB Driver Mode is set to Mode2, which splits USB into four smaller devices instead of one, the biggest with 12 channels. On the SETUP screen, set Driver Mode in the USB section to Mode1 for 18 in and 18 out. The console asks to restart.",
  },
  {
    q: "What sample rate does the Yamaha DM3 record at?",
    a: "48 kHz or 96 kHz: the leader clock, set in SETUP > Word Clock. Set your computer or app to the same rate. If they don't match, the DM3 shows \"USB Sample Rate Mismatch\". Yamaha gives the USB bit depth as 32-bit.",
  },
  {
    q: "Are Yamaha DM3 recordings pre or post fader?",
    a: "Pre fader, by our reading of Yamaha's block diagram: USB 1-16 carry the input jacks' sound before the channel's EQ and fader. There is no setting for it, and Yamaha's text doesn't say, so record a 30 s test with some EQ on a channel and listen back. The main mix on USB 17-18 is after the faders.",
  },
  {
    q: "How do I play a DM3 recording back for a virtual soundcheck?",
    a: "Play the tracks from your app to USB 1-16. On the DM3, go to SETUP > Patch, touch INPUT, open the menu and touch All USB. Channels 1-16 then play from the computer. Touch All INPUT to go back.",
  },
  {
    q: "Which USB driver does the Yamaha DM3 need on Windows?",
    a: "The Yamaha Steinberg USB Driver, V2.1.9, for 64-bit Windows 10 or 11 on an Intel or AMD PC. Yamaha lists Arm support only for some UR and IXO interfaces, not the DM3. Get it from the DM3 downloads page on Yamaha's site and install it before you connect the USB TO HOST socket. In Driver Mode Mode1, Windows sees 18 in and 18 out over ASIO, plus a 2-channel WDM device.",
  },
  {
    q: "Can a Yamaha DM3 record to a USB stick?",
    a: "Only a stereo mix, 2 tracks, with its built-in recorder: WAV at 48 or 96 kHz, 24-bit, or MP3 at 48 kHz. 96 kHz WAV needs the 96 kHz leader clock. The drive must be FAT32 or exFAT, and the DM3 can format it from the SAVE/LOAD screen menu. Yamaha asks for a drive that writes as fast as a hard disk or SSD, so test a stick before the show. For every channel, record over USB TO HOST to a computer.",
  },
];

// The questions on the Yamaha MGX guide (#1076). Facts: docs/research/mixer-recording/yamaha-mg-xu.md and Yamaha's MGX
// user guide (D0) and specifications (C0).
export const YAMAHA_MGX_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I multitrack record a Yamaha MGX on an iPhone or iPad?",
    a: "Yamaha says the iPad and iPhone recognize the MGX with no settings, over a USB-C cable to USB MAIN or a Lightning to USB 3 Camera Adapter. The MGX16 sends 18 channels: its 16 channels plus one stereo pair. The MGX12 sends 12 plus a pair. We haven't tested ShowRecorder with an MGX yet.",
  },
  {
    q: "Does the MGX need a driver on a Mac?",
    a: "Not for 18 channels on the MGX16 (14 on the MGX12): every channel plus one stereo pair. Yamaha's driver (TOOLS for MGX/URX) adds two more stereo pairs. On a Mac it shows the channels as separate devices: the channel tracks are in Yamaha MGX16 DAW (Yamaha MGX12 DAW on an MGX12), and each pair is its own device (A, B and C).",
  },
  {
    q: "Why does my app see only 2 channels from an MGX?",
    a: "Check SETUP > Peripheral > USB Main > Generic Driver Audio Channel Suppression and set it to None. 2 Channels sends only one stereo mix, not your channels. Also use the USB MAIN port: USB SUB is always 2 in and 2 out.",
  },
  {
    q: "Can an MGX multitrack record without a computer?",
    a: "Yes, to a microSD card: up to 16 tracks at 44.1 or 48 kHz, or 8 at 88.2 or 96 kHz, as 24-bit WAV. Set the number in the RECORDER menu, under Track Count. The card plays back only 2 tracks.",
  },
  {
    q: "Why does my MGX16 send only 12 channels?",
    a: "At 88.2 or 96 kHz the MGX16 sends only 12 channel tracks to a computer. Set SETUP > Sampling Frequency to 44.1 or 48 kHz for all 16.",
  },
];

// The questions on the Yamaha MG XU guide (#1076). Facts: docs/research/mixer-recording/yamaha-mg-xu.md and Yamaha's
// MG10XU manual and specifications (B0). The MG XU sends only a stereo mix, so the first answer says so plainly.
export const YAMAHA_MGXU_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I multitrack record a Yamaha MG XU?",
    a: "No. The MG10XU, MG12XU, MG16XU and MG20XU send only their stereo mix over USB: 2 channels. You get one stereo recording of the show, which you can't remix later. Yamaha's newer MGX sends each channel.",
  },
  {
    q: "Does the MG XU need a driver on a Mac?",
    a: "Yamaha calls it a standard USB audio device (USB Audio Class 2.0), so a Mac should need no driver (our reading). The manual says you may need Yamaha's driver, without naming a system.",
  },
  {
    q: "Which switch do I set to record an MG XU while I listen to the computer?",
    a: "On the MG10XU, set the channel 9/10 LINE/USB switch to USB and its TO MON/TO STO switch to TO MON. Yamaha warns that TO STO can make a loop, with feedback.",
  },
  {
    q: "Can I record an MG XU on an iPad?",
    a: "Yes, the stereo mix: Yamaha names the iPad 2 or later with Apple's camera adapter. Yamaha doesn't name any iPhone, or a USB-C iPad: not tested yet.",
  },
];

// The questions on the Allen & Heath Avantis guide (#1071). Facts: docs/research/mixer-recording/ah-avantis.md.
export const AH_AVANTIS_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I multitrack record an Avantis over USB?",
    a: "No. The Avantis and Avantis Solo have no USB audio interface. Their USB sockets take a USB drive, for show files, firmware, and stereo playback and recording. For multitrack, fit an option card, such as Dante or Waves SoundGrid, in one of the two I/O Ports.",
  },
  {
    q: "How do I multitrack record an Avantis?",
    a: "Fit an option card and connect it to your recorder, such as a computer on the card's network. Then go to I/O > Virtual SoundCheck, pick that I/O Port, patch the channels 1:1 and select Record Send. Each I/O Port carries up to 128 channels each way at 96 kHz.",
  },
  {
    q: "Can the Avantis record by itself, with no computer?",
    a: "Only in stereo. Utility > USB Audio > Manager records a stereo 24-bit, 96 kHz WAV file to the internal storage. Copy to USB then copies it to a USB drive. There is no multitrack recorder on the mixer.",
  },
  {
    q: "Can I record an Avantis to an iPhone or iPad?",
    a: "Not over USB: the Avantis sends no audio over USB. Through an option card, Allen & Heath doesn't say, and we haven't tested it yet.",
  },
  {
    q: "Are Avantis recordings pre or post fader?",
    a: "Record Send is always pre-trim, so it is before the fader too (our reading). Direct Outs use the Global Direct Output Source on the Routing screen, from Post Preamp to Post Delay. They follow the fader only if you turn on Follow Fader or Follow All in the Direct Out options.",
  },
  {
    q: "How do I run a virtual soundcheck on an Avantis?",
    a: "Go to I/O > Virtual SoundCheck and select Virtual SoundCheck. The input channels then take audio from the I/O Port in place of the live inputs. Select Inactive to go back to the stage inputs.",
  },
];

// The questions on the Pioneer DJ DJM guide (#1089). Facts: docs/research/mixer-recording/pioneer-djm.md, each checked
// against Pioneer's own manuals when the guide was written.
export const PIONEER_DJM_GUIDE_FAQS: readonly Faq[] = [
  {
    q: "Can I multitrack record a Pioneer DJM mixer to an iPhone or iPad?",
    a: "Pioneer doesn't document it, and we haven't tested it. The DJM-A9 manual says: \"Do not connect mobile devices to the USB Type-B or Type-C ports.\" Mobile devices go on a separate USB port that Pioneer describes for effects apps and its DJM-REC app. No Pioneer document we read calls any DJM class compliant (works without a driver), and five of the six models install a Pioneer audio driver on a Mac.",
  },
  {
    q: "How many channels does a Pioneer DJM send over USB?",
    a: "The DJM-A9, DJM-V10, DJM-V10-LF, DJM-900NXS2 and DJM-750MK2 send 6 stereo pairs (12 channels) to a computer. The DJM-450 and DJM-250MK2 send 4 pairs (8 channels). You choose what each pair carries in Pioneer's Setting Utility. Except on the V10 and V10-LF, the last pair is fixed to FX SEND, for rekordbox's effects.",
  },
  {
    q: "Does a Pioneer DJM need a driver on a Mac?",
    a: "The DJM-V10, V10-LF, 900NXS2, 750MK2, 450 and 250MK2 manuals each install Pioneer's audio driver on a Mac. For the DJM-A9, Pioneer says: \"If you use a Mac, only the Setting Utility will be installed.\" That doesn't say the A9 is class compliant, and no Pioneer document we read says that of any DJM. Pioneer's manuals list only older macOS versions, so check Pioneer's support page for your model.",
  },
  {
    q: "What is Control Tone on a Pioneer DJM, and which should I record?",
    a: "CH# Control Tone is Pioneer's name for a channel's input signal. In the DJM-A9 and DJM-900NXS2 block diagrams it is taken before the channel's trim, EQ and fader (our reading), and Pioneer says it ignores the USB Output Level. Pioneer also says it is \"available for software applications that support the function\", so record a 30 s test first. Post CH# Fader follows the channel fader and goes silent when the fader is down.",
  },
  {
    q: "What sample rate and bit depth does a Pioneer DJM send over USB?",
    a: "Pioneer gives it for some models only. DJM-900NXS2: USB audio compatible with 96 kHz/24-bit. DJM-750MK2: the USB sound card is compatible with 48 kHz 24-bit. DJM-A9 and DJM-V10: the mixer's sampling rate is 96 kHz, with the USB rate and bit depth not stated. DJM-450 and DJM-250MK2: 48 kHz, with 24-bit converters and the USB bit depth not stated.",
  },
  {
    q: "Does a Pioneer DJM charge my phone?",
    a: "Pioneer lists the USB Type-A port at 5 V / 2.1 A or less on the DJM-A9, V10, V10-LF and 750MK2, and 5 V/1 A or less on the DJM-450, but never says it charges a phone. We found no figure for the DJM-900NXS2, and the DJM-250MK2 has no Type-A port. We haven't tested any.",
  },
  {
    q: "Does ShowRecorder support Pioneer DJM mixers?",
    a: "Not specifically. ShowRecorder records every USB Channel from a class-compliant mixer or audio interface, one WAV file per channel, and has no DJM-specific support. No DJM has been tested with it. Each stereo pair would arrive as two mono files, named USB 01, USB 02 and so on. Pioneer's own DJM-REC app for iPhone and iPad records the mix.",
  },
];

// The X32 guide's Method A, card out blocks of 8: the page lists these steps and its HowTo data repeats them.
export const X32_METHOD_A: readonly { name: string; text: string }[] = [
  { name: "Open card out", text: "Press ROUTING and go to the card out tab." },
  { name: "Pick four blocks", text: "Turn encoders 1 to 4 to pick the block of 8 for card outputs 1-8, 9-16, 17-24 and 25-32." },
  { name: "Confirm", text: "Press each encoder to confirm." },
];

// The per-mixer guides, in the order the sitemap and llms.txt list them. The template test
// (tests/mixerGuidePages.test.ts) checks each one.
export const MIXER_GUIDES: readonly MixerGuide[] = [
  {
    slug: "x32",
    path: "/guides/record/x32",
    pageKey: "guideX32",
    short: "X32",
    searchTitle: "Behringer X32 multitrack recording: X-USB, X-LIVE settings",
    // Every X32 with the card slot (docs/research/mixer-recording/x32.md); the Core is named in the guide's intro.
    mixer: "Behringer X32, X32 Compact, Producer or Rack",
    pick: "With a USB card, up to 32 channels to a computer. With an X-LIVE card, up to 32 to SD cards, no computer needed. iPhone and iPad: not tested yet.",
    description:
      "Multitrack an X32, X32 Compact, Producer or Rack with an X-USB or X-LIVE card, to a computer or SD cards: Setup > Card, card out blocks, tap points.",
    published: "2026-11-06",
    productPage: "/mixers/x32",
    faqs: X32_GUIDE_FAQS,
    faqsName: "X32_GUIDE_FAQS",
    sources: [
      "https://cdn-media.empowertribe.com/651b847b3f4443c2b64487af85e1d74a/8849630134302.pdf",
      "https://cdn-media.empowertribe.com/e452c7959c0d4002908c23044a9558a7/8849399545886.pdf",
      "https://cdn-media.empowertribe.com/2d70beac1fae4381ad62fe8a432ff6fd/QSG_BE_0606-ABU_X-LIVE_WW.pdf",
      "https://cdn-media.empowertribe.com/bb23e8fae45174d1ffa9702b6fdaf040/X32-firmware-4.15_release-notes.pdf",
      "https://www.behringer.com/en/products/0603-ACE",
      "https://www.behringer.com/en/products/0606-abu",
      "https://www.behringer.com/en/products/0606-ABV",
      "https://behringer.world/viewtopic.php?p=4722",
      "https://behringer.world/viewtopic.php?p=8704",
      "https://behringer.world/viewtopic.php?p=9167",
      "https://behringer.world/viewtopic.php?p=10364",
      "https://survivethegig.com/x32-firmware-version-4-00/",
    ],
    campaign: "site-guide-x32",
    tapPick: "a Local block (the raw inputs) on card out",
  },
  {
    slug: "xr18",
    path: "/guides/record/xr18",
    pageKey: "guideXR18",
    short: "XR18",
    searchTitle: "Behringer XR18 multitrack recording: USB settings, routing",
    mixer: "Behringer XR18 or Midas MR18",
    pick: "18 channels over USB to a computer, iPad or iPhone. Records no multitrack by itself.",
    description:
      "Multitrack record an XR18 or MR18 over USB: to a computer, an iPad or an iPhone. Settings, the USB routing grid, virtual soundcheck and tap points.",
    published: "2026-11-06",
    productPage: "/mixers/xr18",
    faqs: XR18_GUIDE_FAQS,
    faqsName: "XR18_GUIDE_FAQS",
    sources: [
      "https://cdn-media.empowertribe.com/ffe0de45e14541f797928d639a8933b2/M_BE_0605-AAA_X-AIR_EN.pdf",
      "https://www.behringer.com/en/products/0605-AAD",
      "https://cdn-media.empowertribe.com/f4e89140f9994eed93e4f2a4e086c578/M_MI_0605-AAF_MR18-MR12_EN.pdf",
    ],
    campaign: "site-guide-xr18",
    tapPick: "the Input tap on each USB send",
  },
  {
    slug: "qu",
    path: "/guides/record/qu",
    pageKey: "guideQu",
    short: "Qu",
    searchTitle: "Allen & Heath Qu multitrack recording: USB, SD card, drive",
    mixer: "Allen & Heath Qu",
    pick: "Up to 32 channels over USB (24 on the Qu-16). Records by itself: the new Qu to an SD card, the Qu Classic to a USB drive. iPhone and iPad: not tested yet.",
    description:
      "Multitrack record a Qu-16, Qu-24, Qu-32, Qu-SB, Qu-Pac or Qu-5/6/7: up to 32 channels over USB, 32 to SD (new Qu) or 18 to a USB drive (Classic).",
    published: "2026-11-07",
    hubRows: 2,
    faqs: QU_GUIDE_FAQS,
    faqsName: "QU_GUIDE_FAQS",
    sources: [
      "https://support.allen-heath.com/hc/en-gb/articles/48350897327889-Qu-Qu-Drive-and-USB-audio",
      "https://support.allen-heath.com/hc/en-gb/articles/48350711389457-Qu-Patching",
      "https://support.allen-heath.com/hc/en-gb/articles/48350696072593-Qu-Mixer-Setup",
      "https://support.allen-heath.com/hc/en-gb/articles/48350799066257-Qu-Routing",
      "https://support.allen-heath.com/hc/en-gb/articles/48350755314705-Qu-Processing",
      "https://support.allen-heath.com/hc/en-gb/articles/48348179394705-Qu-Connections",
      "https://support.allen-heath.com/hc/en-gb/articles/39796618451729-Qu-5-6-7-Getting-Started-Guide",
      "https://support.allen-heath.com/hc/en-gb/articles/52578169245073-Qu-3-Getting-Started-Guide",
      "https://www.allen-heath.com/hardware/qu/qu-5/",
      "https://www.allen-heath.com/hardware/qu/qu-6-qu-6d/",
      "https://support.allen-heath.com/hc/en-gb/articles/4402943975569-Qu-Classic-Qu-Drive-USB-Audio",
      "https://support.allen-heath.com/hc/en-gb/articles/4403019846033-Qu-Classic-How-do-I-route-audio-to-and-from-my-Qu-mixer-and-a-DAW",
      "https://support.allen-heath.com/hc/en-gb/articles/4402944132753-Qu-Classic-Understanding-Qu-Drive-and-USB-devices",
      "https://support.allen-heath.com/hc/en-gb/articles/41599046080913-Qu-SB-Getting-Started-Guide",
      "https://support.allen-heath.com/hc/en-gb/articles/41402982389777-Qu-Pac-Getting-Started-Guide",
      "https://www.allen-heath.com/hardware/qu/qu-classic/",
      "https://www.allen-heath.com/hardware/qu/qu-classic/qu-16/",
      "https://www.allen-heath.com/hardware/qu/qu-classic/qu-sb/",
      "https://forums.allen-heath.com/t/qu-usb-channel-i-o-clarification/12192",
    ],
    campaign: "site-guide-qu",
    tapPick: "Qu Classic: the channel Insert Send (the factory default, straight after the preamp). New Qu: the input direct outs, with the Direct Out Source set to the point you want",
  },
  {
    slug: "zoom-l12",
    path: "/guides/record/zoom-l12",
    pageKey: "guideZoomL12",
    short: "L-12 and L-20",
    title: "Zoom L-12 and L-20 multitrack recording",
    mixer: "Zoom LiveTrak L-12 or L-20",
    pick: "14 channels (L-12) or 22 (L-20) over USB. Records every channel by itself to an SD card. Zoom names the iPhone and iPad (Lightning adapter; USB-C not tested yet).",
    description:
      "Record every channel of a Zoom L-12 (14) or L-20 (22) over USB or to SD: the rear switches, the Mac and Windows driver, iPhone and iPad (named by Zoom).",
    published: "2026-11-07",
    faqs: ZOOM_L12_GUIDE_FAQS,
    faqsName: "ZOOM_L12_GUIDE_FAQS",
    sources: [
      "https://zoomcorp.com/media/documents/E_L-12_4.pdf",
      "https://zoomcorp.com/media/documents/E_L-20_OperationManual.pdf",
      "https://zoomcorp.com/media/documents/E_L-20R.pdf",
      "https://zoomcorp.com/media/documents/L-12_L-20_L-20R_Driver_V2manual_en.pdf",
      "https://zoomcorp.com/en/us/digital-mixer-multi-track-recorders/digital-mixer-recorder/livetrak-l-12/",
      "https://zoomcorp.com/en/us/digital-mixer-multi-track-recorders/digital-mixer-recorder/livetrak-l-20/",
      "https://zoomcorp.com/en/us/digital-mixer-multi-track-recorders/digital-mixer-recorder/livetrak-l-12/l-12-support/",
    ],
    campaign: "site-guide-zoom-l12",
    tapPick: "the fixed tap (after the compressor, before the EQ), with the COMP knob at zero",
  },
  {
    slug: "mackie-dl32r",
    path: "/guides/record/mackie-dl32r",
    pageKey: "guideMackieDL32R",
    short: "DL32R",
    searchTitle: "Mackie DL32R multitrack recording: USB and drive settings",
    mixer: "Mackie DL32R",
    pick: "32 channels over USB to a computer. Records up to 32 tracks by itself to a USB hard drive. iPad: yes, with a camera adapter. iPhone: not tested yet.",
    description:
      "Multitrack record a Mackie DL32R: 32 channels over USB at 48 kHz to a computer or iPad, or up to 32 tracks to a USB hard drive. I/O Patch routing, taps.",
    published: "2026-11-07",
    faqs: DL32R_GUIDE_FAQS,
    faqsName: "DL32R_GUIDE_FAQS",
    sources: [
      "https://mackie.com/img/file_resources/DL32R_OM.pdf",
      "https://mackie.com/img/file_resources/DL32R_SS.pdf",
      "https://help.mackie.com/hc/en-us/articles/14288356150159-Master-Fader-Downloads",
    ],
    campaign: "site-guide-mackie-dl32r",
    tapPick: "Mic Pre (the default on each USB slot, before trim, HPF and EQ)",
  },
  {
    slug: "wing",
    path: "/guides/record/wing",
    pageKey: "guideWing",
    short: "WING",
    mixer: "Behringer WING, WING Compact or WING Rack",
    pick: "Up to 48 channels over USB to a computer. With a WING-LIVE card, 64 channels to SD cards, no computer needed. iPhone and iPad: not tested yet.",
    description:
      "Record up to 48 WING channels over USB: set USB AUDIO to 48 x 48, patch each slot on ROUTING > OUTPUTS. Or 64 to WING-LIVE SD cards. USB stick, drivers.",
    published: "2026-11-07",
    faqs: WING_GUIDE_FAQS,
    faqsName: "WING_GUIDE_FAQS",
    sources: [
      "https://cdn-media.empowertribe.com/25951c6f808c0a79abc407c07d5639d1/User-Manual_WING-series_2025-10-20.pdf",
      "https://cdn-media.empowertribe.com/c5ff61e785861bc4f4fe7bec6839f7ed/BE_0603-AFC_WING_QSG_Multi-Language.pdf",
      "https://cdn-media.empowertribe.com/2106004e217b8eb2639d93672823eef5/WING_Remote-Protocols-3.1-03.pdf",
      "https://www.behringer.com/en/products/0603-AEN",
      "https://behringer.world/viewtopic.php?p=13151",
    ],
    campaign: "site-guide-wing",
    tapPick: "the raw inputs (Local In, AES50) on the USB slots, or a User Signal at the channel's INPUT tap",
  },
  {
    slug: "m32",
    path: "/guides/record/m32",
    pageKey: "guideM32",
    short: "M32",
    mixer: "Midas M32",
    pick: "With a DN32-USB card, 32 channels to a computer. With a DN32-LIVE card, records to SD cards, no computer needed. iPhone and iPad: not tested yet.",
    description:
      "Record 32 channels from a Midas M32, M32R or M32C over USB with a DN32-USB or DN32-LIVE card: Local blocks on card out. SD and USB stick formats, drivers.",
    published: "2026-11-07",
    productPage: "/mixers/x32",
    faqs: M32_GUIDE_FAQS,
    faqsName: "M32_GUIDE_FAQS",
    sources: [
      "https://cdn-media.empowertribe.com/5a30d52258104865a4392b99550ee1f9/M32_M_EN.pdf",
      "https://cdn-media.empowertribe.com/019427b1584f42aab500bf0dc082ace5/QSG_MI_0603-AEO_M32%20LIVE.pdf",
      "https://www.sgssistemas.lv/uploads/resources/107/en/klark-teknik-dn32-usb-p0bif-product-information-document.pdf",
      "https://leisuretec.co.uk/cdn/shop/files/M32R_LIVE_Quick_Start_Guide.pdf",
      "https://www.manualslib.com/manual/819691/Midas-M32.html?page=33",
      "https://www.manualslib.com/manual/819691/Midas-M32.html?page=34",
      "https://cdn-media.empowertribe.com/e452c7959c0d4002908c23044a9558a7/8849399545886.pdf",
      "https://cdn-media.empowertribe.com/2d70beac1fae4381ad62fe8a432ff6fd/QSG_BE_0606-ABU_X-LIVE_WW.pdf",
      "https://behringer.world/viewtopic.php?p=8704",
      "https://www.controlbooth.com/goto/post?id=417239",
    ],
    campaign: "site-guide-m32",
    tapPick: "a Local block (the raw inputs) on card out",
  },
  {
    slug: "mackie-dl32s",
    path: "/guides/record/mackie-dl32s",
    pageKey: "guideMackieDL32S",
    short: "DL32S",
    searchTitle: "Mackie DL32S multitrack recording: USB settings and routing",
    mixer: "Mackie DL32S or DL16S",
    pick: "32 channels over USB (16 on the DL16S) to a computer. Records nothing by itself. iPhone and iPad: not tested yet.",
    description:
      "Multitrack record a Mackie DL32S or DL16S over USB to a computer: 32 channels (16 on the DL16S) at 48 kHz, I/O Patch USB routing, virtual soundcheck, taps.",
    published: "2026-11-07",
    faqs: MACKIE_DL32S_GUIDE_FAQS,
    faqsName: "MACKIE_DL32S_GUIDE_FAQS",
    sources: [
      "https://mackie.com/img/file_resources/DL16S_DL32S_OM.pdf",
      "https://mackie.com/img/file_resources/DL16S_DL32S_SS.pdf",
      "https://mackie.com/img/file_resources/DL16SE_DL32SE_OM.pdf",
      "https://mackie.com/img/file_resources/DL32R_OM.pdf",
      "https://help.mackie.com/hc/en-us/articles/14288356150159-Master-Fader-Downloads",
    ],
    campaign: "site-guide-mackie-dl32s",
    tapPick: "Mic Pre, the default on the I/O Patch USB tab (after the analog gain, before the Digital Trim and high pass filter)",
  },
  {
    slug: "ui24r",
    path: "/guides/record/ui24r",
    pageKey: "guideUi24r",
    short: "Ui24R",
    mixer: "Soundcraft Ui24R",
    pick: "32 channels over USB to a computer. Records 22 channels by itself to a USB stick. iPhone and iPad: not stated by Soundcraft, not tested yet.",
    description:
      "Record a Soundcraft Ui24R: 32 USB channels at 48 kHz, inputs 1-22 on USB 11-32, no Mac driver. Or 22 tracks to a FAT32 USB drive. Settings, playback.",
    published: "2026-11-07",
    faqs: UI24R_GUIDE_FAQS,
    faqsName: "UI24R_GUIDE_FAQS",
    sources: [
      "https://www.soundcraft.com/en-US/product_documents/ui24r_manual_v1-0_web-pdf",
      "https://www.soundcraft.com/en-US/product_documents/ui24r_v2-0_user_guide_addendum-pdf",
      "https://harman.helpjuice.com/sc-ui-series/ui24r-core-audio-compliance",
      "https://harman.helpjuice.com/en_US/sc-ui-series/ui24r-multitrack-recording-with-a-daw",
      "https://harman.helpjuice.com/en_US/sc-ui-series/ui-series-compatibility-with-macos-sequoia",
      "https://harman.helpjuice.com/en_US/sc-ui-series/ui24r-cascade-mode-does-not-allow-more-daw-channels",
      "https://harman.helpjuice.com/en_US/sc-ui-series/ui24r-usb-direct-recording-requirements",
      "https://harman.helpjuice.com/en_US/sc-ui-series/sd-and-micro-sd-for-recording-on-the-ui24r",
      "https://harman.helpjuice.com/en_US/sc-ui-series/creating-playable-multitrack-session-from-imported-audio-files-on-ui24r-with-usb-stick",
      "https://harman.helpjuice.com/en_US/sc-ui-series/recording-from-groups-to-achieve-post-fader-processing-and-effect",
      "https://harman.helpjuice.com/en_US/sc-ui-series/ui24r-record-track-labels",
      "https://www.soundonsound.com/reviews/soundcraft-ui24r",
    ],
    campaign: "site-guide-ui24r",
    tapPick: "the fixed tap (straight after the mic preamp, before processing and the fader); there is nothing to set",
  },
  {
    slug: "ah-cq",
    path: "/guides/record/ah-cq",
    pageKey: "guideAhCq",
    short: "CQ",
    searchTitle: "Allen & Heath CQ multitrack recording: USB and SD card",
    mixer: "Allen & Heath CQ",
    description:
      "Multitrack record an Allen & Heath CQ-12T, CQ-18T or CQ-20B to a computer, iPad or SD card: Stream Mode, the fixed USB map, playback, the Source Point.",
    published: "2026-11-07",
    faqs: AH_CQ_GUIDE_FAQS,
    faqsName: "AH_CQ_GUIDE_FAQS",
    sources: [
      "https://support.allen-heath.com/hc/en-gb/articles/48456934886545-CQ-CONFIG-screens",
      "https://support.allen-heath.com/hc/en-gb/articles/48457057592721-CQ-HOME-screens",
      "https://support.allen-heath.com/hc/en-gb/articles/48456861200017-CQ-How-to",
      "https://support.allen-heath.com/hc/en-gb/articles/31464715078929-CQ-USB-B-Routing",
      "https://support.allen-heath.com/hc/en-gb/articles/19338440353425-CQ-Multitrack-streaming-using-CQ",
      "https://support.allen-heath.com/hc/en-gb/articles/19853352600337-CQ-Multitrack-Recording-and-Playback-from-SD-Card",
      "https://support.allen-heath.com/hc/en-gb/articles/48456773235473-CQ-Connections",
      "https://www.allen-heath.com/hardware/cq/cq-12t/",
      "https://www.allen-heath.com/hardware/cq/cq-18t/",
      "https://www.allen-heath.com/hardware/cq/cq-20b/",
      "https://forums.allen-heath.com/t/usb-interface/16038",
      "https://forums.allen-heath.com/t/13551",
      "https://forums.allen-heath.com/t/14728",
      "https://forums.allen-heath.com/t/post-fader-as-global-source-point-for-usb/25766",
      "https://forums.allen-heath.com/t/recording-to-ipad-garageband/15620",
    ],
    pick: "16 channels over USB (24 on the CQ-18T and CQ-20B) to a computer. Records as many by itself to an SD card. iPad: yes, says Allen & Heath staff. iPhone: not tested yet.",
    campaign: "site-guide-ah-cq",
    tapPick: "the Source Point in CONFIG > Digital Audio > USB/SD, one setting for every channel (pick how much processing you want; users report no post-fader option)",
  },
  {
    slug: "presonus-studiolive-iii",
    path: "/guides/record/presonus-studiolive-iii",
    pageKey: "guideStudioLive",
    short: "StudioLive",
    searchTitle: "PreSonus StudioLive III multitrack recording: USB and SD",
    mixer: "PreSonus StudioLive Series III",
    pick: "Up to 64 channels over USB (16R: 18 or more). The consoles record 34 tracks by themselves to an SD card; the racks record stereo only. iPhone: named by PreSonus in a general statement, not tested by us.",
    description:
      "Multitrack record a PreSonus StudioLive Series III: up to 64 channels over USB (34 in Compatibility Mode), or 34 tracks to SD on the consoles.",
    published: "2026-11-07",
    faqs: STUDIOLIVE_GUIDE_FAQS,
    faqsName: "STUDIOLIVE_GUIDE_FAQS",
    sources: [
      "https://www.fmicassets.com/Damroot/Original/10153/OM_StudioLive-Series-III-Console-Mixers_EN.pdf",
      "https://www.fmicassets.com/Damroot/Original/10154/TS_studiolive32s_EN.pdf",
      "https://www.fmicassets.com/Damroot/Original/10154/SUP_StudioLive-Series-III-Comaparison-Chart.pdf",
      "https://pae-web.presonusmusic.com/downloads/products/pdf/StudioLive_Series_III_Rack_Mixers_OwnersManual_EN_13102022.pdf",
      "https://support.presonus.com/hc/en-us/articles/360059975732-PreSonus-Hardware-iOS-iPadOS-Compatibility",
      "https://support.presonus.com/hc/en-us/articles/360062440371-StudioLive-Series-III-Can-my-StudioLive-utilize-all-64-USB-AVB-channels",
      "https://support.presonus.com/hc/en-us/articles/11189120184845-Compatibility-Mode-in-Universal-Control-v4",
      "https://support.presonus.com/hc/en-us/articles/360052084812-Series-III-Interface-Mode-WDM-Primer",
      "https://support.presonus.com/hc/en-us/articles/4404701016973-StudioLive-Series-III-Console-SD-Card-Recording-and-Playback",
      "https://support.presonus.com/hc/en-us/articles/115000219906",
      "https://support.presonus.com/hc/en-us/articles/360056572451",
      "https://support.presonus.com/hc/en-us/articles/360050481392-StudioLive-Series-III-Rack-Mount-Mixers-SD-Card-Stereo-Recording-and-Playback",
      "https://support.presonus.com/hc/en-us/articles/7059582068493-Capture-USB-Recording-Playback-Setup-Series-III",
      "https://support.presonus.com/hc/en-us/articles/7428384416269",
    ],
    campaign: "site-guide-presonus-studiolive-iii",
    tapPick: "the default Inputs on USB 1-32 (PreSonus doesn't say where on the channel they are taken), or a FlexMix at Pre 1, Pre 2 or Post for a known point",
  },
  {
    slug: "ah-sq",
    path: "/guides/record/ah-sq",
    pageKey: "guideAhSq",
    short: "SQ",
    searchTitle: "Allen & Heath SQ multitrack recording: USB and SQ-Drive",
    mixer: "Allen & Heath SQ",
    description:
      "Multitrack record an Allen & Heath SQ-5, SQ-6 or SQ-7: 32 channels over USB at 48 or 96 kHz, or to SQ-Drive (32 at 48 kHz, 16 at 96). Patching, taps.",
    published: "2026-11-07",
    faqs: AH_SQ_GUIDE_FAQS,
    faqsName: "AH_SQ_GUIDE_FAQS",
    sources: [
      "https://support.allen-heath.com/hc/en-gb/articles/45947079593105-SQ-SQ-Drive-and-USB-B",
      "https://support.allen-heath.com/hc/en-gb/articles/45261631285009-SQ-Connections-and-Patching",
      "https://support.allen-heath.com/hc/en-gb/articles/45946654916753-SQ-Routing",
      "https://support.allen-heath.com/hc/en-gb/articles/4402940459537-SQ-Basic-Signal-Path-Diagrams-Input-Group-LR-Aux-Matrix",
      "https://support.allen-heath.com/hc/en-gb/articles/45947065818769-SQ-Setup",
      "https://support.allen-heath.com/hc/en-gb/articles/45946563062929-SQ-Processing",
      "https://support.allen-heath.com/hc/en-gb/articles/45947235418385-SQ-Mix-System-Reset",
      "https://support.allen-heath.com/hc/en-gb/articles/4402940155793-SQ-Understanding-SQ-USB-recording-and-playback",
      "https://support.allen-heath.com/hc/en-gb/articles/4402941921553-SQ-Virtual-Soundcheck-using-the-USB-B-connection",
      "https://support.allen-heath.com/hc/en-gb/articles/4402939458193-SQ-Troubleshooting-issues-with-the-SQ-USB-B-interface",
      "https://support.allen-heath.com/hc/en-gb/articles/43757630905361-SQ-Firmware-Release-Notes",
      "https://support.allen-heath.com/hc/en-gb/articles/41332471203985-SQ-5-SQ-6-SQ-7-Getting-Started-Guide",
    ],
    pick: "32 channels over USB to a computer, at 48 or 96 kHz. Records by itself to a fast USB drive: 16 channels at 96 kHz or 32 at 48 kHz. iPhone and iPad: not tested yet.",
    campaign: "site-guide-ah-sq",
    tapPick: "Direct Out Source set to Post Preamp (only the preamp gain, before the filter, EQ and fader), in Routing > Dir Out",
  },
  {
    slug: "signature-mtk",
    path: "/guides/record/signature-mtk",
    pageKey: "guideSignatureMtk",
    short: "Signature MTK",
    mixer: "Soundcraft Signature MTK",
    description:
      "Record a Soundcraft Signature 12 MTK (14 channels) or 22 MTK (24) over USB, 44.1 or 48 kHz: input 1 is USB 1, the mix on the last two. Drivers, iPad.",
    published: "2026-11-07",
    faqs: SIGNATURE_MTK_GUIDE_FAQS,
    faqsName: "SIGNATURE_MTK_GUIDE_FAQS",
    sources: [
      "https://www.soundcraft.com/en-US/product_documents/soundcraft_signaturemtk_recordingguide-pdf-9360dc07-d05a-411b-8759-b15f6664b458",
      "https://harman.helpjuice.com/en_US/soundcraft-signature-mtk-recording-guide",
      "https://www.soundcraft.com/en-US/product_documents/soundcraft_signature_16-22_user_guide-pdf-90501050-7f3c-46c3-8d93-50a286334ded",
      "https://www.soundcraft.com/en-US/products/signature-12-mtk",
      "https://www.soundcraft.com/en-US/products/signature-22-mtk",
    ],
    pick: "14 channels over USB (24 on the 22 MTK) to a computer. No recording without a computer. iPad: Soundcraft names it, with a camera adapter; not tested yet. iPhone: not tested yet.",
    campaign: "site-guide-signature-mtk",
    tapPick: "the fixed tap (after the gain knob, before the EQ and the fader); there is nothing to set",
  },
  {
    slug: "xr12-xr16-mr12",
    path: "/guides/record/xr12-xr16-mr12",
    pageKey: "guideXR12",
    short: "XR12, XR16 or MR12",
    linkName: "Behringer XR12, XR16 or Midas MR12",
    searchTitle: "How to record a Behringer XR12, XR16 or Midas MR12",
    mixer: "Behringer XR12, XR16 or Midas MR12",
    description:
      "The XR12, XR16 and MR12 can't multitrack: no USB audio. They record a stereo WAV to a USB stick. How to do that, and which mixer records every channel.",
    published: "2026-11-07",
    faqs: XR12_GUIDE_FAQS,
    faqsName: "XR12_GUIDE_FAQS",
    sources: [
      "https://cdn-media.empowertribe.com/ffe0de45e14541f797928d639a8933b2/M_BE_0605-AAA_X-AIR_EN.pdf",
      "https://www.behringer.com/en/products/0605-AAB",
      "https://www.behringer.com/en/products/0605-AAC",
      "https://cdn-media.empowertribe.com/f4e89140f9994eed93e4f2a4e086c578/M_MI_0605-AAE_MR18-MR12_EN.pdf",
      "https://www.midasconsoles.com/en/products/0605-AAE",
    ],
    campaign: "site-guide-xr12-xr16-mr12",
    tapPick: "none for multitrack: these mixers record only a stereo mix to a USB stick, and neither maker says where that mix is taken",
    pick: "Sends no channels over USB: no USB audio interface. Records a stereo mix (2 tracks) by itself to a USB stick.",
    noMultitrack: true,
  },
  {
    slug: "yamaha-tf",
    path: "/guides/record/yamaha-tf",
    pageKey: "guideYamahaTf",
    short: "TF",
    searchTitle: "Yamaha TF multitrack recording: USB settings and routing",
    mixer: "Yamaha TF",
    description:
      "Multitrack record a Yamaha TF1, TF3, TF5 or TF-Rack over USB: 34 tracks at 48 kHz, 24-bit, no driver on a Mac. Direct outs, playback, tap points.",
    published: "2026-11-07",
    faqs: YAMAHA_TF_GUIDE_FAQS,
    faqsName: "YAMAHA_TF_GUIDE_FAQS",
    sources: [
      "https://usa.yamaha.com/files/download/other_assets/8/392718/tf5_en_rm_v45_j0.pdf",
      "https://usa.yamaha.com/files/download/other_assets/5/1199125/TF_series_Live_Recording_en.pdf",
      "https://usa.yamaha.com/files/download/other_assets/8/811748/tfv3.5_mixer_blockdiagram.pdf",
      "https://usa.yamaha.com/products/proaudio/mixers/tf/specs.html",
      "https://usa.yamaha.com/products/proaudio/mixers/tf-rack/specs.html",
      "https://usa.yamaha.com/products/proaudio/mixers/tf/downloads.html",
    ],
    campaign: "site-guide-yamaha-tf",
    pick: "34 channels over USB to a computer. Records only stereo by itself, to a USB hard disk or SSD. iPhone and iPad: not tested yet.",
    tapPick: "Pre DG on each channel's direct out (CH VIEW), before the digital gain, HPF and EQ; Yamaha states no factory setting, so check each channel",
  },
  {
    slug: "yamaha-dm3",
    path: "/guides/record/yamaha-dm3",
    pageKey: "guideYamahaDm3",
    short: "DM3",
    mixer: "Yamaha DM3",
    description:
      "Record 18 tracks from a Yamaha DM3 or DM3 Standard over USB, 48 or 96 kHz: install Yamaha's driver (Mac, Windows), set Driver Mode to Mode1. USB stick too.",
    published: "2026-11-07",
    faqs: YAMAHA_DM3_GUIDE_FAQS,
    faqsName: "YAMAHA_DM3_GUIDE_FAQS",
    sources: [
      "https://usa.yamaha.com/files/download/other_assets/6/1626436/DM3_RM_En_C0.pdf",
      "https://manual.yamaha.com/pa/mixers/dm3/rm/en-US/",
      "https://usa.yamaha.com/files/download/other_assets/1/1525801/dm3_en_om_b1.pdf",
      "https://usa.yamaha.com/files/download/other_assets/7/1619577/DM3_BD_En_C0.pdf",
      "https://usa.yamaha.com/files/download/other_assets/0/1677860/DM3_frm_UG_En_B1.pdf",
      "https://usa.yamaha.com/products/proaudio/mixers/dm3/specs.html",
      "https://usa.yamaha.com/products/proaudio/mixers/dm3/downloads.html",
      "https://usa.yamaha.com/support/updates/yamaha-steinberg-usb-driver-v219-for-win.html",
      "https://usa.yamaha.com/support/updates/yamaha_steinberg_usb_driver_v317_for_mac.html",
    ],
    campaign: "site-guide-yamaha-dm3",
    pick: "Up to 18 channels over USB to a computer, at 48 or 96 kHz, with the Yamaha driver. Records only stereo by itself, to USB storage. iPhone and iPad: not tested yet.",
    tapPick:
      "INPUT 1-16 on USB 1-16 (the default patch): the input jacks before the channel's EQ and fader, by our reading of the block diagram; no setting, so record a short test",
  },
  {
    slug: "yamaha-mgx",
    path: "/guides/record/yamaha-mgx",
    pageKey: "guideYamahaMgx",
    short: "MGX",
    searchTitle: "Yamaha MGX multitrack recording: USB, microSD, settings",
    mixer: "Yamaha MGX",
    pick: "Up to 18 channels over USB with no driver (22 with the Yamaha driver). Records 16 tracks by itself to a microSD card. iPhone and iPad: named by Yamaha.",
    description:
      "Multitrack record a Yamaha MGX12 or MGX16 to a computer, iPhone, iPad or microSD card: USB MAIN, the driver, 48 kHz, routing, playback, Rec Point.",
    published: "2026-11-07",
    faqs: YAMAHA_MGX_GUIDE_FAQS,
    faqsName: "YAMAHA_MGX_GUIDE_FAQS",
    sources: [
      "https://usa.yamaha.com/files/download/other_assets/4/2926764/MGX16V_16_12V_12_user_guide_En_D0.pdf",
      "https://usa.yamaha.com/files/download/other_assets/4/2927054/mgx16v_16_12v_12_technical_specifications_en_c0.pdf",
      "https://usa.yamaha.com/products/proaudio/mixers/mgx/specs.html",
    ],
    campaign: "site-guide-yamaha-mgx",
    tapPick: "Rec Point in each channel's Channel settings screen; the earliest is just after the low-cut filter (HPF), per our reading of Yamaha's block diagram",
  },
  {
    // The MG XU sends only its stereo mix, so the title and H1 say "How to record" (noMultitrack).
    slug: "yamaha-mg-xu",
    path: "/guides/record/yamaha-mg-xu",
    pageKey: "guideYamahaMgxu",
    short: "MG XU",
    searchTitle: "How to record a Yamaha MG XU (stereo USB only)",
    mixer: "Yamaha MG XU",
    pick: "A stereo mix (2 channels) over USB, not multitrack. Records nothing by itself. iPad: yes with a camera adapter, stereo only (Yamaha).",
    description:
      "The Yamaha MG10XU to MG20XU send only a stereo mix over USB, not multitrack. How to record it, the TO MON switch, and which Yamaha records each channel.",
    published: "2026-11-07",
    faqs: YAMAHA_MGXU_GUIDE_FAQS,
    faqsName: "YAMAHA_MGXU_GUIDE_FAQS",
    sources: [
      "https://usa.yamaha.com/products/proaudio/mixers/mg_series_xu_model/specs.html",
      "https://usa.yamaha.com/files/download/other_assets/8/1506958/MG10XU_owners_manual_En_B0.pdf",
      "https://usa.yamaha.com/files/download/other_assets/2/1507032/MG10XU_technical_specifications_En_B0.pdf",
      "https://usa.yamaha.com/files/download/brochure/1/330961/mg_brochure_en_webcatalogue.pdf",
    ],
    campaign: "site-guide-yamaha-mg-xu",
    tapPick: "none to set: USB carries the stereo mix, and the STEREO LEVEL knob doesn't change it",
    noMultitrack: true,
  },
  {
    slug: "ah-avantis",
    path: "/guides/record/ah-avantis",
    pageKey: "guideAhAvantis",
    short: "Avantis",
    searchTitle: "Allen & Heath Avantis recording: option cards, no USB audio",
    mixer: "Allen & Heath Avantis",
    description:
      "Record an Allen & Heath Avantis or Avantis Solo. No USB audio, so multitrack goes through an option card: Record Send, Direct Outs, virtual soundcheck.",
    published: "2026-11-07",
    faqs: AH_AVANTIS_GUIDE_FAQS,
    faqsName: "AH_AVANTIS_GUIDE_FAQS",
    sources: [
      "https://www.allen-heath.com/hardware/avantis/",
      "https://support.allen-heath.com/hc/en-gb/articles/40468836946065-Avantis-Getting-Started-Guide",
      "https://support.allen-heath.com/hc/en-gb/articles/40469887089809-Avantis-Solo-Getting-Started-Guide",
      "https://support.allen-heath.com/hc/en-gb/articles/39863634007185-I-O",
      "https://support.allen-heath.com/hc/en-gb/articles/39862914224145-Routing",
      "https://support.allen-heath.com/hc/en-gb/articles/39862260219025-Processing",
      "https://support.allen-heath.com/hc/en-gb/articles/39867015930513-Setup",
      "https://support.allen-heath.com/hc/en-gb/articles/39867376134033-Utility",
      "https://support.allen-heath.com/hc/en-gb/articles/44018705862289-Avantis-Firmware-Release-Notes",
      "https://forums.allen-heath.com/t/usb-multitrack/11250",
    ],
    pick: "No USB audio interface: multitrack needs an option card, such as Dante or Waves. Records only stereo by itself. Mac, iPhone or iPad: no multitrack over USB; through a card, not tested yet.",
    campaign: "site-guide-ah-avantis",
    tapPick: "Record Send in I/O > Virtual SoundCheck for raw, pre-trim tracks, or Direct Outs with the Global Direct Output Source on the Routing screen for processed ones",
    noMultitrack: true,
  },
  {
    slug: "pioneer-djm",
    path: "/guides/record/pioneer-djm",
    pageKey: "guidePioneerDjm",
    short: "DJM",
    searchTitle: "Pioneer DJ DJM multitrack recording: USB pairs, drivers",
    linkName: "Pioneer DJ DJM",
    mixer: "Pioneer DJ DJM mixer",
    pick: "4 or 6 stereo pairs over USB to a computer, set in the Pioneer Setting Utility. No recording by itself. iPhone and iPad: not documented by Pioneer, not tested yet.",
    description:
      "Multitrack record a Pioneer DJM-A9, V10, 900NXS2, 750MK2, 450 or 250MK2: 4 or 6 stereo pairs over USB, the Setting Utility, drivers, Control Tone and taps.",
    published: "2026-12-19",
    faqs: PIONEER_DJM_GUIDE_FAQS,
    faqsName: "PIONEER_DJM_GUIDE_FAQS",
    sources: [
      "https://downloads.support.alphatheta.com/manuals/DJM_A9_DRI1785B_manual.pdf",
      "https://djcenter.ee/images/kasutusjuhendid/Pioneer-DJM-V10.pdf",
      "https://www.adorama.com/col/productManuals/PIDJMV10LF.pdf",
      "https://downloads.support.alphatheta.com/manuals/dj-mixers/DJM-900/DJM-900NXS2_DRI1300A_manual.pdf",
      "https://www.pioneerdj.com/en/product/dj-mixers/djm-900nxs2/",
      "https://leisuretec.co.uk/cdn/shop/files/DJM-750MK2_User_Manual.pdf",
      "https://cdn.korn.eu/documents/product/257702_i.pdf",
      "https://djcenter.ee/images/kasutusjuhendid/Pioneer-DJM-450.pdf",
      "https://downloads.support.alphatheta.com/manuals/DJM_450_DRH1396C_quickstart_manual.pdf",
      "https://imagescdn.juno.co.uk/manual/642661-01U.pdf",
      "https://downloads.support.alphatheta.com/manuals/DJM_250MK2_DRH1425D_quickstart_manual.pdf",
      "https://www.pioneerdj.com/en/product/software-interfaces/djm-rec/",
      "https://community.algoriddim.com/t/pioneer-djm-a9-class-compliant/19713",
    ],
    campaign: "site-guide-pioneer-djm",
    tapPick: "CH# Control Tone on each channel's own pair, before the trim, EQ and fader (our reading of the block diagrams); Post CH# Fader for what the crowd heard",
  },
];
