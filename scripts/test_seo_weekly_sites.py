import unittest

import seo_weekly_sites as ss


class SiteListTests(unittest.TestCase):
    def test_eight_sites_with_their_owners_and_domains(self):
        self.assertEqual({repo: (s["owner"], s["domain"]) for repo, s in ss.SITES.items()}, {
            "ShowRecorder": ("ericdahl-dev", "showrecorder.app"),
            "SoundcheckPlayer": ("ericdahl-dev", "soundcheckplayer.app"),
            "deckbridge": ("ericdahl-dev", "getdeckbridge.app"),
            "glenview-ultimate": ("Skeyelab", "glenview-ultimate.org"),
            "southbend_tech": ("ericdahl-dev", "southbend.tech"),
            "ericdahl-dev-next": ("Skeyelab", "ericdahl.dev"),
            "skeyelab.com_static": ("Skeyelab", "skeyelab.com"),
            "DeluQ": ("ericdahl-dev", "ericdahl-dev.github.io")})

    def test_posthog_projects(self):
        self.assertEqual({repo: s["posthog"] for repo, s in ss.SITES.items()}, {
            "ShowRecorder": "Owned Sites", "SoundcheckPlayer": "Owned Sites", "deckbridge": "Owned Sites",
            "glenview-ultimate": "Owned Sites", "southbend_tech": "southbend.tech",
            "ericdahl-dev-next": "Owned Sites", "skeyelab.com_static": "Owned Sites",
            "DeluQ": None})

    def test_southbend_ericdahl_dev_and_skeyelab_are_private(self):
        self.assertEqual([r for r, s in ss.SITES.items() if s["private"]],
                         ["southbend_tech", "ericdahl-dev-next", "skeyelab.com_static"])

    def test_each_repo_publishes_to_main_but_skeyelab_and_deluq_to_master(self):
        self.assertEqual({repo: ss.base_branch(repo) for repo in ss.SITES},
                         {**{repo: "main" for repo in ss.SITES}, "skeyelab.com_static": "master", "DeluQ": "master"})

    def test_search_console_properties_are_domain_properties_but_skeyelab_and_deluq_url_prefixes(self):
        self.assertEqual({repo: ss.search_property(repo) for repo in ss.SITES}, {
            "ShowRecorder": "sc-domain:showrecorder.app", "SoundcheckPlayer": "sc-domain:soundcheckplayer.app",
            "deckbridge": "sc-domain:getdeckbridge.app", "glenview-ultimate": "sc-domain:glenview-ultimate.org",
            "southbend_tech": "sc-domain:southbend.tech", "ericdahl-dev-next": "sc-domain:ericdahl.dev",
            "skeyelab.com_static": "https://skeyelab.com/",
            "DeluQ": "https://ericdahl-dev.github.io/DeluQ/"})

    def test_the_wrapper_reads_owner_repo_access_and_branch(self):
        import contextlib, io, runpy
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            runpy.run_path(ss.__file__, run_name="__main__")
        lines = out.getvalue().splitlines()
        self.assertIn("ericdahl-dev ShowRecorder public main", lines)
        self.assertIn("Skeyelab skeyelab.com_static private master", lines)
        self.assertIn("ericdahl-dev DeluQ public master", lines)
        self.assertEqual(len(lines), len(ss.SITES))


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
                     "website/.well-known/x.txt", "website/../README.md", "docs/x.md", "CLAUDE.md",
                     "website/fonts/Geist-OFL.txt", "website/assets/x.html", "website/img/x.xml")

    def test_glenview_allows_public_pages_and_their_tests_only(self):
        self.allowed("glenview-ultimate", "app/page.tsx", "app/about/page.tsx", "app/news/[slug]/page.tsx",
                     "app/layout.tsx", "app/sitemap.ts", "app/robots.ts", "__tests__/app/about/page.test.tsx",
                     "__tests__/app/page.test.tsx", "__tests__/app/layout-metadata.test.ts")
        self.refused("glenview-ultimate", "app/api/register/route.ts", "app/schedule.ics/route.ts",
                     "app/(g)/api/register/route.ts", "app/feed/route.ts", "app/register/page.tsx",
                     "components/register/registration-form.tsx", "__tests__/app/register/page.test.tsx",
                     "__tests__/api/register/route.test.ts", "components/home/hero-section.tsx", "lib/directus.ts",
                     "middleware.ts", "next.config.mjs", "package.json", "scripts/smoke-directus.ts",
                     "app/globals.css", "app/.env.local", "directus-schema.json", "app/new-page/page.tsx")

    def test_southbend_allows_marketing_pages_and_structured_data_only(self):
        self.allowed("southbend_tech", "app/page.tsx", "app/layout.tsx", "app/for/hvac/page.tsx", "app/for/page.tsx",
                     "app/for/hvac/page.test.tsx", "app/robots.ts", "app/sitemap.ts",
                     "lib/structured-data.ts", "lib/structured-data.test.ts", "app/for/json-ld-test-helpers.ts")
        self.refused("southbend_tech", "app/cockpit/api/suggest/route.ts", "app/cockpit/page.tsx",
                     "app/audit-chat/Chat.tsx", "app/app/page.tsx", "components/LeadForm.tsx",
                     "components/__tests__/LeadForm.test.tsx", "app/foo/route.ts", "app/(x)/api/leads/route.ts",
                     "app/actions.ts", "app/for/[segment]/page.tsx", "app/for/hvac/route.ts",
                     "components/ForLanding.tsx", "app/globals.css", "app/contact/page.tsx",
                     "app/api/leads/route.ts", "lib/stripe.ts", "lib/leads-db.ts",
                     "middleware.ts", "instrumentation.ts", "sentry.server.config.ts", "next.config.ts",
                     "package.json", "config/x.ts", "public/logo.png")

    def test_ericdahl_dev_allows_its_pages_posts_and_search_files_only(self):
        self.allowed("ericdahl-dev-next", "app/page.tsx", "app/layout.tsx", "app/about/page.tsx",
                     "app/notes/[slug]/page.tsx", "app/showrecorder/page.tsx", "app/sitemap.ts",
                     "app/sitemap.test.ts", "content/posts/omarchy-wled-weekend-build.mdx")
        self.refused("ericdahl-dev-next", "app/globals.css", "app/new-page/page.tsx", "app/api/x/route.ts",
                     "components/Hero.tsx", "lib/posts.ts", "lib/projects.ts", "next.config.mjs",
                     "next.config.test.ts", "package.json", ".github/workflows/ci.yml", ".cursor/mcp.json",
                     "content/posts/../x.mdx", "content/posts/drafts/x.mdx", "public/me.jpg", "middleware.ts",
                     "content/posts/brand-new-post.mdx", "app/privacy/page.tsx", "app/showrecorder/privacy/page.tsx",
                     "app/robots.ts", "public/robots.txt")

    def test_skeyelab_allows_its_indexable_pages_llms_robots_and_sitemap_only(self):
        self.allowed("skeyelab.com_static", "index.html", "archive/index.html", "chicago-dj-equipment-rental/index.html",
                     "chicago-mastering/index.html", "chicago-mobile-recording/index.html",
                     "chicago-studio-recording/index.html", "contact-us/index.html", "format-conversion/index.html",
                     "rental-services/index.html", "who-is-skeyelab-music/index.html",
                     "llms.txt", "robots.txt", "sitemap.xml")
        # A new page, and the noindex archive pages (thin 2013-2014 posts kept out of search).
        self.refused("skeyelab.com_static", "chicago-podcast-recording/index.html", "mastering/index.html",
                     "podcast/eric-dahl-five-alive-mix/index.html", "category/events/radio-shows/index.html",
                     "events/radio-shows/the-kuhls-on-skeyelab-radio-on-050813-8pm/index.html", "pa-rental/index.html",
                     "links/index.html", "chicago-mobile-recording-and-studio-recording-service/index.html")
        self.refused("skeyelab.com_static", "assets/site.css", "assets/analytics.js", "assets/og.png",
                     "assets/index.html", "assets/x/index.html", "404.html", "googlee236977f9e6a5a2b.html", "foo.js",
                     "favicon.svg", "apple-touch-icon.png", "about.html", "chicago-mastering/page.html",
                     "podcast/llms.txt", "podcast/sitemap.xml", ".github/workflows/x.yml", ".do/app.yaml",
                     "CLAUDE.md", "x/../assets/index.html", "Chicago/index.html")

    def test_deluq_allows_its_home_page_only(self):
        self.allowed("DeluQ", "site/index.html")
        self.refused("DeluQ", "site/build.py", "site/build_test.py", "site/page.html", "site/404.html", "site/home.css",
                     "site/site.js", "site/requirements.txt", "site/googlee236977f9e6a5a2b.html", "site/new.html",
                     "site/assets/index.html", "docs/manual.md", "README.md", "CLAUDE.md", "index.html",
                     "deluge/patches/series", "deluge/src/deluge/x.cpp", ".github/workflows/pages.yml",
                     "site/../README.md")


if __name__ == "__main__":
    unittest.main()
