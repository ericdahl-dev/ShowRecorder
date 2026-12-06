import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";

// Lightning iPhones haven't been tested; nothing proves they can't work (Eric, 2026-12-05).
// Pages may say ShowRecorder is built for a USB-C iPhone, but not that one is required.
const pages = ["app/support/page.mdx", "app/docs/troubleshooting/page.mdx"];

describe("Lightning iPhones are untested, not ruled out", () => {
  for (const page of pages) {
    it(`${page} doesn't say a USB-C iPhone is required`, () => {
      const text = readFileSync(page, "utf8");
      expect(text).not.toMatch(/You need a USB-C iPhone/);
      expect(text).not.toMatch(/needs iOS 26 on an iPhone 15 or later/);
      expect(text).toMatch(/Lightning iPhones haven't been tested/);
    });
  }
});
