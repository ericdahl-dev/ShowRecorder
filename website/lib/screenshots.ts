// Screenshots on the site, in public/images/. Each placement has a Dark image (the site's default
// theme) and a light one; components/Screenshot shows the one matching the theme.
//
// - The iPad App Store set (ipad-0N-*) is in the Dark appearance, except 05-sunlight.
// - The iPhone App Store set (iphone-0N-*) is light; iphone-dark-0N-* is the same set in Dark
//   (no 05: the Sunlight shot is light in both themes).
// - recording-dark.jpg, armed-dark.jpg, shows-dark.jpg, recording-sunlight.jpg and the other iPad
//   shots are not used. recording-dark.jpg and armed-dark.jpg in particular: they show "Demo signal", "Drive not set",
//   an unlinked mixer and a yellow "No Drive" warning, which read as a problem state.

export type Device = "phone" | "ipad" | "mac";

export type Shot = {
  src: string;
  src2x?: string;
  width: number;
  height: number;
  alt: string;
  device: Device;
};

const PHONE = { width: 600, height: 1303, device: "phone" as const };
const IPAD = { width: 900, height: 1200, device: "ipad" as const };

function phone(name: string, alt: string): Shot {
  return { ...PHONE, src: `/images/iphone-${name}.jpg`, src2x: `/images/iphone-${name}@2x.jpg`, alt };
}

// iphone-dark-0N-*.jpg (600 w) and @2x (1200 w) are made from the Dark App Store captures
// (1320 x 2868) the same way as the light set: sips --resampleWidth, JPEG quality 80.
function phoneDark(name: string, alt: string): Shot {
  return {
    ...PHONE,
    src: `/images/iphone-dark-${name}.jpg`,
    src2x: `/images/iphone-dark-${name}@2x.jpg`,
    alt,
  };
}

function ipad(name: string, alt: string): Shot {
  return { ...IPAD, src: `/images/ipad-${name}.jpg`, alt };
}

// mac-0N-*.jpg (1280 x 800) are the Mac App Store captures in docs/images/app-store-mac, resized to 1280 wide (JPEG
// quality 80). They show the Demo signal's ten Stems, which the Mac beta offers.
const MAC = { width: 1280, height: 800, device: "mac" as const };
function mac(name: string, alt: string): Shot {
  return { ...MAC, src: `/images/mac-${name}.jpg`, alt };
}

// Alt text describes what each screen shows (ia.md section 6). The Dark captures show slightly
// different times and sizes, so they have their own.
const RECORDING_ALT =
  "ShowRecorder on iPhone during a Take: 18 colored level meters labeled from the mixer, a Take timer at 0:21 and the stop and Marker buttons.";
const MARKERS_ALT =
  "The Markers list for a Take: Marker 1, 2 and 3 at 1:07, 1:09 and 1:10, each with an edit button.";
const SHOW_ALT = "A Show with four Takes. Each Take lists its Markers and its 18 Stems.";
const SUNLIGHT_ALT =
  "The record screen in the Sunlight appearance: a white background, black text and strong meter colors for bright stages.";
const MIXER_LINK_ALT =
  'Settings showing the Drive with 126 GB free, the recording time left on the Device and the Drive, and the Mixer Link up to "Skeyelab XR18" over Wi-Fi, with a Find Mixers button.';
const PRO_ALT =
  "The Pro screen: names and colors from the mixer and channel names you type, on the files, a second Copy on a Drive with Repair, unlimited Markers, the Show report and the Reaper project, 96 kHz recording and Templates, with Buy Pro and Restore Purchases.";

const RECORDING_DARK_ALT =
  "ShowRecorder on iPhone during a Take: 18 colored level meters labeled from the mixer, a Take timer at 0:28 and the stop and Marker buttons.";
const MARKERS_DARK_ALT =
  "The Markers list for a Take: Marker 1, 2 and 3 at 1:04, 1:08 and 1:10, each with an edit button.";
const MIXER_LINK_DARK_ALT =
  'Settings showing the Drive with 118 GB free, the recording time left on the Device and the Drive, and the Mixer Link up to "Skeyelab XR18" over Wi-Fi, with a Find Mixers button.';

const X32_FILES_ALT =
  "A recording of 32 USB Channels from an X32, its files listed and named from the mixer: Kick, Snare, Hat, Tom 1, Tom 2, OH L, OH R, Bass DI, Keys L and Keys R.";

export const SHOTS = {
  heroIpad: {
    dark: ipad(
      "01-recording",
      'ShowRecorder on iPad during a Take: 18 level meters named Kick, Snare, Hi-hat, Toms, Overheads, Bass, Guitars, Keys, Lead Vox, three BGVs, Playback and Click, with recording time left on the Device and the Drive and the mixer "Skeyelab XR18" linked.',
    ),
    light: ipad(
      "05-sunlight",
      'ShowRecorder on iPad during a Take in the Sunlight appearance: 18 level meters named from the mixer on a white background, with recording time left on the Device and the Drive and the mixer "Skeyelab XR18" linked.',
    ),
  },
  heroPhone: {
    dark: phoneDark("01-recording", RECORDING_DARK_ALT),
    light: phone("01-recording", RECORDING_ALT),
  },
  markers: {
    dark: phoneDark("02-markers", MARKERS_DARK_ALT),
    light: phone("02-markers", MARKERS_ALT),
  },
  show: {
    dark: phoneDark("04-show", SHOW_ALT),
    light: phone("04-show", SHOW_ALT),
  },
  sunlight: {
    dark: phone("05-sunlight", SUNLIGHT_ALT),
    light: phone("05-sunlight", SUNLIGHT_ALT),
  },
  mixerLink: {
    dark: phoneDark("03-mixer-link", MIXER_LINK_DARK_ALT),
    light: phone("03-mixer-link", MIXER_LINK_ALT),
  },
  pro: {
    dark: phoneDark("06-pro", PRO_ALT),
    light: phone("06-pro", PRO_ALT),
  },
  mac: {
    dark: mac(
      "02-recording-dark",
      "ShowRecorder on a Mac during a Take: ten level meters named Drums, Bass, Gtr, Vox and Other, left and right, with recording time left on the Device and the Drive.",
    ),
    light: mac(
      "01-recording-light",
      "ShowRecorder on a Mac during a Take, in the light appearance: ten level meters named Drums, Bass, Gtr, Vox and Other, left and right, with recording time left on the Device and the Drive.",
    ),
  },
  ipadSunlight: {
    dark: ipad(
      "05-sunlight",
      'ShowRecorder on iPad during a Take in the Sunlight appearance: 18 level meters named from the mixer on a white background, with recording time left on the Device and the Drive and the mixer "Skeyelab XR18" linked.',
    ),
    light: ipad(
      "05-sunlight",
      'ShowRecorder on iPad during a Take in the Sunlight appearance: 18 level meters named from the mixer on a white background, with recording time left on the Device and the Drive and the mixer "Skeyelab XR18" linked.',
    ),
  },
  // The X32 page (#417): made in the iPhone Simulator against tools/mixer-sim's x32-band scene, as no X32 shot exists yet.
  x32Files: {
    dark: phoneDark("x32-files", X32_FILES_ALT),
    light: phone("x32-files", X32_FILES_ALT),
  },
  // SoundcheckPlayer, the companion app (website/public/images/iphone-playing-into-mixer-dark.jpg in the
  // SoundcheckPlayer repo; its Dark capture, 600 x 1304, used in both themes).
  soundcheckPlayer: (() => {
    const shot: Shot = {
      src: "/images/soundcheckplayer-playing-dark.jpg",
      width: 600,
      height: 1304,
      device: "phone",
      alt: "SoundcheckPlayer on iPhone playing Take 2 of Saturday Show at 0:11: a meter for each of 12 channels with its Stem's name, the chips 192.168.1.20, 1-12 on USB and 10 Stems, and the Markers Walk-in, Song 1 and Song 2.",
    };
    return { dark: shot, light: shot };
  })(),
} satisfies Record<string, { dark: Shot; light: Shot }>;
