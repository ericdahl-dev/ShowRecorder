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
});
