import { readFileSync, readdirSync } from "node:fs";
import path from "node:path";

// The site script (public/assets/system.js, "guards") outlines any visible text that looks like a leftover
// placeholder in a red dashed box and sets <html data-placeholders>. A bracketed knob name like "[STEREO LEVEL]"
// trips it just like "[Your name]" does. This reads the script's own PLACEHOLDER regex and runs it over the words
// of every MDX page, so a page that would draw the box fails here, not on the live site.

const ROOT = path.resolve(__dirname, "..");
const script = readFileSync(path.join(ROOT, "public", "assets", "system.js"), "utf8");
const source = script.match(/^const PLACEHOLDER = \/(.+)\/([a-z]*);$/m);
if (!source) throw new Error("PLACEHOLDER regex not found in system.js");
const PLACEHOLDER = new RegExp(source[1], source[2]);

function mdxFiles(dir: string): string[] {
  return readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) return mdxFiles(p);
    return e.name.endsWith(".mdx") ? [p] : [];
  });
}

// The words a reader sees: no imports, exports, JSX tags or expressions, and a link shows its label, not its target.
function visibleLines(mdx: string): string[] {
  return mdx
    .replace(/^(import|export)[^\n]*(\n(?!\n)[^\n]*)*/gm, "")
    .replace(/<[^>]+>/g, " ")
    .replace(/\{[^}]*\}/g, " ")
    .replace(/\[([^\]\n]*)\]\([^)\n]*\)/g, "$1")
    .split("\n");
}

describe("visible text and the site's placeholder guard", () => {
  it("finds no text the guard would outline in a red box", () => {
    const hits: string[] = [];
    for (const file of mdxFiles(path.join(ROOT, "app"))) {
      visibleLines(readFileSync(file, "utf8")).forEach((line, i) => {
        const m = line.match(PLACEHOLDER);
        if (m) hits.push(`${path.relative(ROOT, file)}: "${m[0]}" in "${line.trim().slice(0, 80)}"`);
      });
    }
    expect(hits).toEqual([]);
  });

  it("reads the guard's regex and catches a bracketed name", () => {
    expect(PLACEHOLDER.test("Turn the [STEREO LEVEL] knob")).toBe(true);
    expect(PLACEHOLDER.test("Turn the STEREO LEVEL knob")).toBe(false);
  });
});
