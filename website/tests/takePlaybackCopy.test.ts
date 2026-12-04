import { readFileSync } from "node:fs";
import path from "node:path";
import { featureGroups, inBetaFeatures } from "@/lib/features";

// Listening to a Take (#1257, 1.3.0): a Pro feature offered in Debug and TestFlight builds only
// (TakePlaybackAvailability), so the site lists it in the beta, never with the App Store features.
const repo = path.resolve(__dirname, "..", "..");
const level = readFileSync(path.join(repo, "Packages/ShowRecorderKit/Sources/Recording/TakePlayback.swift"), "utf8").match(
  /level: AvailabilityLevel = \.(\w+)/,
)?.[1];
const TITLE = "Listen to a Take";

describe("listening to a Take", () => {
  it("reads the rule from the app", () => {
    expect(level).toBeDefined();
  });

  it.runIf(level === "debugAndTestFlight")("is a Pro feature in the beta list only", () => {
    expect(inBetaFeatures.find((f) => f.title === TITLE)).toMatchObject({ tier: "pro" });
    expect(featureGroups.flatMap((g) => g.features).map((f) => f.title)).not.toContain(TITLE);
  });
});
