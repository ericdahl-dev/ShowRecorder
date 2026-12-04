import { defineConfig, globalIgnores } from "eslint/config";
import nextVitals from "eslint-config-next/core-web-vitals";
import nextTs from "eslint-config-next/typescript";

const eslintConfig = defineConfig([
  ...nextVitals,
  ...nextTs,
  {
    // Internal links are plain <a> on purpose: every click is a full page load, so the inline
    // script in lib/theme.ts marks the current link on every page, and nothing is prefetched.
    rules: { "@next/next/no-html-link-for-pages": "off" },
  },
  // Override default ignores of eslint-config-next.
  globalIgnores([
    // Default ignores of eslint-config-next:
    ".next/**",
    "out/**",
    "build/**",
    "next-env.d.ts",
    // The taste kit, copied unchanged from the design-taste-frontend skill (public/assets).
    "public/assets/**",
    // The design checker's scratch folder (gitignored).
    ".taste-skill/chrome-*/**",
    ".taste-skill/gate*/**",
  ]),
]);

export default eslintConfig;
