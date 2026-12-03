import { readFileSync } from "node:fs";
import path from "node:path";
import { GUIDES_HUB } from "@/lib/mixerGuides";

const ROOT = path.resolve(__dirname, "..");
const conf = readFileSync(path.join(ROOT, "nginx.conf"), "utf8");

// /guides, /mixers, /images and /_next are folders in the export, not pages. nginx used to redirect each to itself
// with a slash, and the trailing-slash rule sent it straight back: a loop (found 2026-12-03). tests/nginx-redirects.sh
// runs the real nginx; this pins the two rules it depends on.
describe("folders that are not pages", () => {
  it("are not tried by the catch-all location, so they are a 404 and never a slash redirect", () => {
    const catchAll = conf.match(/location \/ \{[\s\S]*?\}/)?.[0] ?? "";
    expect(catchAll).toMatch(/try_files \$uri \$uri\.html =404;/);
    expect(catchAll).not.toMatch(/try_files[^;]*\$uri\/[ ;]/);
  });

  // "/" is a folder too, so the catch-all alone would answer 404 for the home page.
  it("leave the home page with a rule of its own, served from index.html", () => {
    expect(conf).toMatch(/location = \/ \{\s*try_files \/index\.html =404;\s*\}/);
  });

  it("send /guides, with or without a slash, to the guides hub", () => {
    expect(GUIDES_HUB).toBe("/guides/record");
    expect(conf).toContain(`location = /guides { return 301 ${GUIDES_HUB}; }`);
    expect(conf).toContain(`location = /guides/ { return 301 ${GUIDES_HUB}; }`);
  });
});
