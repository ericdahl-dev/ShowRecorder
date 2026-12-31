"""The weekly search job's data step (scripts/hermes/README.md, "Weekly search job"): pulls Google Search Console
tables for the eight sites in seo_weekly_sites.py into one JSON file, so the agent that reads them starts from the
same numbers every week. Read only: the service account in GSC_SERVICE_ACCOUNT_JSON (Doppler) has the readonly scope.

    doppler run -p ericdahl-dev -c prd -- python3 scripts/seo_weekly_data.py OUT.json

Tables per site: pages, queries and query+page for the last 28 days (ending 3 days ago, as Search Console runs about
2 days behind), pages and queries for the 28 days before, and clicks per page per day for 90 days, which is what a
before-and-after read of a changed page needs. A site Google refuses gets {"error": ...}. Never prints a secret.

For answer engines (AEO), `ai_referrals` holds visits from ChatGPT, Gemini, Perplexity, Claude, Copilot and others, from
each site's PostHog project (DeluQ has none) (seo_weekly_sites.py; read only, POSTHOG_PERSONAL_API_KEY): per page and engine for the last 28 days and the 28 before
(ending yesterday, as PostHog is live), and per day for 90 days. A visit is a visitor on a day from one referrer, so
someone arriving twice from one engine by two routes counts twice (small). `capped` means PostHog cut rows off.
"""
import datetime
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

from numbers_report import gsc_token
import weekly_numbers as wn

from seo_weekly_sites import SITES as REPO_SITES, search_property

SITES = tuple(site["domain"] for site in REPO_SITES.values())
PROPERTIES = {site["domain"]: search_property(repo) for repo, site in REPO_SITES.items()}


def pull_plan(today):
    """[(table name, searchAnalytics request body)] for the week of `today`."""
    end = today - datetime.timedelta(days=3)
    start = end - datetime.timedelta(days=27)
    before_end = start - datetime.timedelta(days=1)
    before_start = before_end - datetime.timedelta(days=27)
    daily_start = end - datetime.timedelta(days=89)

    def body(first, last, dimensions, limit):
        return {"startDate": first.isoformat(), "endDate": last.isoformat(), "dimensions": dimensions,
                "rowLimit": limit}

    return [
        ("pages", body(start, end, ["page"], 1000)),
        ("queries", body(start, end, ["query"], 5000)),
        ("query_pages", body(start, end, ["query", "page"], 5000)),
        ("pages_before", body(before_start, before_end, ["page"], 1000)),
        ("queries_before", body(before_start, before_end, ["query"], 5000)),
        ("daily_pages", body(daily_start, end, ["date", "page"], 25000)),
    ]


def query_url(site):
    """The searchAnalytics URL for a site's domain, through its property (sc-domain:, or a URL prefix)."""
    return ("https://www.googleapis.com/webmasters/v3/sites/" + urllib.parse.quote(PROPERTIES[site], safe="")
            + "/searchAnalytics/query")


def rows(response, dimensions):
    """A searchAnalytics response's rows, each a dict with its keys named by dimension."""
    return [{**dict(zip(dimensions, r["keys"])), "clicks": r["clicks"], "impressions": r["impressions"],
             "ctr": r["ctr"], "position": r["position"]} for r in response.get("rows", [])]


def table(response, request_body):
    """One table: the request, its rows, and whether it hit rowLimit (so more rows exist than it holds)."""
    found = rows(response, request_body["dimensions"])
    return {"request": request_body, "rows": found, "capped": len(found) >= request_body["rowLimit"]}


def pull(today, token):
    out = {"pulled_on": today.isoformat(), "sites": {}}
    for site in SITES:
        tables = {}
        try:
            for name, request_body in pull_plan(today):
                request = urllib.request.Request(query_url(site), data=json.dumps(request_body).encode(),
                                                 method="POST", headers={"Authorization": f"Bearer {token}",
                                                                         "Content-Type": "application/json"})
                with urllib.request.urlopen(request, timeout=120) as r:
                    tables[name] = table(json.load(r), request_body)
        except urllib.error.HTTPError as e:
            tables = {"error": f"HTTP {e.code}"}
        except (urllib.error.URLError, TimeoutError, ValueError) as e:  # network down, slow, or not JSON
            tables = {"error": type(e).__name__}
        out["sites"][site] = tables
    return out


# (engine, referring domains, utm_source values). ChatGPT tags its links utm_source=chatgpt.com.
AI_ENGINES = (
    ("ChatGPT", ("chatgpt.com", "chat.openai.com"), ("chatgpt.com", "chatgpt", "openai")),
    ("Gemini", ("gemini.google.com", "bard.google.com"), ("gemini",)),
    ("Perplexity", ("perplexity.ai",), ("perplexity", "perplexity.ai")),
    ("Claude", ("claude.ai",), ("claude", "claude.ai")),
    ("Copilot", ("copilot.microsoft.com", "edgeservices.bing.com", "copilot.cloud.microsoft"), ("copilot",)),
    ("DeepSeek", ("chat.deepseek.com",), ("deepseek",)),
    ("Grok", ("grok.com",), ("grok",)),
    ("Meta AI", ("meta.ai",), ()),
)


AI_ROW_LIMIT = 50000


def ai_engine(referring_domain, utm_source):
    """The answer engine a visit came from, or None."""
    ref = (referring_domain or "").lower()
    utm = (utm_source or "").lower()
    for engine, domains, tags in AI_ENGINES:
        if utm in tags or any(ref == d or ref.endswith("." + d) for d in domains):
            return engine
    return None


def ai_windows(today):
    end = today - datetime.timedelta(days=1)
    start = end - datetime.timedelta(days=27)
    before_end = start - datetime.timedelta(days=1)
    return end, start, before_end, before_end - datetime.timedelta(days=27), end - datetime.timedelta(days=89)


def ai_tables(rows, today):
    """rows: [day, host, pathname, referring domain, utm_source, visitors] from PostHog. Keeps AI engines only."""
    end, start, before_end, before_start, daily_start = ai_windows(today)
    pages, before, daily = {}, {}, []
    for day, site, page, ref, utm, visitors in rows:
        engine = ai_engine(ref, utm)
        date = datetime.date.fromisoformat(day)
        if engine is None or not daily_start <= date <= end:
            continue
        site = site.removeprefix("www.")
        daily.append({"date": day, "site": site, "page": page, "engine": engine, "visits": visitors})
        key = (site, page, engine)
        if start <= date:
            pages[key] = pages.get(key, 0) + visitors
        elif before_start <= date <= before_end:
            before[key] = before.get(key, 0) + visitors

    def listed(counts):
        return [{"site": s, "page": p, "engine": e, "visits": n}
                for (s, p, e), n in sorted(counts.items(), key=lambda kv: (-kv[1], kv[0]))]
    return {"window": {"start": start.isoformat(), "end": end.isoformat(), "before_start": before_start.isoformat(),
                       "before_end": before_end.isoformat()},
            "pages": listed(pages), "pages_before": listed(before), "daily": daily}


def posthog_query(project_name, sql):
    """A HogQL query in the PostHog project named `project_name` (weekly_numbers.posthog reads only Owned Sites)."""
    headers = {"Authorization": "Bearer " + os.environ["POSTHOG_PERSONAL_API_KEY"]}
    projects = wn.http_json(f"{wn.POSTHOG}/api/projects/", headers=headers)["results"]
    project = next(p["id"] for p in projects if p["name"] == project_name)
    return wn.http_json(f"{wn.POSTHOG}/api/projects/{project}/query/",
                        {"query": {"kind": "HogQLQuery", "query": sql}}, headers)["results"]


def pull_ai(today):
    rows, capped, errors = [], False, {}
    projects = {}
    for site in REPO_SITES.values():
        if site["posthog"]:
            projects.setdefault(site["posthog"], []).append(site["domain"])
    for project, domains in projects.items():
        try:
            got = posthog_query(project, ai_sql(today, domains))
        except Exception as e:  # one project failing keeps the other's numbers; only the error's type is kept
            errors[project] = type(e).__name__
            continue
        rows += got
        # Only AI rows come back, so a full page means PostHog cut some off: the counts are then too low.
        capped = capped or len(got) >= AI_ROW_LIMIT
    if errors and len(errors) == len(projects):
        raise RuntimeError("no PostHog project could be read: " + ", ".join(sorted(set(errors.values()))))
    return {**ai_tables(rows, today), "capped": capped, "errors": errors}


def ai_sql(today, sites):
    """HogQL for AI-engine visits to `sites` (domains, with their www hosts) over the 90 days ending yesterday."""
    end, _, _, _, daily_start = ai_windows(today)
    day = f"toDate(toTimeZone(timestamp, '{wn.TIME_ZONE}'))"
    hosts = ", ".join(f"'{host}'" for site in sites for host in (site, f"www.{site}"))
    ref = "lower(coalesce(properties.$referring_domain, ''))"
    engine_refs = " OR ".join(f"{ref} = '{d}' OR endsWith({ref}, '.{d}')" for _, ds, _ in AI_ENGINES for d in ds)
    tags = ", ".join(f"'{t}'" for _, _, ts in AI_ENGINES for t in ts)
    return (f"SELECT toString({day}) d, properties.$host h, properties.$pathname p, "
            f"properties.$referring_domain r, coalesce(properties.utm_source, '') u, "
            f"count(DISTINCT person_id) FROM events WHERE event = '$pageview' AND properties.$host IN ({hosts}) "
            f"AND {day} >= toDate('{daily_start}') AND {day} <= toDate('{end}') "
            f"AND ({engine_refs} OR lower(coalesce(properties.utm_source, '')) IN ({tags})) "
            f"GROUP BY d, h, p, r, u LIMIT {AI_ROW_LIMIT}")


def main(path):
    token = gsc_token(json.loads(os.environ["GSC_SERVICE_ACCOUNT_JSON"]))
    data = pull(datetime.date.today(), token)
    try:
        data["ai_referrals"] = pull_ai(datetime.date.today())
    except Exception as e:  # PostHog down or the key missing: the search tables still go to the agent
        data["ai_referrals"] = {"error": type(e).__name__}
    with open(path, "w") as f:
        json.dump(data, f, indent=1)
    for site, tables in data["sites"].items():
        print(site, tables.get("error") or {name: len(t["rows"]) for name, t in tables.items()})
    ai = data["ai_referrals"]
    print("ai_referrals", ai.get("error") or {name: len(ai[name]) for name in ("pages", "pages_before", "daily")})


if __name__ == "__main__":
    main(sys.argv[1])
