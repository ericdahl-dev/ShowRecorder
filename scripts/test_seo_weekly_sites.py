import unittest

import seo_weekly_sites as ss


class SiteListTests(unittest.TestCase):
    def test_five_sites_with_their_owners_and_domains(self):
        self.assertEqual({repo: (s["owner"], s["domain"]) for repo, s in ss.SITES.items()}, {
            "ShowRecorder": ("ericdahl-dev", "showrecorder.app"),
            "SoundcheckPlayer": ("ericdahl-dev", "soundcheckplayer.app"),
            "deckbridge": ("ericdahl-dev", "getdeckbridge.app"),
            "glenview-ultimate": ("Skeyelab", "glenview-ultimate.org"),
            "southbend_tech": ("ericdahl-dev", "southbend.tech")})

    def test_only_southbend_is_private(self):
        self.assertEqual([r for r, s in ss.SITES.items() if s["private"]], ["southbend_tech"])


class PageTests(unittest.TestCase):
    def allowed(self, repo, *paths):
        self.assertEqual(ss.page_problems(repo, list(paths)), [])

    def refused(self, repo, *paths):
        for path in paths:
            self.assertTrue(ss.page_problems(repo, [path]), f"{repo}: {path}")

    def test_an_empty_change_is_refused(self):
        self.assertTrue(ss.page_problems("deckbridge", []))

    def test_app_sites_allow_website_sources_only(self):
        for repo in ("ShowRecorder", "SoundcheckPlayer"):
            self.allowed(repo, "website/app/mixers/[slug]/page.tsx", "website/lib/llms.ts", "website/tests/x.test.ts",
                         "website/app/llms.txt/route.ts", "website/components/Faq.tsx", "website/app/globals.css")
            self.refused(repo, "App/ShowRecorderApp.swift", ".github/workflows/ci.yml", "scripts/verify.sh",
                         "CLAUDE.md", "website/package.json", "website/next.config.ts", "website/nginx.conf",
                         "website/.npmrc", "website/app/.env", "website/app/../package.json", "website/public/a.png",
                         "website/lib/tsconfig.base.json", "website/lib/x.config.ts")

    def test_deckbridge_allows_pages_text_and_sitemap_only(self):
        self.allowed("deckbridge", "website/index.html", "website/for/lc6000/index.html", "website/llms.txt",
                     "website/index.md", "website/sitemap.xml", "website/robots.txt")
        self.refused("deckbridge", "website/analytics.js", "website/site.css", "website/controllers.json",
                     "website/capture/index.html", "website/capture/prompts.json", "App/Main.swift",
                     "website/.well-known/x.txt", "website/../README.md", "docs/x.md", "CLAUDE.md")

    def test_glenview_allows_page_code_and_tests_not_api_routes(self):
        self.allowed("glenview-ultimate", "app/page.tsx", "app/about/page.tsx", "app/sitemap.ts",
                     "components/Hero.tsx", "__tests__/about.test.tsx")
        self.refused("glenview-ultimate", "app/api/register/route.ts", "lib/directus.ts", "middleware.ts",
                     "next.config.mjs", "package.json", "scripts/smoke-directus.ts", "app/globals.css",
                     "app/.env.local", "directus-schema.json")

    def test_southbend_allows_page_code_and_structured_data_not_api_or_back_office(self):
        self.allowed("southbend_tech", "app/page.tsx", "app/for/[segment]/page.tsx", "app/page.test.tsx",
                     "components/Hero.tsx", "lib/structured-data.ts", "lib/structured-data.test.ts")
        self.refused("southbend_tech", "app/api/leads/route.ts", "lib/stripe.ts", "lib/leads-db.ts",
                     "middleware.ts", "instrumentation.ts", "sentry.server.config.ts", "next.config.ts",
                     "package.json", "config/x.ts", "public/logo.png")


if __name__ == "__main__":
    unittest.main()
