// The "What's new" page (/changelog). One entry per released version, newest first, in plain words for
// people using the app. The tester-facing notes ("What to try") stay in docs/release-notes/<tag>.md;
// tests/changelog.test.ts fails when a 1.x tag there has no entry here.

export type Channel = "App Store" | "App Store review" | "TestFlight beta";

export type Release = {
  version: string;
  date: string; // YYYY-MM-DD
  channel: Channel;
  summary?: string;
  changes: string[];
};

export const RELEASES: readonly Release[] = [
  {
    version: "1.3.10",
    date: "2026-12-26",
    channel: "TestFlight beta",
    summary: "Deleting a stereo recording says that both channels go.",
    changes: [
      "Deleting one file of a stereo Take used to name only channel 1, though the file holds both channels. The button and the question now name both. What gets deleted hasn't changed.",
    ],
  },
  {
    version: "1.3.6",
    date: "2026-12-20",
    channel: "TestFlight beta",
    summary: "The Mac app opens again, and a Trial fix.",
    changes: [
      "The Mac app crashed at launch in 1.3.3 to 1.3.5. This build fixes it.",
      "Ending a Show while the Trial runs no longer brings up the Pro offer.",
    ],
  },
  {
    version: "1.3.5",
    date: "2026-12-19",
    channel: "TestFlight beta",
    summary: "The license checks rebuilt underneath, and free space in the support email.",
    changes: [
      "How the app decides what Free, the Trial and Pro allow was rebuilt in one place. Recording should behave exactly as before.",
      "On Free, a Show that already has a Show report or a Reaper project keeps them up to date after Stop, a Repair or a move.",
      "The support email lists the free space on the iPhone or iPad, and in the Drive folder when one is set.",
      "The time left and the low-space checks no longer count space iOS hasn't freed yet.",
    ],
  },
  {
    version: "1.3.4",
    date: "2026-12-16",
    channel: "TestFlight beta",
    summary: "Channel labels you can read on a light screen.",
    changes: [
      "A channel whose color is reversed white on the mixer no longer shows as a solid black box on a light screen. Its name is now white on black.",
    ],
  },
  {
    version: "1.3.3",
    date: "2026-12-16",
    channel: "TestFlight beta",
    summary: "Built with Apple's iOS 27 tools. No new features.",
    changes: [
      "The whole app is built with Xcode 27. Nothing should look or behave differently.",
      "Apple's crash reports now include details from the crash reporting library.",
    ],
  },
  {
    version: "1.3.2",
    date: "2026-12-04",
    channel: "TestFlight beta",
    summary: "The X32's Play routing names USB Channels correctly.",
    changes: [
      "On an X32 or M32 switched to Play, USB Channels are named from the Play routing.",
      "The play bar, the Appearance setting and the Mixer Link messages now come from the shared ShowKit package. Nothing should look or behave differently.",
    ],
  },
  {
    version: "1.3.1",
    date: "2026-12-03",
    channel: "TestFlight beta",
    summary: "Fixes for VoiceOver, offline TestFlight and Free Shows.",
    changes: [
      "With VoiceOver, Stop on the watch or the iPhone asks before it stops the Take.",
      "TestFlight-only features, such as the Demo signal, stay available when the app opens with no network.",
      "On a Free Show, deleting a Take or a Stem no longer writes a Show report or a Reaper project.",
    ],
  },
  {
    version: "1.3.0",
    date: "2026-12-02",
    channel: "TestFlight beta",
    summary: "Listen to a Take in the app.",
    changes: [
      "Each Take in a Show has a play bar: play and pause, back and forward 10 seconds, previous and next Marker, and Solo to hear one Stem on its own. A Pro feature, in TestFlight builds.",
      "Pressing Play stands the recorder down while you listen; pressing record stops playback and records as usual.",
      "Auto-gain's Undo stays usable on Free after the Trial ends.",
    ],
  },
  {
    version: "1.2.16",
    date: "2026-11-28",
    channel: "TestFlight beta",
    summary: "A Send test error button for checking crash reports.",
    changes: [
      "Settings › Share crash reports and usage has a Send test error button in TestFlight builds, which sends one test report to check that reports arrive.",
    ],
  },
  {
    version: "1.2.15",
    date: "2026-11-23",
    channel: "TestFlight beta",
    summary: "Usage events say which kind of build sent them.",
    changes: [
      "Each usage event says whether it came from the App Store, TestFlight or a developer build. Nothing new is sent.",
    ],
  },
  {
    version: "1.2.14",
    date: "2026-11-17",
    channel: "App Store",
    summary: "ShowRecorder 1.2, on the App Store since November 23.",
    changes: [
      "Crash reports and usage are sent from every build. Settings › Share crash reports and usage turns them off; the privacy policy lists what is sent.",
      "Selecting several Shows to delete, and Settings › Storage › Free Up Space…, are in every build.",
      "Settings links to ShowRecorder on Facebook, next to Help.",
    ],
  },
  {
    version: "1.2.13",
    date: "2026-11-14",
    channel: "TestFlight beta",
    summary: "Easier Show deletes, and cleaning up several Shows at once.",
    changes: [
      "Deleting a Show asks once, \"Delete for good?\", with no Show name to type.",
      "The open Show can be ended and deleted in one step.",
      "A Show whose files were removed in the Files app can be deleted.",
      "In TestFlight builds: select several Shows in the Shows list, or every Show with nothing left in it, and delete them at once. Settings › Storage › Free Up Space… opens it too.",
      "Swiping to delete a Show no longer crashes the app.",
    ],
  },
  {
    version: "1.2.11",
    date: "2026-11-10",
    channel: "TestFlight beta",
    summary: "Mixer Link for the Behringer WING, for testers with a WING.",
    changes: [
      "Mixer Link finds a Behringer WING and names each of its 48 USB Channels after the Source patched to it, with its color.",
      "A rename or re-patch on the WING shows up within a few seconds.",
    ],
  },
  {
    version: "1.1.21",
    date: "2026-11-10",
    channel: "App Store",
    summary: "With 32 channels, the record screen fits and all meters line up.",
    changes: [
      "32 USB Channels fit on the record screen instead of running off both sides, and every channel number is the same size, so all meters end on one line.",
    ],
  },
  {
    version: "1.2.10",
    date: "2026-11-09",
    channel: "TestFlight beta",
    summary: "With 32 channels, all meters line up.",
    changes: [
      "Every channel number on the record screen is the same size, so with 32 channels all meters end on one line.",
    ],
  },
  {
    version: "1.2.9",
    date: "2026-11-09",
    channel: "TestFlight beta",
    summary: "32 channels fit on the record screen.",
    changes: [
      "With 32 channels, every meter fits across the iPhone screen instead of pushing the record screen off the sides.",
    ],
  },
  {
    version: "1.2.8",
    date: "2026-11-09",
    channel: "TestFlight beta",
    summary: "A 32-channel Demo signal for testers.",
    changes: [
      "TestFlight builds offer a 32-channel Demo signal next to the 18-channel one, so testers can try a 32-channel Take without an X32.",
    ],
  },
  {
    version: "1.2.7",
    date: "2026-11-08",
    channel: "TestFlight beta",
    summary: "Stop waits for a slow Drive to finish, and Settings has a Help row.",
    changes: [
      "With a slow Drive, Stop waits while the Drive is still writing and says \"Saving to the Drive… Don't unplug.\" until every Stem is finished.",
      "Settings has a Help row that opens the docs.",
      "Going offline no longer hides the beta features until the next launch.",
      "The support email says which plan you're on: Free, Trial or Pro.",
    ],
  },
  {
    version: "1.2.6",
    date: "2026-11-07",
    channel: "TestFlight beta",
    summary: "Auto-gain keeps the mix exactly and leaves USB-fed channels alone; the Auto-gain sheet fits the iPhone.",
    changes: [
      "Auto-gain moves each preamp in the mixer's own 0.5 dB steps, so the fader and sends always make up the same amount and the mix stays put.",
      "A channel fed from USB on the XR18 gets no gain move, and the Auto-gain sheet says why.",
      "The Auto-gain sheet fits the iPhone screen at every text size.",
      "A Take that couldn't reach its Drive ends in an orange summary that says it was saved on this device only.",
      "Deleting on a slow Drive no longer stalls the app.",
    ],
  },
  {
    version: "1.2.5",
    date: "2026-11-07",
    channel: "TestFlight beta",
    summary: "Arming a channel from its menu takes the first tap.",
    changes: [
      "The \"Arm channel\" and \"Don't arm channel\" menu on a channel's meter no longer drops taps while the meters move.",
    ],
  },
  {
    version: "1.2.4",
    date: "2026-11-07",
    channel: "TestFlight beta",
    summary: "A 2-input interface records one stereo file.",
    changes: [
      "With an interface that has exactly two USB Channels and both armed, each Take is one stereo file instead of two mono files. Arm only one and you get a mono file as before.",
    ],
  },
  {
    version: "1.1.19",
    date: "2026-11-06",
    channel: "App Store",
    summary: "The landscape record screen fits with Display Zoom and larger text.",
    changes: [
      "The record screen fits in landscape with Display Zoom and larger text.",
    ],
  },
  {
    version: "1.2.3",
    date: "2026-11-06",
    channel: "TestFlight beta",
    summary: "Choose which channels record, and a rating request after a couple of good Takes.",
    changes: [
      "Choose which USB Channels record (Pro or the Trial): long-press a channel's meter and leave it out, and it gets no file. A Template keeps the choice.",
      "After your second clean Take, the app may ask for an App Store rating when the Show list appears.",
    ],
  },
  {
    version: "1.2.2",
    date: "2026-11-04",
    channel: "TestFlight beta",
    summary: "The landscape record screen fits with Display Zoom and larger text.",
    changes: [
      "In landscape, when the record screen's column doesn't fit, a compact one takes its place: the Show name moves to the header and Record stays the same size.",
      "Shows, Names and Gain are buttons with a symbol over the word, each big enough to tap.",
    ],
  },
  {
    version: "1.2.1",
    date: "2026-11-03",
    channel: "TestFlight beta",
    summary: "TestFlight builds also report each Take and the problems the app catches without crashing.",
    changes: [
      "Usage now includes when a Take starts and ends: its number of channels, where it records, the mixer family, its length, any Dropouts and why it ended.",
      "A Drive that stops writing during a Take, a Stem Repair can't fill and a Show the iPhone refuses to delete are reported, without Show names or file names.",
    ],
  },
  {
    version: "1.2.0",
    date: "2026-11-03",
    channel: "TestFlight beta",
    summary: "The first 1.2 test build: crash reports and usage from TestFlight builds, with a switch to turn them off.",
    changes: [
      "TestFlight builds send crash reports and a short list of usage events to the developer, with a random ID for each install. Never your recordings, Show names, notes, channel names or file names. Settings › Share crash reports and usage turns it off. The App Store version sends nothing.",
      "Folders in the Shows folder that aren't Shows are no longer listed as a Show.",
      "Finding the mixer is quicker: once one of its ports answers, the app stops waiting for the other one.",
    ],
  },
  {
    version: "1.1.18",
    date: "2026-10-31",
    channel: "App Store",
    summary: "ShowRecorder 1.1: the Behringer X32 and Midas M32, auto-gain with Pro, an Apple Watch app and a Live Activity.",
    changes: [
      "The Behringer X32 and Midas M32 record all 32 USB Channels from the mixer's USB card, with names and colors from the mixer over Mixer Link. So far this has run only against an X32 emulator, not a real mixer: try it at a rehearsal first, and tell us how it goes.",
      "Auto-gain (Pro) sets each channel's preamp to -18 dBFS on an XR18 or MR18 over Mixer Link, moving the fader, sends and dynamics the other way so the mix stays the same. Undo puts it all back.",
      "An Apple Watch app shows whether the iPhone is Ready or recording, drops Markers, and starts and stops a Take from your wrist.",
      "A Live Activity shows the running Take, its time and Marker count on the Lock Screen and in the Dynamic Island.",
      "On an XR18, MR18, X32 or M32, after a re-patch, each file (Pro) is named after what the mixer really routes to its USB Channel.",
      "If the mixer's USB routing changes during a Take, the record screen warns you and a Marker marks the moment.",
      "The Drive shows by its name, not a long code.",
      "The Reaper project (Pro) has a marker where a channel was renamed on the mixer during a Take.",
      "On the X32 and M32, auto-gain stays in the public beta.",
    ],
  },
  {
    version: "1.0.3",
    date: "2026-10-28",
    channel: "App Store",
    summary: "ShowRecorder 1.0 is on the App Store for iPhone and iPad.",
    changes: [
      "Free records every USB Channel, one 24-bit WAV file per channel.",
      "Free to download with a 14-day Trial of everything; Pro is a one-time purchase.",
    ],
  },
  {
    version: "1.1.17",
    date: "2026-10-26",
    channel: "TestFlight beta",
    summary: "A Drive that drops out and comes back is handled more safely.",
    changes: [
      "A Drive that fails and comes back within a split second joins the Take again, with its Stems lined up with this iPhone's.",
      "Pressing Stop just as a Drive joins a Take no longer keeps writing to that Drive after Stop.",
    ],
  },
  {
    version: "1.1.16",
    date: "2026-10-23",
    channel: "TestFlight beta",
    summary: "WAV time stamps match the moment you pressed Record.",
    changes: [
      "Each Stem's time stamp is the moment you pressed Record, minus Pre-roll, and its audio starts there too, even when the Drive was slow to start.",
      "A Drive that fails as it joins a running Take no longer reports dropped frames that never happened.",
      "Changing Pre-roll or the sample rate while a Take is being saved no longer shows \"Couldn't start\".",
      "Renaming a Marker or repairing a Take no longer damages a Stem that a DAW saved again, and a line break in a name no longer breaks the Reaper project.",
    ],
  },
  {
    version: "1.1.15",
    date: "2026-10-22",
    channel: "TestFlight beta",
    summary: "Record no longer freezes the screen on a slow USB stick.",
    changes: [
      "Pressing Record no longer freezes the screen while the app waits on the Drive. The button says Starting for at most about 1.5 seconds, and a Drive that is slower starts the Take on this iPhone and joins when it is ready.",
      "During a Take, Markers, Gaps and Dropouts are written without freezing the screen, and names typed during a Take are put on its files after Stop the same way.",
      "Recording to the Drive only, a Take left on this iPhone is no longer re-read on every move, and a Drive Copy whose write failed is finished when the Drive is back.",
      "Deleting one Take's Device copy checks the Drive first.",
    ],
  },
  {
    version: "1.1.14",
    date: "2026-10-20",
    channel: "TestFlight beta",
    summary: "Steadier Takes around a call or Siri, and safer Drive Copies.",
    changes: [
      "A Take started while a call or Siri has stopped the input starts its silence at the press, and input comes back on its own.",
      "Recording to the Drive only, a short interruption or an earlier slow Drive no longer makes this iPhone stand in.",
      "Audio only this iPhone holds is never removed until the Drive is checked to hold all of it, and a Drive that fails while saving no longer damages a Stem.",
    ],
  },
  {
    version: "1.1.13",
    date: "2026-10-19",
    channel: "TestFlight beta",
    summary: "Choose where a Take records, and steadier recording to a slow Drive.",
    changes: [
      "Settings › Storage › Record to: this iPhone, the Drive, or both.",
      "A slow USB stick no longer makes the screen stutter, and a Drive Copy left unfinished is completed when the Drive is back.",
      "A Copy that ran out of space says it's full, and Repair never writes silence over real audio.",
    ],
  },
  {
    version: "1.1.12",
    date: "2026-10-17",
    channel: "TestFlight beta",
    summary: "A warning when a Take records only silence.",
    changes: [
      "If every channel stays silent for about 13 seconds during a Take, a banner says so and what to check. The Take keeps recording.",
      "Mixer Link keeps one connection to the mixer, so connecting is steadier.",
      "A slow Drive no longer holds up the rest of the app.",
      "The Contact support email has the version and build in its subject and a Diagnostics block you can delete.",
    ],
  },
  {
    version: "1.1.11",
    date: "2026-10-16",
    channel: "TestFlight beta",
    summary: "Clearer word on what interrupted a Take.",
    changes: [
      "When audio input is interrupted, the banner says why: a muted built-in mic, a disconnected input, or another app or a call.",
      "After a Dropout, the silence that fills the gap sits exactly where the audio was lost.",
      "Pro shows its launch price.",
    ],
  },
  {
    version: "1.1.10",
    date: "2026-10-16",
    channel: "TestFlight beta",
    summary: "Hold to stop on the iPhone, and a watch that reconnects by itself.",
    changes: [
      "Stop a Take on the iPhone or iPad by holding Stop for a second, like on the Apple Watch.",
      "The Apple Watch reconnects by itself when you raise your wrist.",
      "Green banners fade after 10 seconds, and you can tap × or swipe one away.",
    ],
  },
  {
    version: "1.1.9",
    date: "2026-10-15",
    channel: "TestFlight beta",
    summary: "A Marker from the Lock Screen, and a steadier Apple Watch.",
    changes: [
      "Place a Marker from the Lock Screen or the Dynamic Island while a Take is running.",
      "The Apple Watch no longer quits on Record, and shows the last status when the iPhone is locked.",
      "The Trial chip says what it is, and the Drive and warning chips stay readable in portrait.",
    ],
  },
  {
    version: "1.1.8",
    date: "2026-10-15",
    channel: "TestFlight beta",
    summary: "Free records every channel.",
    changes: [
      "Free records every USB Channel of your mixer as separate Stems.",
      "Pro adds channel names and colors from the mixer, the second Copy on a Drive, unlimited Markers, auto-gain and clip protection. The 14-day Trial includes everything.",
      "Settings has a Contact support row.",
    ],
  },
  {
    version: "1.1.7",
    date: "2026-10-15",
    channel: "TestFlight beta",
    summary: "Clip protection (in beta, Pro).",
    changes: [
      "Clip protection turns a clipping channel's preamp down on the mixer during a Take and raises its fader to match, at most 12 dB per Take, with a Marker for each move. Off until you switch it on.",
      "Swipe away the green summary after a Take.",
      "Settings shows the version and build number.",
    ],
  },
  {
    version: "1.1.6",
    date: "2026-10-15",
    channel: "TestFlight beta",
    summary: "Auto-gain (in beta, Pro).",
    changes: [
      "Auto-gain sets each channel's preamp on the mixer to -18 dBFS over Mixer Link, moving the fader, sends and dynamics the other way so the mix stays the same.",
      "Undo puts every channel back, and auto-gain never runs during a Take.",
    ],
  },
  {
    version: "1.1.5",
    date: "2026-10-15",
    channel: "TestFlight beta",
    summary: "A quicker, safer Stop.",
    changes: [
      "Stop waits at most about 5 seconds on a Drive that has stopped answering, instead of freezing the screen.",
      "Repair at Stop keeps all the audio a Copy recorded inside its own Gap.",
      "Swipe a yellow warning away; in landscape, warnings sit in the top row and never cover the meters.",
      "Mixer Link says when it's on a different mixer than the one you Armed, and tries again when the network port is briefly busy.",
    ],
  },
  {
    version: "1.1.4",
    date: "2026-10-14",
    channel: "TestFlight beta",
    summary: "A steadier Drive during a Take.",
    changes: [
      "A Drive pulled during a Take and plugged back in no longer loses the seconds before it was pulled; Repair fills the whole Gap.",
      "Plugging a Drive in during a Take is steadier.",
      "Mixer Link follows the input you Arm and reconnects more reliably.",
    ],
  },
  {
    version: "1.1.3",
    date: "2026-10-13",
    channel: "TestFlight beta",
    summary: "An Apple Watch app, free for everyone.",
    changes: [
      "From your wrist: see whether the iPhone is Armed or recording and for how long, drop Markers, start a Take while the iPhone is Armed, and stop with a press and hold so a stray tap can't end a song.",
      "The Take you're recording also shows in the watch's Smart Stack.",
      "If the mixer's USB routing changes during a Take, the record screen warns you and a Marker marks the moment. The Take carries on.",
      "The Marker list shows gain and routing Markers as themselves, not as Dropouts.",
      "The Drive shows by its name, and Mixer Link problems are in plain words.",
      "On the X32 and M32, the X-LIVE card is recognized as well as the X-USB.",
    ],
  },
  {
    version: "1.1.2",
    date: "2026-10-13",
    channel: "TestFlight beta",
    changes: [
      "Mixer Link connects again on iPhone and iPad. In 1.1.1 it failed with \"error 22 - Invalid argument\" even when Find Mixers found the mixer.",
    ],
  },
  {
    version: "1.1.1",
    date: "2026-10-12",
    channel: "TestFlight beta",
    changes: [
      "Behringer X32 and Midas M32 in the beta: names and colors for all 32 USB Channels over Mixer Link.",
      "Each Stem is named after what's actually patched to its USB channel, on the X32, M32, XR18 and MR18.",
      "On Free, the Channel names page says that files use the mixer's names.",
    ],
  },
  {
    version: "1.1.0",
    date: "2026-10-12",
    channel: "TestFlight beta",
    changes: [
      "The Take you're recording shows in the Dynamic Island and on the Lock Screen: the Take, the Show, the time recorded and the number of Markers, so you can see it's still running without opening the app.",
      "Tapping it opens ShowRecorder on the record screen. It goes away as soon as you stop the Take.",
    ],
  },
  {
    version: "1.0.1",
    date: "2026-10-12",
    channel: "TestFlight beta",
    changes: [
      "The Mac app joins the TestFlight beta, alongside iPhone and iPad.",
      "Channel names under the meters break between words, never in the middle of one.",
    ],
  },
  {
    version: "1.0.0",
    date: "2026-10-11",
    channel: "App Store review",
    summary: "The first release, for iPhone and iPad.",
    changes: [
      "One 24-bit WAV file per USB Channel, at the mixer's 48 kHz or up to 96 kHz on interfaces that offer it.",
      "Channel names and colors from a Behringer X Air XR18 or MR18 over its Wi-Fi, with Find Mixers to locate it.",
      "A second Copy on a USB drive as you record, filled back in after the Take if the drive drops out.",
      "Takes saved every 2 seconds, and finished the next time the app opens if it closes mid-Take.",
      "Pre-roll, Markers, a Show report and a Reaper project for every Show, and Templates for each venue.",
      "Free to download with a 14-day Trial of everything; Pro is a one-time purchase, shared with Family Sharing.",
    ],
  },
];

// Before 1.0: the public beta's builds, summed up in one line on the page.
export const BETA_SUMMARY =
  "ShowRecorder went through 24 TestFlight builds (0.1.0 to 0.1.23), with testers recording real shows.";

// The newest release on a channel (RELEASES is newest first): llms.txt and the structured data name these versions.
export function newestRelease(channel: Channel): Release | undefined {
  return RELEASES.find((r) => r.channel === channel);
}
