import { readFileSync } from "node:fs";
import path from "node:path";
import { facts } from "@/lib/llms";
import { PAGES } from "@/lib/metadata";

// iOS 1.1 is on the App Store; the Mac and the 1.2 builds are TestFlight only. The home FAQ and the privacy wording
// must say so. Privacy: from version 1.2 every build, App Store included, sends crash reports and usage, which Settings
// turns off (ADR 0007, TelemetryAvailability).

const ROOT = path.resolve(__dirname, "..");
const home = readFileSync(path.join(ROOT, "app", "page.tsx"), "utf8");
const questions = [...home.matchAll(/^\s*q: "([^"]+)"/gm)].map((m) => m[1]);
const answer = (q: string) => {
  const start = home.indexOf(`q: "${q}"`);
  return home.slice(start, home.indexOf("\n  },", start));
};

describe("home FAQ for an app on the App Store", () => {
  it("has questions to check", () => {
    expect(questions.length).toBeGreaterThan(5);
  });

  it("asks no question about \"the beta\"", () => {
    expect(questions.filter((q) => /\bthe beta\b/i.test(q))).toEqual([]);
  });

  it("says the App Store version is for iPhone and iPad and the Mac is in the TestFlight beta", () => {
    const mac = answer("Is there a Mac version?");
    expect(mac).toMatch(/App Store version \(\$\{newestRelease\("App Store"\)\?\.version \?\? "[\d.]+"\}\) is for iPhone and iPad/);
    expect(mac).toMatch(/TestFlight beta/);
    expect(mac).not.toMatch(/release of 1\.0/);
  });

  // Since 1.2 every build sends crash reports and usage (TelemetryAvailability is .everyone), so the answer says
  // what is sent and how to turn it off, not that the App Store version sends nothing.
  it("does not say nothing is sent anywhere, and says what is sent and how to turn it off", () => {
    expect(home).not.toMatch(/Nothing is sent anywhere\./);
    expect(answer("Do I need an internet connection?")).toMatch(/sends crash reports and usage, never your recordings/);
  });
});

describe("privacy wording matches what the app sends (every build since 1.2, TelemetryAvailability .everyone)", () => {
  it("in llms.txt", () => {
    const line = facts().find((l) => l.startsWith("- Privacy:"))!;
    expect(line).not.toMatch(/collects no data/);
    expect(line).not.toMatch(/TestFlight beta builds send/);
    expect(line).toMatch(/From version 1\.2, every build .*crash reports and usage/);
    expect(line).toMatch(/never recordings/);
    expect(line).toMatch(/Share crash reports and usage/);
  });

  it("in the privacy page description", () => {
    expect(PAGES.privacy.description).not.toMatch(/collects no data/);
    expect(PAGES.privacy.description).toMatch(/crash reports and usage/);
    expect(PAGES.privacy.description).toMatch(/turn (that )?off/);
  });
});
