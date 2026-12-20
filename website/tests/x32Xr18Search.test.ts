import { readFileSync } from "node:fs";
import path from "node:path";
import { llmsTxt } from "@/lib/llms";
import { PAGES } from "@/lib/metadata";
import { XR18_GUIDE_FAQS, guideBySlug, headlineOf } from "@/lib/mixerGuides";

// The X32 and XR18 pages for search (audit 2026-12-12, items 2 and 3): the product pages take the app queries
// ("xr18 iphone", "x32 app") and the guides take the how-to queries ("x32 multitrack recording"), so each page's
// title says what it is and the product page links its guide with words people search.

const ROOT = path.resolve(__dirname, "..");
const read = (...p: string[]) => readFileSync(path.join(ROOT, ...p), "utf8");

describe("the X32 guide names every X32 model with the card slot", () => {
  const guide = guideBySlug("x32")!;
  const mdx = read("app", "guides", "record", "x32", "content.mdx");

  // docs/research/mixer-recording/x32.md: the facts apply to "every X32 model with the expansion card slot (X32,
  // Compact, Producer, Rack, Core)". The Core is named in the guide's "Which mixers this covers" line.
  it("says X32, X32 Compact, Producer or Rack in its H1, headline and description", () => {
    expect(headlineOf(guide)).toBe("How to multitrack record a Behringer X32, X32 Compact, Producer or Rack");
    expect(mdx).toContain(`\n# ${headlineOf(guide)}\n`);
    expect(llmsTxt()).toContain(`[${headlineOf(guide)}](`);
    for (const model of ["X32", "Compact", "Producer", "Rack"]) expect(guide.description).toContain(model);
    expect(guide.description.length).toBeLessThanOrEqual(155);
    expect(mdx).toMatch(/Which mixers this covers\.\*\* Every X32 with the expansion card slot: the full-size X32, Compact, Producer, Rack and Core\./);
  });

  // Eric, 2026-12-12: "iPhone not tested yet" stays on the page but not in a title or description.
  it("keeps 'not tested yet' for the iPhone on the page, not in the description", () => {
    expect(guide.description).not.toMatch(/not tested/i);
    expect(mdx).toMatch(/An iPhone or iPad is not tested yet/);
  });
});

describe("the X32 and XR18 product pages", () => {
  it("are titled as apps, leaving 'multitrack recording' to the guides", () => {
    expect(PAGES.mixersX32.title).toBe("X32 and M32 app for iPhone and iPad: record 32 channels");
    expect(PAGES.mixersXR18.title).toBe("XR18 app for iPhone and iPad: record all 18 channels");
    for (const t of [PAGES.mixersX32.title, PAGES.mixersXR18.title]) expect(t.length).toBeLessThanOrEqual(60);
  });

  it("the X32 page says run on real desks in the description", () => {
    expect(PAGES.mixersX32.description).toMatch(/run on real desks/);
  });

  it("link their guides where they explain what USB records", () => {
    const x32 = read("app", "mixers", "x32", "content.mdx");
    const xr18 = read("app", "mixers", "xr18", "content.mdx");
    const usbSection = (mdx: string) => mdx.slice(mdx.indexOf("## Choose what USB records"), mdx.indexOf("## Free, Trial and Pro"));
    expect(usbSection(x32)).toContain("[how to route an X32 to USB](/guides/record/x32#x32-usb-routing)");
    expect(usbSection(x32)).toContain("[Midas M32 USB settings](/guides/record/m32");
    expect(usbSection(xr18)).toContain("[XR18 USB routing and settings](/guides/record/xr18#xr18-usb-routing)");
  });
});

describe("the XR18 guide answers the USB stick question", () => {
  // docs/research/mixer-recording/xr18-mr18.md §3: no USB Type-A recorder port; the spec lists only one USB Type B.
  it("says the XR18 and MR18 can't record to a USB stick, and why", () => {
    const faq = XR18_GUIDE_FAQS.find((f) => f.q === "Can the XR18 record to a USB stick?");
    expect(faq).toBeDefined();
    expect(faq!.a).toMatch(/^No\./);
    expect(faq!.a).toMatch(/Type-A/);
    expect(faq!.a).toMatch(/Type-B/);
    expect(faq!.a).toMatch(/MR18/);
    expect(faq!.a).toMatch(/XR12 and XR16/);
  });
});
