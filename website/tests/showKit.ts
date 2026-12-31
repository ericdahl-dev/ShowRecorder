import { readFileSync } from "node:fs";
import path from "node:path";

// The app's words and numbers that live in ShowKit (github.com/ericdahl-dev/ShowKit), not in this repository, since
// #1294 and #1296. The site's tests can't read that source, so these are copied from it, and `showKit()` fails when
// ShowRecorder pins another ShowKit version: read the sources named below at the new tag, correct what changed (and
// the pages that quote it), then set CONFIRMED_AT to that version.
const CONFIRMED_AT = "0.9.11";

const COPIED = {
  // Sources/AutoGain/AutoGainRule.swift: `targetDbfs: Double = -18`
  autoGainTargetDbfs: "-18",
  // Sources/Meters/ChannelArmMenuItem.swift: `accessibilityName`
  channelArmMenuNames: ["Don't arm channel", "Arm channel"],
};

export function showKit() {
  const manifest = readFileSync(path.resolve(__dirname, "..", "..", "Packages", "ShowRecorderKit", "Package.swift"), "utf8");
  const pinned = manifest.match(/ericdahl-dev\/ShowKit", exact: "([^"]+)"/)?.[1];
  if (pinned !== CONFIRMED_AT)
    throw new Error(`ShowRecorder pins ShowKit ${pinned}, but website/tests/showKit.ts was confirmed at ${CONFIRMED_AT}: see that file.`);
  return COPIED;
}
