import { readFileSync } from "node:fs";
import path from "node:path";

// People search "xr18 record to usb stick" and land on the USB cable page (Search Console, 2026-11-14 to 2026-12-11).
// The page answers it from docs/research/mixer-recording/xr18-mr18.md section 3: no Type-A port, only the type-B audio port.
const page = readFileSync(path.resolve(__dirname, "..", "app", "docs", "usb-cable-and-setup", "page.mdx"), "utf8");

describe("the USB cable page's USB stick question", () => {
  it("has a heading that asks it", () => {
    expect(page).toMatch(/^## Can an XR18 or MR18 record to a USB stick\?$/m);
  });

  it("answers in the first sentence: no, and says why", () => {
    const section = page.split(/^## Can an XR18 or MR18 record to a USB stick\?$/m)[1] ?? "";
    const first = section.trim().split("\n")[0];
    expect(first).toMatch(/^No\./);
    expect(first).toMatch(/Type-A/);
    expect(first).toMatch(/type-B/);
  });

  it("points to the ways that do record without a laptop", () => {
    expect(page).toContain("(/guides/record-gig-without-laptop)");
  });

  it("answers for both mixers, not the XR18 alone", () => {
    expect(page).toMatch(/No\. Neither the XR18 nor the MR18 has a USB Type-A port/);
  });
});

describe("the USB cable page's search snippet", () => {
  // Position 7.5 with a 1.1% click rate (Search Console, 2026-11-14 to 2026-12-11): seen, not chosen.
  // The title and description lead with the XR18 USB answer the named queries ask for.
  it("titles the page for the XR18 USB setup and stick searches", () => {
    expect(page).toContain('title: "XR18 USB setup: cable, hub, and recording to a USB stick - ShowRecorder"');
  });

  it("describes the cable, the hub, the channel check and the stick answer", () => {
    expect(page).toMatch(/description: "Connect an XR18 or MR18 over USB/);
    expect(page).toMatch(/18-channel check/);
    expect(page).toMatch(/can't record to a USB stick\."/);
  });
});

describe("the USB cable page's sample-rate question", () => {
  it("has a heading that asks it", () => {
    expect(page).toMatch(/^## Can an XR18 or MR18 record at 96 kHz\?$/m);
  });

  it("answers: 44.1 or 48 kHz, set on the mixer", () => {
    const section = page.split(/^## Can an XR18 or MR18 record at 96 kHz\?$/m)[1] ?? "";
    const first = section.trim().split("\n")[0];
    expect(first).toMatch(/^No\. The XR18 and MR18 send USB audio at 44\.1 or 48 kHz/);
    expect(section).toMatch(/Setup > Audio\/MIDI/);
    expect(section).toMatch(/96 kHz in ShowRecorder Pro applies to mixers that send 96 kHz/);
  });
});
