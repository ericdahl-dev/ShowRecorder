"""The sites the weekly search job works on (scripts/hermes/README.md, "Weekly search job"), one per repo: its GitHub
owner, its domain (a Search Console domain property and its PostHog host) and the page sources the publisher lets a
branch change. Everything else in a repo (dependencies, build and server settings, API routes, scripts, assets) is
refused, as are dotfiles, *.config.* files and nested package.json / tsconfig*.json anywhere.

    python3 scripts/seo_weekly_sites.py    prints "owner repo private" per site, for the shell wrapper
"""
import re

# A path below a folder: names may hold Next.js route characters ([slug], (group), @slot).
_BELOW = r"([\w@\[\]().-]+/)*[\w@\[\]().-]+"

SITES = {
    "ShowRecorder": {"owner": "ericdahl-dev", "domain": "showrecorder.app", "private": False,
                     "pages": rf"website/(app|components|lib|tests)/{_BELOW}\.(tsx?|mdx?|css|json)"},
    "SoundcheckPlayer": {"owner": "ericdahl-dev", "domain": "soundcheckplayer.app", "private": False,
                         "pages": rf"website/(app|components|lib|tests)/{_BELOW}\.(tsx?|mdx?|css|json)"},
    # A static site: pages, llms.txt, the sitemap. Not its scripts, styles, data or the capture tool.
    "deckbridge": {"owner": "ericdahl-dev", "domain": "getdeckbridge.app", "private": False,
                   "pages": rf"website/(?!capture/){_BELOW}\.(html|md|txt|xml)"},
    # Next.js at the root, content mostly from Directus: page code and tests, never the API routes.
    "glenview-ultimate": {"owner": "Skeyelab", "domain": "glenview-ultimate.org", "private": False,
                          "pages": rf"(app/(?!api/)|components/|__tests__/){_BELOW}\.(tsx?|mdx?)"},
    # Next.js at the root: page code and the structured data helper, never the API routes, leads, payments or chat.
    "southbend_tech": {"owner": "ericdahl-dev", "domain": "southbend.tech", "private": True,
                       "pages": rf"(app/(?!api/)|components/){_BELOW}\.(tsx?|mdx?|css)"
                                r"|lib/structured-data(\.test)?\.ts"},
}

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
        print(site["owner"], repo, "private" if site["private"] else "public")
