"""The weekly search job's data step (scripts/hermes/README.md, "Weekly search job"): pulls Google Search Console
tables for showrecorder.app and soundcheckplayer.app into one JSON file, so the agent that reads them starts from the
same numbers every week. Read only: the service account in GSC_SERVICE_ACCOUNT_JSON (Doppler) has the readonly scope.

    doppler run -p ericdahl-dev -c prd -- python3 scripts/seo_weekly_data.py OUT.json

Tables per site: pages, queries and query+page for the last 28 days (ending 3 days ago, as Search Console runs about
2 days behind), pages and queries for the 28 days before, and clicks per page per day for 90 days, which is what a
before-and-after read of a changed page needs. A site Google refuses gets {"error": ...}. Never prints a secret.
"""
import datetime
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

from numbers_report import gsc_token

SITES = ("showrecorder.app", "soundcheckplayer.app")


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
    return ("https://www.googleapis.com/webmasters/v3/sites/" + urllib.parse.quote(f"sc-domain:{site}", safe="")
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


def main(path):
    token = gsc_token(json.loads(os.environ["GSC_SERVICE_ACCOUNT_JSON"]))
    data = pull(datetime.date.today(), token)
    with open(path, "w") as f:
        json.dump(data, f, indent=1)
    for site, tables in data["sites"].items():
        print(site, tables.get("error") or {name: len(t["rows"]) for name, t in tables.items()})


if __name__ == "__main__":
    main(sys.argv[1])
