import { existsSync, readFileSync } from "node:fs";
import path from "node:path";
import { DOCS } from "@/lib/docs";
import { featureGroups, inBetaFeatures } from "@/lib/features";
import { showKit } from "./showKit";

// Choosing which USB Channels record (#991). On for everyone in the app since #1138, in 1.2, which is on the App Store,
// so the site lists it with the App Store features. The facts come from the app's own code.
const SITE = path.resolve(__dirname, "..");
const REPO = path.resolve(SITE, "..");
const read = (...p: string[]) => readFileSync(path.join(SITE, ...p), "utf8");
const swift = (p: string) => readFileSync(path.join(REPO, p), "utf8");
const pagePath = path.join(SITE, "app", "docs", "arming-channels", "page.mdx");
const page = () => readFileSync(pagePath, "utf8");

const TITLE = "Choose which channels record";

describe("choosing which channels record", () => {
  it("is a Pro feature with the App Store features, out of the beta list, as its rule is on for everyone", () => {
    expect(swift("Packages/ShowRecorderKit/Sources/Recording/ChannelArming.swift")).toMatch(/level: AvailabilityLevel = \.everyone/);
    expect(featureGroups.flatMap((g) => g.features).find((f) => f.title === TITLE)).toMatchObject({ tier: "pro" });
    expect(inBetaFeatures.map((f) => f.title)).not.toContain(TITLE);
  });

  it("has a docs page in the docs list and on the docs index", () => {
    expect(existsSync(pagePath)).toBe(true);
    expect(DOCS.map((d) => d.slug)).toContain("arming-channels");
    expect(read("app", "docs", "page.mdx")).toContain("(/docs/arming-channels)");
  });

  it("is not called a beta feature anywhere in the docs, as it is in the App Store version", () => {
    const line = (doc: string) => read("app", "docs", ...doc.split("/")).split("\n").filter((l) => l.includes("(/docs/arming-channels)"));
    const mentions = [page(), DOCS.find((d) => d.slug === "arming-channels")!.description, ...line("page.mdx"), ...line("templates/page.mdx")];
    expect(mentions).toHaveLength(4);
    for (const text of mentions) expect(text).not.toMatch(/\bbeta\b|not yet in the App Store version/i);
  });

  it("uses the app's own words for the menu and the header", () => {
    for (const name of showKit().channelArmMenuNames) expect(page()).toContain(`**${name} 5**`);
    const state = swift("Packages/ShowRecorderKit/Sources/Recording/RecordScreenState.swift");
    expect(state).toContain("of \\(s.usbChannelCount) armed");
    expect(page()).toContain("13 of 18 armed");
    const none = state.match(/noChannelArmedText = "([^"]+)"/)?.[1];
    expect(none).toBeDefined();
    expect(page()).toContain(none!);
  });

  it("covers how arming works: touch and hold, a dimmed lane still meters, locked during a Take, Free records all", () => {
    for (const re of [/[Tt]ouch and hold a channel's meter/, /meter still moves/, /during a Take/, /Free and an ended Trial record every USB Channel/, /per hour/])
      expect(page()).toMatch(re);
  });

  it("is listed in what a Template saves", () => {
    expect(read("app", "docs", "templates", "page.mdx")).toMatch(/- \*\*Which USB Channels are armed\*\*[^\n]*\(\/docs\/arming-channels\)/);
  });
});
