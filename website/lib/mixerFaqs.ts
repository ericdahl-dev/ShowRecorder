import { PRO_PRICE_TEXT } from "@/lib/site";

// The questions an engineer asks before trying ShowRecorder with a mixer, one list per mixer page (#704).
// The page shows these exact strings (components/MixerFaq.tsx) and the FAQPage JSON-LD repeats them, so the
// structured data never says anything the page doesn't. Answers are plain text; keep them true to the page body.
export type Faq = { q: string; a: string };

export const XR18_FAQS: readonly Faq[] = [
  {
    q: "Can I record an XR18 or MR18 to an iPhone without a laptop?",
    a: "Yes. Over USB the mixer sends all 18 channels to whatever it is plugged into. ShowRecorder records them on a USB-C iPhone (iPhone 15 or later) or a USB-C iPad, one WAV file per channel, and has recorded all 18 XR18 channels on an iPhone. Behringer lists the iPad, iOS 7 or higher, for the XR18, and Midas lists the same for the MR18.",
  },
  {
    q: "How many channels does it record?",
    a: "All 18 USB Channels, recorded in step with each other. Free records all 18, with generic names on the files; Pro and the 14-day Trial add the names and colors from the mixer.",
  },
  {
    q: "How do the files get the channel names from the mixer?",
    a: "Over the Mixer Link, ShowRecorder reads each channel's name and color from the mixer on its Wi-Fi, or on the network the mixer is connected to. Recording itself needs only the USB cable.",
  },
  {
    q: "How much space does a Show take?",
    a: "About 9.3 GB per hour for 18 channels at 48 kHz, on the iPhone or iPad and again on the drive if you use one. The record screen shows the time left.",
  },
  {
    // What soundcheckplayer.app says (read 2026-12-03), and no more: no price, nothing called tested, and
    // "virtual soundcheck" only as a description, never as that app's name (Yamaha's trademark).
    q: "Can I play a recording back into an XR18 or MR18 from an iPhone or iPad, for a virtual soundcheck?",
    a: "That is a job for SoundcheckPlayer, a separate app from the maker of ShowRecorder. It plays the Stems back into the mixer over USB from an iPhone, iPad or Mac, each Stem on its own channel. On an XR18 or MR18 it switches the channels it plays on to USB before it plays, and puts them back when you're done. It has been run on a real XR18 and a real MR18, from an iPhone and from a Mac, and it is in testing now.",
  },
  {
    q: "What does it cost?",
    a: `ShowRecorder is free to download, and Free records all 18 USB Channels. Pro is a one-time purchase, at a launch price of ${PRO_PRICE_TEXT}, with a 14-day Trial and no subscription.`,
  },
];

export const MR18_FAQS: readonly Faq[] = [
  {
    q: "Can I record an MR18 to an iPhone without a laptop?",
    a: "Yes. Over USB the MR18 sends all 18 channels to whatever it is plugged into. ShowRecorder records them on a USB-C iPhone (iPhone 15 or later) or a USB-C iPad, one WAV file per channel. Midas lists iOS 7 or higher (iPad) among the MR18's supported systems; ShowRecorder has recorded all 18 channels on an iPhone from the XR18, the MR18's Behringer counterpart with the same USB interface.",
  },
  {
    q: "Can an MR18 record to a USB stick?",
    a: "No. The MR18 has no USB Type-A port for a stick or drive, only the type-B port that carries the 18 channels to a computer, iPad or iPhone. To multitrack without a laptop, plug the mixer into an iPhone or iPad running ShowRecorder.",
  },
  {
    q: "Does ShowRecorder read channel names from the MR18?",
    a: "Yes, over the Mixer Link on Wi-Fi: each channel's name and color, with renames picked up within a second or two. Recording itself needs only the USB cable.",
  },
  {
    q: "What does it cost?",
    a: `ShowRecorder is free to download, and Free records all 18 USB Channels. Pro is a one-time purchase, at a launch price of ${PRO_PRICE_TEXT}, with a 14-day Trial and no subscription.`,
  },
];

export const X32_FAQS: readonly Faq[] = [
  {
    q: "Can I record an X32 or M32 to an iPad without a laptop?",
    a: "ShowRecorder is built for it: it records all 32 USB Channels from the mixer's USB card on a USB-C iPhone (iPhone 15 or later) or a USB-C iPad, one WAV file per channel. Behringer doesn't document iPhone or iPad audio from the card, but ShowRecorder has been run on real X32 and M32 desks. As with any recorder, run it alongside your usual setup the first time out.",
  },
  {
    q: "Is it in the App Store?",
    a: "Yes. ShowRecorder on the App Store records the X32 and M32 from version 1.1.18, with names and colors from the mixer. Auto-gain on the X32 and M32 is still only in the public beta.",
  },
  {
    q: "What do I need?",
    a: "A Behringer X32 with the X-USB card, or a Midas M32, M32R or M32C with the DN32-USB card, a USB-C iPhone or iPad, and a USB-B to USB-C cable. For channel names and colors, a Wi-Fi router plugged into the mixer's Ethernet port.",
  },
  {
    q: "Does it work with the X-LIVE or DN32-LIVE card?",
    a: "Those cards haven't been tested. If you have one, tell us how it goes.",
  },
  {
    q: "How much space does a Show take?",
    a: "About 16.6 GB per hour for 32 channels at 48 kHz, on the iPhone or iPad and again on the drive if you use one. The record screen shows the time left.",
  },
  {
    q: "What does it cost?",
    a: `ShowRecorder is free to download, and Free records all 32 USB Channels, with generic names on the files. Pro adds the names and colors from the mixer, and is a one-time purchase, at a launch price of ${PRO_PRICE_TEXT}, with a 14-day Trial and no subscription.`,
  },
];
