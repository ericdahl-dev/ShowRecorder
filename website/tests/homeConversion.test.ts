import { readFileSync } from "node:fs";
import path from "node:path";
import { SITE_DESCRIPTION, ctaNote } from "@/lib/site";

// Home page conversion work (#719): what the hero says, what happens after the click, the launch list.

const ROOT = path.resolve(__dirname, "..");
const read = (...p: string[]) => readFileSync(path.join(ROOT, ...p), "utf8");

describe("the line under the call to action (#719)", () => {
  it("says what happens after the click while the button is TestFlight", () => {
    expect(ctaNote(true)).toBe(
      "The beta is free. Opens Apple's TestFlight app: install TestFlight, tap Accept, then Install.",
    );
  });

  it("gives the price once the button is the App Store (#382)", () => {
    expect(ctaNote(false)).toBe("Free to download, 14-day Trial of everything.");
  });

  it("is on the home hero, every mixer hero and the closing band, and the App Store wording is gone", () => {
    expect(read("app", "page.tsx")).toMatch(/\{ctaNote\(false\)\}/);
    expect(read("components", "MixerHero.tsx")).toMatch(/\{ctaNote\(beta\)\}/);
    expect(read("components", "GetBand.tsx")).toMatch(/\{ctaNote\(beta\)\}/);
    for (const file of [
      read("app", "page.tsx"),
      read("components", "MixerHero.tsx"),
      read("components", "GetBand.tsx"),
      read("app", "mixers", "xr18", "page.tsx"),
      read("app", "mixers", "x32", "page.tsx"),
    ]) {
      expect(file).not.toMatch(/Free to download/);
    }
  });
});

describe("the home hero (#719)", () => {
  const home = read("app", "page.tsx");
  const hero = home.slice(home.indexOf('<section id="top"'), home.indexOf("</section>", home.indexOf('<section id="top"')));

  it("names the category and who it is for, within the kit's split hero's 45 characters, and keeps no laptop in the lead", () => {
    const h1 = hero.match(/<h1 id="hero-title">([^<]+)<\/h1>/)?.[1] ?? "";
    expect(h1).toBe("Multitrack every channel of your mixer");
    expect(h1.length).toBeLessThanOrEqual(45);
    expect(hero).toMatch(/No laptop at the gig\./);
  });

  it("opens on the headline, with no mark above it (the header's logo already shows it)", () => {
    expect(hero).not.toMatch(/<Mark \/>/);
  });

  it("says which mixers and devices work, under the headline", () => {
    expect(hero).toMatch(/className="compat"/);
    const compat = hero.slice(hero.indexOf('className="compat"'));
    expect(compat).toMatch(/XR18 and MR18/);
    expect(compat).toMatch(/X32 and M32<\/a>/);
    expect(compat).toMatch(/iPhone 15 or later/);
    expect(compat).toMatch(/iPad/);
    expect(compat).toMatch(/iOS 26/);
  });

  it("keeps the XR18 page link in the hero, and puts the Show-Safe line and /compare under the button in the section below the pricing", () => {
    expect(hero).toMatch(/href="\/mixers\/xr18"/);
    const home = read("app", "page.tsx");
    const section = home.slice(home.indexOf('id="email"'), home.indexOf('id="faq"'));
    expect(section).toMatch(/A Take never stops because of a Trial, a limit or a license\./);
    expect(section).toMatch(/href="\/compare"/);
    expect(section.indexOf("<AppStoreBadge")).toBeLessThan(section.indexOf("A Take never stops"));
  });
});

describe("the home page order and FAQs (#719)", () => {
  const home = read("app", "page.tsx");

  it("runs hero, how a show goes, what you need, Promise, features, pricing, FAQ, then the closing band", () => {
    const at = (needle: string) => home.indexOf(needle, home.indexOf("export default function Home"));
    const order = ['id="top"', 'id="how"', 'id="need"', 'id="promise"', 'id="features"', 'id="pricing"', 'id="faq"', "<GetBand"].map(at);
    expect(order.every((i) => i > -1)).toBe(true);
    expect([...order].sort((a, b) => a - b)).toEqual(order);
  });

  it("answers whether ShowRecorder is safe for a real gig, from what the app does", () => {
    expect(home).toMatch(/q: "Is ShowRecorder safe for a real gig\?"/);
    expect(home).toMatch(/Files are saved every 2 seconds/);
    expect(home).toMatch(/test Take/);
  });

  it("answers what it costs: Free is every USB Channel, and TestFlight builds last 90 days", () => {
    expect(home).toMatch(/q: "What does ShowRecorder cost\?"/);
    expect(home).toMatch(/expire after 90 days/);
    expect(home).toMatch(/Free records every USB Channel/);
    expect(home).not.toMatch(/so every USB Channel records/);
  });

  it("does not claim beta recordings carry over", () => {
    expect(home).not.toMatch(/carry over/i);
  });

  it("shows fewer feature cards on phones and links the features page", () => {
    expect(home).toMatch(/card--more/);
    expect(read("app", "globals.css")).toMatch(/max-width: 639px\)\s*\{\s*\.card--more\s*\{\s*display: none/);
    expect(home).toMatch(/href="\/features"/);
  });
});

describe("any class-compliant USB mixer records; only Mixer Link is for named mixers (#721)", () => {
  const home = read("app", "page.tsx");
  const hero = home.slice(home.indexOf('<section id="top"'), home.indexOf("</section>", home.indexOf('<section id="top"')));

  it("the hero compatibility line says any class-compliant USB mixer or audio interface", () => {
    const compat = hero.slice(hero.indexOf('className="compat"'), hero.indexOf("</p>", hero.indexOf('className="compat"')));
    expect(compat).toMatch(/Records any class-compliant USB mixer or audio interface\./);
    expect(compat).toMatch(/Mixer Link adds channel names and colors from the/);
    expect(compat).toMatch(/XR18 and MR18/);
    expect(compat).toMatch(/X32 and M32<\/a>/);
    expect(compat).toMatch(/iPhone 15 or later/);
  });

  it("the site description, llms.txt and 'What you need' do not say a named mixer is required", () => {
    expect(SITE_DESCRIPTION).toMatch(/class-compliant USB mixer/);
    expect(read("lib", "llms.ts")).toMatch(/a class-compliant USB mixer or audio interface/);
    expect(read("lib", "llms.ts")).not.toMatch(/and a compatible mixer/);
    expect(home).toMatch(/title: "A class-compliant USB mixer"/);
    expect(home).not.toMatch(/title: "A compatible mixer"/);
  });

  it("the 'Which mixers work?' FAQ leads with any class-compliant mixer, then names who gets Mixer Link", () => {
    const faq = home.slice(home.indexOf('q: "Which mixers work?"'), home.indexOf('q: "Can I record an XR18'));
    expect(faq).toMatch(/a: "Any class-compliant USB mixer or audio interface records every channel it sends\./);
    expect(faq).toMatch(/Mixer Link adds channel names and colors for the Behringer X Air XR18 and MR18/);
  });
});

describe("FAQ answers checked against the app (1.3)", () => {
  const home = read("app", "page.tsx");

  it("names the App Store version from the changelog, not a fixed number", () => {
    const mac = home.slice(home.indexOf('q: "Is there a Mac version?"'), home.indexOf('q: "What if the Drive'));
    expect(mac).toMatch(/newestRelease\("App Store"\)/);
    expect(mac).not.toMatch(/1\.1\.21/);
  });

  it("does not say the App Store version sends nothing: crash reports and usage are on in every build since 1.2", () => {
    const telemetry = read("..", "Packages", "ShowRecorderKit", "Sources", "Recording", "TelemetryAvailability.swift");
    expect(telemetry).toMatch(/level: AvailabilityLevel = \.everyone/);
    expect(home).not.toMatch(/App Store version sends nothing/);
    const internet = home.slice(home.indexOf('q: "Do I need an internet connection?"'), home.indexOf('q: "Which mixers work?"'));
    expect(internet).toMatch(/Settings › Share crash reports and usage/);
  });
});
