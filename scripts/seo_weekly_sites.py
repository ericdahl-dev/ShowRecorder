"""The sites the weekly search job works on (scripts/hermes/README.md, "Weekly search job"), one per repo: its GitHub
owner, its domain (its host in analytics, and a Search Console domain property unless `search_console` names another
property), the PostHog project it reports to (southbend.tech has its own, DeluQ none, the rest Owned Sites), its default branch
(`branch`, when it isn't main) and the page sources the publisher lets a branch change. Everything else in a repo (dependencies, build and server settings, API and route handlers, forms,
scripts, assets) is refused, as are dotfiles, *.config.* files and nested package.json / tsconfig*.json anywhere. The
sites with forms, back-office code or a client's content list their pages one by one, so a new route or a form edit
can't pass.

    python3 scripts/seo_weekly_sites.py    prints "owner repo public|private branch" per site, for the shell wrapper
"""
import re

# A path below a folder: names may hold Next.js route characters ([slug], (group), @slot).
_BELOW = r"([\w@\[\]().-]+/)*[\w@\[\]().-]+"

SITES = {
    "ShowRecorder": {"owner": "ericdahl-dev", "domain": "showrecorder.app", "private": False, "posthog": "Owned Sites",
                     "pages": rf"website/(app|components|lib|tests)/{_BELOW}\.(tsx?|mdx?|css|json)"},
    "SoundcheckPlayer": {"owner": "ericdahl-dev", "domain": "soundcheckplayer.app", "private": False, "posthog": "Owned Sites",
                         "pages": rf"website/(app|components|lib|tests)/{_BELOW}\.(tsx?|mdx?|css|json)"},
    # A static site: pages, llms.txt, the sitemap. Not its scripts, styles, data, assets or the capture tool.
    "deckbridge": {"owner": "ericdahl-dev", "domain": "getdeckbridge.app", "private": False, "posthog": "Owned Sites",
                   "pages": rf"website/(?!capture/|assets/|img/|fonts/){_BELOW}\.(html|md|txt|xml)"},
    # A client's club site, content in Directus. Only the public pages' code (for metadata and structured data), the
    # layout, robots and sitemap, and their tests: never the registration form (children's details), routes or API.
    "glenview-ultimate": {"owner": "Skeyelab", "domain": "glenview-ultimate.org", "private": False,
                          "posthog": "Owned Sites",
                          "pages": r"app/((about|news|news/\[slug\]|schedule|shop|team-photos|what-is-ultimate)/)?page\.tsx"
                                   r"|app/layout\.tsx|app/(robots|sitemap)\.ts"
                                   r"|__tests__/app/((about|news|news/\[slug\]|schedule|shop|team-photos|what-is-ultimate)/)?"
                                   r"page\.test\.tsx|__tests__/app/(layout-metadata|robots|sitemap)\.test\.ts"},
    # Only the public marketing pages and the structured data helper, with their tests: never the API or route
    # handlers, the lead form (or the contact page that holds it), the paid chat, the cockpit or the signed-in app.
    "southbend_tech": {"owner": "ericdahl-dev", "domain": "southbend.tech", "private": True, "posthog": "southbend.tech",
                       "pages": r"app/(page|layout)(\.test)?\.tsx|app/(robots|sitemap)\.ts"
                                r"|app/(for|privacy|terms)/([a-z0-9-]+/)?page(\.test)?\.tsx"
                                r"|app/for/json-ld-test-helpers\.ts|lib/structured-data(\.test)?\.ts"},
    # Eric's own site: its public pages, the layout, the sitemap and his existing posts, named one by one so a new
    # post (a new page in his voice) can't pass. Not its privacy pages (the App Store links one), components,
    # styles, data helpers or settings; robots.txt is a static file in public/.
    "ericdahl-dev-next": {"owner": "Skeyelab", "domain": "ericdahl.dev", "private": True, "posthog": "Owned Sites",
                          "pages": r"app/((about|beyond-code|notes|notes/\[slug\]|projects|showrecorder)/)?page\.tsx"
                                   r"|app/layout\.tsx|app/sitemap(\.test)?\.ts"
                                   r"|content/posts/(live-spend-technical-architecture|omarchy-wled-weekend-build)\.mdx"},
    # Skeyelab Music's static site, served from the repo root: its indexable pages (the ones in sitemap.xml), named one
    # by one so a new page can't pass, plus llms.txt, robots.txt and the sitemap. Not the noindex archive posts, assets/
    # (styles, analytics, images), the 404 page or Google's verification file (deleting it would unverify the site).
    # Its default branch is master, and its Search Console property is a URL prefix, not a domain.
    "skeyelab.com_static": {"owner": "Skeyelab", "domain": "skeyelab.com", "private": True, "posthog": "Owned Sites",
                            "branch": "master", "search_console": "https://skeyelab.com/",
                            "pages": r"((archive|chicago-dj-equipment-rental|chicago-mastering|chicago-mobile-recording"
                                     r"|chicago-studio-recording|contact-us|format-conversion|rental-services"
                                     r"|who-is-skeyelab-music)/)?index\.html|llms\.txt|robots\.txt|sitemap\.xml"},
    # DeluQ's GitHub Pages site: its home page only. The manual and developer pages, llms.txt and the sitemap are built
    # by site/build.py from docs/manual.md (Eric's manual) and the README, which this job leaves alone. No analytics.
    # Its default branch is master, and its Search Console property is a URL prefix.
    "DeluQ": {"owner": "ericdahl-dev", "domain": "ericdahl-dev.github.io", "private": False, "posthog": None,
              "branch": "master", "search_console": "https://ericdahl-dev.github.io/DeluQ/",
              "pages": r"site/index\.html"},
}

def base_branch(repo):
    """The branch the job reads a repo from and opens its PRs against."""
    return SITES[repo].get("branch", "main")


def search_property(repo):
    """The repo's Search Console property: its domain property unless the site names another."""
    return SITES[repo].get("search_console", f"sc-domain:{SITES[repo]['domain']}")


REFUSED_NAME = re.compile(r"(^|/)\.|\.config\.|(^|/)(package\.json|tsconfig[^/]*\.json)$")


def page_problems(repo, paths):
    """Paths a branch in `repo` may not change, each with why."""
    if not paths:
        return ["the branch changes nothing"]
    allowed = re.compile(SITES[repo]["pages"])
    return [f"{path} is not a page source {repo} lets this job change" for path in paths
            if not allowed.fullmatch(path) or REFUSED_NAME.search(path) or "/../" in f"/{path}"]


if __name__ == "__main__":
    for repo, site in SITES.items():
        print(site["owner"], repo, "private" if site["private"] else "public", base_branch(repo))
