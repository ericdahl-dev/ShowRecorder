import { readFileSync } from "node:fs";
import path from "node:path";
import { PAGES } from "@/lib/metadata";
import { worksNow } from "@/lib/mixers";
import { X32_FAQS } from "@/lib/mixerFaqs";


// Mixer landing pages: one per mixer family that works, with what is true for that mixer only.
// The X32 and M32 are in the App Store app since 1.1.18 (tests/x32AppStore.test.ts).

const ROOT = path.resolve(__dirname, "..");
const x32Page = readFileSync(path.join(ROOT, "app", "mixers", "x32", "content.mdx"), "utf8");

describe("the X32 and M32 page", () => {
  it("has a title that fits a share card and names both mixers", () => {
    expect(PAGES.mixersX32.path).toBe("/mixers/x32");
    expect(PAGES.mixersX32.title.length).toBeLessThanOrEqual(62);
    expect(PAGES.mixersX32.title).toMatch(/X32/);
    expect(PAGES.mixersX32.title).toMatch(/M32/);
  });

  it("says the X32 and M32 are on the App Store", () => {
    expect(PAGES.mixersX32.description).toMatch(/App Store/);
    expect(x32Page).toMatch(/App Store/);
  });

  it("covers what is only true of the X32: 32 USB Channels, the USB card and a network for Mixer Link", () => {
    expect(x32Page).toMatch(/32 USB Channels/);
    expect(x32Page).toMatch(/X-USB/);
    expect(x32Page).toMatch(/Ethernet/);
  });

  // #482 B, updated 2026-12-20: said plainly, near the top, as its own callout: run on real desks.
  it("says near the top that it has been run on real desks, beside the usual setup the first time out", () => {
    const callout = x32Page.match(/^> .+$/m)?.[0] ?? "";
    expect(x32Page.indexOf(callout)).toBeLessThan(x32Page.indexOf("## What you get"));
    expect(callout).toMatch(/real desks/);
    expect(callout).toMatch(/usual setup/);
    expect(callout).toMatch(/which USB card/);
  });

  it("says setup should show 32 USB Channels, and to tell us if it doesn't", () => {
    expect(x32Page).toMatch(/should show \*\*32 USB Channels\*\*/);
    expect(x32Page).toMatch(/If it doesn't, tell us/);
  });

  it("says the X-LIVE and DN32-LIVE cards are untested", () => {
    expect(x32Page).toMatch(/X-LIVE and DN32-LIVE cards haven't been tested/);
  });

  // #503: no X32 USB card's name has been seen yet; if one isn't recognized, the names never appear.
  // The sign of a name we don't recognize is no Mixer Link section, not missing names (no router does that too).
  it("asks testers who see no Mixer Link section with the mixer plugged in for the USB name their card shows", () => {
    expect(x32Page).toMatch(/If Settings has no \*\*Mixer Link\*\* section with the mixer plugged in, tell us the name under \*\*Settings › Audio interface\*\*/);
  });

  it("is linked from the X32 entry in Supported mixers", () => {
    expect(worksNow.find((m) => /X32/.test(m.name))?.href).toBe("/mixers/x32");
  });
});

const xr18Page = readFileSync(path.join(ROOT, "app", "mixers", "xr18", "content.mdx"), "utf8");

describe("the XR18 page", () => {
  it("has a title that fits a share card and names the XR18 only, now the MR18 has its own page", () => {
    expect(PAGES.mixersXR18.path).toBe("/mixers/xr18");
    expect(PAGES.mixersXR18.title.length).toBeLessThanOrEqual(62);
    expect(PAGES.mixersXR18.title).toMatch(/XR18/);
    expect(PAGES.mixersXR18.description).toMatch(/XR18/);
    expect(PAGES.mixersXR18.description).not.toMatch(/MR18/);
  });

  it("covers what is only true of the X Air: 18 USB Channels, its own Wi-Fi, and the XR12 and XR16 sending none", () => {
    expect(xr18Page).toMatch(/18 USB Channels/);
    expect(xr18Page).toMatch(/Wi-Fi/);
    expect(xr18Page).toMatch(/XR12 and XR16/);
  });

  it("links the setup guide instead of repeating it", () => {
    expect(xr18Page).toMatch(/\]\(\/docs\/usb-cable-and-setup\)/);
  });

  it("is linked from the XR18 entry in Supported mixers", () => {
    expect(worksNow.find((m) => /XR18/.test(m.name))?.href).toBe("/mixers/xr18");
  });
});

// #482 A: both mixer pages are product pages: a hero with the call to action at the top, the page body, and the
// shared closing band, with the same sections in the same order.
describe("mixer page structure", () => {
  const read = (...p: string[]) => readFileSync(path.join(ROOT, ...p), "utf8");
  const headings = (mdx: string) => [...mdx.matchAll(/^## (.+)$/gm)].map((m) => m[1]);

  for (const slug of ["x32", "xr18"]) {
    it(`/mixers/${slug} opens with the mixer hero and closes with the get band`, () => {
      const page = read("app", "mixers", slug, "page.tsx");
      const hero = page.indexOf("<MixerHero");
      const body = page.indexOf("<Content");
      const band = page.indexOf("<GetBand");
      expect(hero).toBeGreaterThan(-1);
      expect(body).toBeGreaterThan(hero);
      expect(band).toBeGreaterThan(body);
    });

    it(`/mixers/${slug} has its h1 in the hero only, not in the body`, () => {
      expect(read("app", "mixers", slug, "content.mdx")).not.toMatch(/^# /m);
    });
  }

  it("the hero puts the call to action and the price line together", () => {
    const hero = read("components", "MixerHero.tsx");
    expect(hero).toMatch(/<AppStoreBadge/);
    expect(hero).toMatch(/className="price"/);
    expect(hero).toMatch(/<Mark/);
    expect(hero).toMatch(/className="lede"/);
  });

  it("the home page uses the same closing band as the mixer pages", () => {
    expect(read("app", "page.tsx")).toMatch(/<GetBand/);
  });

  it("both pages have the same sections in the same order", () => {
    expect(headings(x32Page)).toEqual(headings(xr18Page));
  });
});

describe("mixer page screenshots", () => {
  // No caption under a picture (the site's design rules): each screenshot's alt text describes it, and anything a
  // reader must see is a sentence before it.
  it("the XR18 page shows the recording screen and the Mixer Link settings, with no caption", () => {
    expect(xr18Page).toMatch(/<Screenshot shot=\{SHOTS\.heroPhone\}/);
    expect(xr18Page).toMatch(/<Screenshot shot=\{SHOTS\.mixerLink\}/);
    expect(xr18Page.match(/<figure className="shot">/g)).toHaveLength(2);
    expect(xr18Page).not.toMatch(/figcaption/);
  });

  it("the X32 page shows its one screenshot, the files named from the mixer, in the hero", () => {
    const page = readFileSync(path.join(ROOT, "app", "mixers", "x32", "page.tsx"), "utf8");
    const hero = page.slice(page.indexOf("<MixerHero"), page.indexOf("/>", page.indexOf("<MixerHero")));
    expect(hero).toMatch(/shot=\{SHOTS\.x32Files\}/);
    expect(hero).toMatch(/note="32 files named from the mixer"/);
    expect(hero).not.toMatch(/emulator/);
    expect(x32Page).not.toMatch(/<figure/);
    expect(x32Page).not.toMatch(/figcaption/);
  });
});

// #482 E: these are pages for people who haven't got the app yet, so they use plain words, not the app's own terms.
// "Mixer Link", "Find Mixers" and "USB Channels" stay: the app shows them, and the pages teach them.
describe("mixer pages in plain words", () => {
  for (const [name, page] of [["x32", x32Page], ["xr18", xr18Page]] as const) {
    it(`/mixers/${name} has none of the app's own terms`, () => {
      expect(page).not.toMatch(/\b(Arms?|Armed|Takes?|Stems?|Pre-roll|Show report)\b/);
    });
  }

  it("the XR18 page says once where it stands: 1.0 on the App Store, the public beta open now", () => {
    expect(xr18Page).not.toMatch(/App Review|comes to the App Store soon/);
    expect(xr18Page).toContain(`<a href={appStoreLink("site-xr18")}>App Store</a>`);
    expect(xr18Page.match(/public beta/g)?.length).toBe(1);
  });
});

// #482 C: the Trial line on each mixer page.
describe("the Trial line", () => {
  it("/mixers/xr18, on the App Store, tells everyone to start the 14-day Trial", () => {
    const body = readFileSync(path.join(ROOT, "app", "mixers", "xr18", "content.mdx"), "utf8");
    const pricing = body.slice(body.indexOf("## Free, Trial and Pro"), body.indexOf("## Where to get it"));
    expect(pricing).toMatch(/Start the 14-day Trial in \*\*Settings › Pro\*\*/);
    expect(pricing).not.toMatch(/beta/);
  });

  it("/mixers/x32, on the App Store, tells everyone to start the 14-day Trial; only auto-gain is beta", () => {
    const body = readFileSync(path.join(ROOT, "app", "mixers", "x32", "content.mdx"), "utf8");
    const pricing = body.slice(body.indexOf("## Free, Trial and Pro"), body.indexOf("## Where to get it"));
    expect(pricing).toMatch(/Start the 14-day Trial in \*\*Settings › Pro\*\*/);
    expect(pricing).not.toMatch(/beta isn't charged/);
    expect(pricing).toMatch(/Auto-gain\]\(\/docs\/auto-gain\) on the X32 and M32 is in the public beta only/);
  });
});

// #482 D: the facts a buyer checks before trying it.
describe("mixer page facts", () => {
  // A section between two headings; a renamed heading fails here instead of slicing the wrong text.
  const section = (body: string, from: string, to: string) => {
    expect(body).toContain(from);
    expect(body).toContain(to);
    return body.slice(body.indexOf(from), body.indexOf(to));
  };

  for (const slug of ["x32", "xr18"]) {
    const body = readFileSync(path.join(ROOT, "app", "mixers", slug, "content.mdx"), "utf8");

    it(`/mixers/${slug} names the cable, the hub for long shows, the iOS and iPadOS version, and the Mac in testing`, () => {
      const needs = section(body, "## What you need", "## Set it up");
      expect(needs).toMatch(/USB-B to USB-C cable/);
      expect(needs).toMatch(/powered USB-C hub/);
      expect(needs).toMatch(/iOS 26/);
      expect(needs).toMatch(/USB-C iPad on iPadOS 26/);
      expect(needs).toMatch(/A Mac version is in testing \(macOS 26\)/);
    });

    it(`/mixers/${slug} gives Pro's price, one time, without making the Trial sound paid`, () => {
      const pricing = section(body, "## Free, Trial and Pro", "## Where to get it");
      expect(pricing).toMatch(/Pro is a one-time <PriceText text=\{`\$\{PRO_PRICE_TEXT\} purchase at its launch price`\} \/>/);
      expect(pricing).toMatch(/launch price/);
      expect(pricing).not.toMatch(/so every USB Channel records/);
      expect(pricing).not.toMatch(/Trial and Pro\]\(\/docs\/pricing\), a one-time/);
    });
  }

  it("the X32 page names the M32 models by their Midas names, and which card each has", () => {
    const x32 = readFileSync(path.join(ROOT, "app", "mixers", "x32", "content.mdx"), "utf8");
    expect(x32).toMatch(/M32, M32R or M32C/);
    expect(x32).toMatch(/M32 LIVE and M32R LIVE/);
    expect(x32).not.toMatch(/M32 \(full size, Compact, Producer or Rack\)/);
  });
});

// #704: the mixer pages are linked from the places a visitor starts, and the X32 page leads on to the docs.
describe("links to the mixer pages", () => {
  const read = (...p: string[]) => readFileSync(path.join(ROOT, ...p), "utf8");

  it("the home hero and FAQ link both mixer pages", () => {
    const home = read("app", "page.tsx");
    for (const href of ["/mixers/xr18", "/mixers/x32"]) {
      expect(home.match(new RegExp(`href="${href}"`, "g"))?.length).toBeGreaterThanOrEqual(2);
    }
  });

  it("the footer has a Supported mixers group with both pages", () => {
    const footer = read("components", "Footer.tsx");
    expect(footer).toMatch(/aria-label="Supported mixers"/);
    expect(footer).toMatch(/href="\/mixers\/xr18"/);
    expect(footer).toMatch(/href="\/mixers\/x32"/);
  });

  it("the X32 page links to the docs", () => {
    expect(x32Page).toMatch(/\]\(\/docs\)/);
  });
});

describe("the mixer pages' questions (#704)", () => {
  const read = (...p: string[]) => readFileSync(path.join(ROOT, ...p), "utf8");

  it.each([
    ["xr18", "XR18_FAQS"],
    ["mr18", "MR18_FAQS"],
    ["x32", "X32_FAQS"],
  ])("/mixers/%s shows the same questions it puts in the FAQPage data", (slug, list) => {
    const page = read("app", "mixers", slug, "page.tsx");
    expect(page).toMatch(new RegExp(`<MixerFaq faqs=\\{${list}\\}`));
    expect(page).toMatch(new RegExp(`faqPageJsonLd\\(${list}\\)`));
  });

  it("the X32 page's answers say App Store and keep Free at all 32 USB Channels", () => {
    const text = X32_FAQS.map((f) => f.a).join(" ");
    expect(text).toMatch(/App Store/);
    expect(text).toMatch(/Free records all 32 USB Channels/);
    expect(text).not.toMatch(/DJM/);
  });
});

// #993: each mixer-specific step cites the maker's own document. A citation must open, so it points where the
// maker's product page links today: mediadl.musictribe.com stopped resolving (checked 2026-11-01).
describe("manual citations on the mixer pages (#993)", () => {
  const X32_QSG = "https://cdn-media.empowertribe.com/71e3777bf74348558318601a54e8d7a3/QSG_BE_0603-ACE_X32_WW.pdf";
  const X_AIR_MANUAL = "https://cdn-media.empowertribe.com/ffe0de45e14541f797928d639a8933b2/M_BE_0605-AAA_X-AIR_EN.pdf";
  // Where Behringer's and Midas's product pages host their manuals, and the product pages themselves.
  const OFFICIAL_HOSTS = ["cdn-media.empowertribe.com", "www.behringer.com", "www.midasconsoles.com"];
  // Count in the steps only: the maker's manuals section (#990) links the same documents again.
  const steps = (page: string) => page.split("## The maker's manuals")[0];
  const count = (page: string, s: string) => steps(page).split(s).length - 1;

  // Review batch 1 (D): the routing steps live in the recording guides; each page keeps one citation and links there.
  it("the X32 page cites the Quick Start Guide that Behringer's X32 page links", () => {
    expect(count(x32Page, `(${X32_QSG})`)).toBe(1);
  });

  it("the XR18 page cites the X AIR manual that Behringer's XR18 page links", () => {
    expect(count(xr18Page, `(${X_AIR_MANUAL}#page=23)`)).toBe(1);
  });

  for (const [name, page] of [["x32", x32Page], ["xr18", xr18Page]] as const) {
    it(`/mixers/${name} links the makers' documents only on their current hosts`, () => {
      const hosts = [...page.matchAll(/\]\((https?:\/\/[^)\s]+)\)/g)]
        .map((m) => new URL(m[1]).host)
        .filter((h) => /musictribe|empowertribe|behringer|midas/i.test(h));
      expect(hosts.length).toBeGreaterThan(0);
      for (const host of hosts) expect(OFFICIAL_HOSTS).toContain(host);
    });
  }
});

// #990: the app links only to /docs; help for one mixer, with the maker's manuals, lives on that mixer's page.
// Each link is the one the maker's own product page gives (checked 2026-11-01: each returned 200).
describe("the maker's manuals on the mixer pages (#990)", () => {
  const manuals = (page: string) => {
    expect(page).toContain("## The maker's manuals");
    expect(page).toContain("## Tell us how it goes");
    return page.slice(page.indexOf("## The maker's manuals"), page.indexOf("## Tell us how it goes"));
  };

  it("the XR18 page links Behringer's X AIR manual and Midas's MR18 manual, with each product page", () => {
    const s = manuals(xr18Page);
    expect(s).toContain("(https://cdn-media.empowertribe.com/ffe0de45e14541f797928d639a8933b2/M_BE_0605-AAA_X-AIR_EN.pdf)");
    expect(s).toContain("(https://www.behringer.com/en/products/0605-AAD)");
    expect(s).toContain("(https://cdn-media.empowertribe.com/f4e89140f9994eed93e4f2a4e086c578/M_MI_0605-AAF_MR18-MR12_EN.pdf)");
    expect(s).toContain("(https://www.midasconsoles.com/en/products/0605-AAF)");
  });

  it("the X32 page links Behringer's X32 guide and Midas's M32 and M32R manuals, with each product page", () => {
    const s = manuals(x32Page);
    // Behringer's X32 page offers a Quick Start Guide, not a full manual; the label must not claim more.
    expect(s).toMatch(/\[Behringer X32 Quick Start Guide\]/);
    expect(s).toContain("(https://cdn-media.empowertribe.com/71e3777bf74348558318601a54e8d7a3/QSG_BE_0603-ACE_X32_WW.pdf)");
    expect(s).toContain("(https://www.behringer.com/en/products/0603-ACE)");
    expect(s).toContain("(https://cdn-media.empowertribe.com/5a30d52258104865a4392b99550ee1f9/M32_M_EN.pdf)");
    expect(s).toContain("(https://www.midasconsoles.com/en/products/0603-ADX)");
    expect(s).toContain("(https://cdn-media.empowertribe.com/ad242ce7708f42028722ed6823d14fda/M32R_M_EN.pdf)");
    expect(s).toContain("(https://www.midasconsoles.com/en/products/0603-AEF)");
  });
});
