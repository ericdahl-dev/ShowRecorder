// Writes public/site.css from app/globals.css and app/home.css (comments and runs of white space dropped), for the
// root layout to link after the kit's stylesheets. An `import "./globals.css"` would put the site's CSS in Next's
// stylesheet group, which always comes before the kit's links, so the kit would win every tie. Run before
// `next build` and `next dev` (package.json); the file is built, not committed.
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const css = ["globals.css", "home.css"]
  .map((file) => readFileSync(path.join(root, "app", file), "utf8"))
  .join("\n")
  .replace(/\/\*[\s\S]*?\*\//g, "")
  .replace(/\s+/g, " ")
  .replace(/ ?([{};,>]) ?/g, "$1")
  .trim();
writeFileSync(path.join(root, "public", "site.css"), `${css}\n`);
console.log(`site.css: ${css.length} bytes, ${createHash("sha256").update(css).digest("hex").slice(0, 10)}`);
