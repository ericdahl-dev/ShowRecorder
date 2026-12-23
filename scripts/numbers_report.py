#!/usr/bin/env python3
"""The ShowRecorder numbers report: two weeks of the site, Facebook ads, App Store sales, TestFlight, app usage,
errors, support and engineering on one HTML page, and the site and App Store for every week since launch.
SoundcheckPlayer, the sister app on TestFlight only, has its site (soundcheckplayer.app) and TestFlight beta as their
own sections, its Chatwoot inboxes in Support, and its repository and ShowKit's in Engineering. Google Search shows
both sites' Search Console clicks, impressions and top queries (GSC_SERVICE_ACCOUNT_JSON, a read-only service account).
"Where downloads came from" shows first-time downloads per Source Type from Apple's App Downloads Detailed analytics
report (asc_campaigns.py; numbers.json "download_sources": [{"date", "source", "first"}]).

  doppler run -p ericdahl-dev -c prd -- python3 scripts/numbers_report.py collect   # writes numbers.json
  python3 scripts/numbers_report.py render                                          # writes showrecorder-numbers.html
                                                                                    # and showrecorder-numbers.json

Both work in one folder outside the repo, NUMBERS_DIR (default ~/.cache/showrecorder-numbers), because the data
holds testers' feedback. `collect` reads PostHog, App Store Connect, Search Console, Chatwoot and GitHub (`gh`; all read only) with the same queries and helpers as
weekly_numbers.py, so the page, the weekly table and the daily email agree. It also rewrites glitchtip.json from
GlitchTip's API (GLITCHTIP_API_TOKEN, read only), keeping each issue's hand-written note, and ads.json from Meta's Marketing API (META_ADS_TOKEN_READ, ads_read
scope, GET only): the current campaign's ads, as below. A missing token or an error keeps the old file. The files in the
folder (apple_ads.json and notes.json are written by hand before `render`, since no script can reach them):
  ads.json        Facebook ads, written by `collect`: {"read_at", "range", "start", "budget", "ads": [{"name", "tag", "spent",
                  "impressions", "reach", "clicks", "ends"}], "notices": [...]}
  glitchtip.json  {"read_at", "app": [{"title", "count"}], "web": [{"title", "count", "note"}]}
  apple_ads.json  Apple Ads (dashboard now, its API later): {"read_at", "range", "start", "credit", "campaigns":
                  [{"name", "status", "daily_budget", "spent", "impressions", "taps", "installs"}],
                  "keywords": [{"text", "spent", "taps", "installs"}]}
  sales/          Apple's daily sales reports, written by `collect`, each fetched once (sales_reports).
  notes.json      {"needs_you": [{"tag", "level", "text"}], "feedback_notes": {"<feedback date>": "..."},
                  "sections": [{"title", "src", "points": [...]}], "price_check": {"label", "needs"}}
A missing file leaves its part out. MINE (comma-separated) is Eric's TestFlight addresses: his own feedback is
counted, not listed. Environment for `collect` as in weekly_numbers.py. Never prints a secret.
"""
import collections, datetime, html, json, os, sys

sys.dont_write_bytecode = True  # scripts/__pycache__ is tracked
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import weekly_numbers as wn

DAYS = 14
TIME_ZONE = "America/New_York"
DIR = os.environ.get("NUMBERS_DIR") or os.path.expanduser("~/.cache/showrecorder-numbers")
USAGE_NAMES = {
    "app_opened": "Opened the app", "show_created": "Created a Show", "take_started": "Started a Take",
    "take_stopped": "Stopped a Take", "mixer_link_connected": "Connected Mixer Link", "drive_connected": "Connected a Drive",
    "trial_started": "Started a trial", "show_deleted": "Deleted a Show",
}


# ---- Collect: turning query rows into the report's numbers. No network above the marker further down.

def site_days(rows, days, site=wn.SITE):
    """[{day, visitors, facebook}] for each day, from (day, visitor, utm_source, utm_campaign, referring domain)
    rows, one per visitor and day. Facebook means a tagged facebook link or a Facebook referrer (wn.source_of).
    `site` is the site's own host, whose referrer counts as Direct."""
    by_day = collections.defaultdict(dict)
    for day, visitor, utm, _campaign, ref in rows:
        by_day[day].setdefault(visitor, wn.source_of(utm, ref, site))
    return [{"day": d.isoformat(), "visitors": len(by_day[d]),
             "facebook": sum(1 for s in by_day[d].values() if s == "Facebook")} for d in days]


def site_sources(rows, window, site=wn.SITE):
    """[{source, campaign, visitors}], most first: each visitor counted once, by their first row in the window."""
    first = {}
    for day, visitor, utm, campaign, ref in sorted(rows, key=lambda row: row[0]):
        if wn.in_window(day, window) and visitor not in first:
            source = wn.source_of(utm, ref, site)
            first[visitor] = (source, (campaign or "").strip() if source == "Facebook" else "")
    counts = collections.Counter(first.values())
    return [{"source": s, "campaign": c, "visitors": n}
            for (s, c), n in sorted(counts.items(), key=lambda item: (-item[1], item[0]))]


def campaign_visitors(rows, window, campaign):
    """Visitors in the window who came by a link tagged utm_campaign=`campaign`, whatever its utm_source."""
    return len({visitor for day, visitor, _utm, tag, _ref in rows
                if wn.in_window(day, window) and (tag or "").strip().lower() == campaign})


def beta_clicks(events, window):
    """soundcheckplayer.app's "Get the beta" taps by where they went (join_beta_clicked: "testflight" opens the public
    TestFlight link, "signup" the email form) and the form's submits (signup_submit), from (day, event, destination)."""
    seen = [(event, destination) for day, event, destination in events if wn.in_window(day, window)]
    return {"testflight": seen.count(("join_beta_clicked", "testflight")),
            "signup": seen.count(("join_beta_clicked", "signup")),
            "signups": sum(1 for event, _ in seen if event == "signup_submit")}


def usage_table(rows):
    """[{event, source, people, times}], most people first, from (event, device[, environment]) rows, without Eric's
    and App Review's installs. `source` is App Store, TestFlight or unknown (before 1.2.15)."""
    people, times = collections.defaultdict(set), collections.Counter()
    for row in rows:
        event, device = row[0], row[1]
        if device not in wn.INTERNAL_INSTALLS:
            key = (event, wn.source_name(row[2] if len(row) > 2 else ""))
            people[key].add(device)
            times[key] += 1
    order = [*wn.SOURCES.values(), wn.UNKNOWN_SOURCE]
    event_people = collections.defaultdict(set)
    for (event, _), devices in people.items():
        event_people[event] |= devices
    keys = sorted(times, key=lambda k: (-len(event_people[k[0]]), k[0], order.index(k[1])))
    return [{"event": e, "source": src, "people": len(people[(e, src)]), "times": times[(e, src)]} for e, src in keys]


def store_days(reports, days, app_id, sku, rates, total_days=DAYS):
    """The App Store numbers for each day Apple has published, and for the last `total_days` of them together (the
    earlier days stay for the ads' before-and-after comparison)."""
    out = []
    for d in days:
        n = wn.app_store_numbers(reports, wn.Window(d, d), app_id, sku, rates)
        if n["report_days"]:
            out.append({"day": d.isoformat(), **{k: n[k] for k in (
                "downloads", "downloads_ios", "downloads_mac", "trials", "pro", "pro_codes", "packs", "proceeds_usd")},
                "unconverted": n["unconverted"]})
    published = [datetime.date.fromisoformat(r["day"]) for r in out][-total_days:]
    total = wn.app_store_numbers(reports, wn.Window(min(published), max(published)), app_id, sku, rates) if out else None
    return out, total


def week_windows(today):
    """Monday-to-Sunday weeks from launch (wn.LAUNCH) to yesterday, the first and last cut to those days."""
    end = today - datetime.timedelta(days=1)
    monday = wn.LAUNCH - datetime.timedelta(days=wn.LAUNCH.weekday())
    weeks = []
    while monday <= end and wn.LAUNCH <= end:
        weeks.append(wn.Window(max(monday, wn.LAUNCH), min(monday + datetime.timedelta(days=6), end)))
        monday += datetime.timedelta(days=7)
    return weeks


def week_rows(site_rows, reports, weeks, app_id, sku, rates):
    """[{start, end, visitors, facebook, downloads, pro, pro_codes, proceeds_usd, report_days}] for each week since
    launch. `site_rows` are site_days rows with each week's first day in place of the day, one per visitor and
    week. The App Store numbers are None for a week Apple has published no day of yet."""
    site = site_days(site_rows, [w.start for w in weeks])
    out = []
    for w, s in zip(weeks, site):
        n = wn.app_store_numbers(reports, w, app_id, sku, rates)
        out.append({"start": w.start.isoformat(), "end": w.end.isoformat(), "visitors": s["visitors"],
                    "facebook": s["facebook"], **{k: n[k] for k in ("downloads", "pro", "pro_codes", "proceeds_usd")},
                    "report_days": len(n["report_days"])})
    return out


def split_feedback(response, mine):
    """(Eric's count, other testers' feedback) from Apple's betaFeedbackScreenshotSubmissions with tester and build
    included. Other testers' entries keep no name or address."""
    included = {(i["type"], i["id"]): i["attributes"] for i in response.get("included", [])}
    own, others = 0, []
    for item in response.get("data", []):
        a, rel = item["attributes"], item.get("relationships", {})
        tester = (rel.get("tester") or {}).get("data")
        build = (rel.get("build") or {}).get("data")
        email = (included.get(("betaTesters", tester["id"]), {}) if tester else {}).get("email") or ""
        if email.lower() in mine:
            own += 1
            continue
        others.append({"date": (a.get("createdDate") or "")[:16], "platform": a.get("appPlatform"),
                       "build": included.get(("builds", build["id"]), {}).get("version") if build else None,
                       "comment": (a.get("comment") or "").strip()})
    return own, others


SUPPORT_APPS = ("ShowRecorder", "SoundcheckPlayer")  # Chatwoot inboxes whose names start with an app's name are its
IN, OUT = 0, 1  # Chatwoot message types; 2 is an activity row


def new_threads_line(r):
    """One inbox's new threads in plain words: answered, closed without a reply (sales emails and spam), and the rest
    still open. Reads a numbers.json from before `closed` was counted, where the rest is just "not answered"."""
    total, answered, closed = r["threads"], r["answered"], r.get("closed")
    head = f'{total} new thread{"" if total == 1 else "s"} in {esc(r["inbox"])}'
    if answered == total:
        return f"{head}: all answered."
    parts = [f"{answered} answered"]
    if closed:
        parts.append(f"{closed} closed without a reply (sales email or spam)")
    rest = total - answered - (closed or 0)
    if rest:
        parts.append(f"{rest} still open" if closed is not None else f"{rest} not answered")
    return f"{head}: {', '.join(parts)}."


def support_summary(conversations, messages, inboxes, start):
    """The app's support threads from Chatwoot's conversations, each one's messages ({id: [message]}) and the inbox
    names ({id: name}). `waiting`: threads not resolved whose last public message is the customer's, waiting since
    their first message after our last public reply. `new`: threads opened since `start` (aware datetime) per inbox,
    how many got a public reply, and how many were closed with none (sales emails and spam are resolved unanswered).
    `apps`: the same new-thread counts and the waiting count for each app in SUPPORT_APPS, zero or not.
    No names, addresses or message text: only the subject is kept."""
    def public(cid):
        return [m for m in messages.get(cid, []) if m["message_type"] in (IN, OUT) and not m.get("private")]

    def iso(t):
        return datetime.datetime.fromtimestamp(t, datetime.timezone.utc).isoformat(timespec="minutes")

    ours = [c for c in conversations if (inboxes.get(c["inbox_id"]) or "").startswith(SUPPORT_APPS)]
    waiting, new = [], collections.OrderedDict()
    for c in sorted(ours, key=lambda c: c["id"]):
        said = public(c["id"])
        inbox = inboxes[c["inbox_id"]]
        if c["status"] != "resolved" and said and said[-1]["message_type"] == IN:
            replies = [i for i, m in enumerate(said) if m["message_type"] == OUT]
            first = said[replies[-1] + 1] if replies else said[0]
            waiting.append({"id": c["id"], "inbox": inbox,
                            "subject": (c.get("additional_attributes") or {}).get("mail_subject"),
                            "status": c["status"], "since": iso(first["created_at"])})
        if c["created_at"] >= start.timestamp():
            counts = new.setdefault(inbox, {"inbox": inbox, "threads": 0, "answered": 0, "closed": 0})
            answered = any(m["message_type"] == OUT for m in said)
            counts["threads"] += 1
            counts["answered"] += answered
            counts["closed"] += c["status"] == "resolved" and not answered
    apps = []
    for app in SUPPORT_APPS:
        rows = [r for r in new.values() if r["inbox"].startswith(app)]
        apps.append({"app": app, **{k: sum(r[k] for r in rows) for k in ("threads", "answered", "closed")},
                     "waiting": sum(1 for w in waiting if w["inbox"].startswith(app))})
    return {"waiting": waiting, "new": sorted(new.values(), key=lambda r: r["inbox"]), "apps": apps}


def app_support_line(r):
    """An app's support in plain words, even when there was none."""
    if not r["threads"]:
        head = f'{r["app"]}: no new threads'
    else:
        head = f'{r["app"]}: {r["threads"]} new thread{"" if r["threads"] == 1 else "s"}, {r["answered"]} answered'
    return f'{head}, {r["waiting"] or "none"} waiting on a reply.'


def external_groups(groups, testers):
    """[{name, testers, public_link, limit}] for each TestFlight group that isn't internal, from App Store Connect's
    betaGroups and {group id: tester count}. `limit` is the public link's cap when the cap is on."""
    out = []
    for g in groups:
        a = g["attributes"]
        if not a.get("isInternalGroup"):
            out.append({"name": a.get("name"), "testers": testers.get(g["id"], 0),
                        "public_link": bool(a.get("publicLinkEnabled")),
                        "limit": a.get("publicLinkLimit") if a.get("publicLinkLimitEnabled") else None})
    return out


def usage_totals(response):
    """A build's installs, sessions, crashes and feedback summed from Apple's betaBuildUsages, or None if unread."""
    if response is None:
        return None
    totals = collections.Counter()
    for series in response.get("data", []):
        for point in series.get("dataPoints", []):
            totals.update(point.get("values", {}))
    return {"installs": totals["installCount"], "sessions": totals["sessionCount"], "crashes": totals["crashCount"],
            "feedback": totals["feedbackCount"]}


def engineering_summary(runs_by_branch, release_runs, prs, bugs, open_issues):
    """GitHub's state from `gh` JSON: the newest run of each workflow per branch (`ci`), the newest Release runs
    (TestFlight uploads, one per tag), open PRs, open bugs and the open issue count."""
    ci = []
    for branch, runs in runs_by_branch.items():
        ci += newest_runs(runs, branch)
    return {"ci": ci,
            "uploads": [{"tag": r["headBranch"], "result": r["conclusion"] or r["status"], "at": r["createdAt"]}
                        for r in release_runs],
            "prs": [{"number": p["number"], "title": p["title"], "opened": p["createdAt"], "draft": p["isDraft"]}
                    for p in prs],
            "bugs": [{"number": b["number"], "title": b["title"], "opened": b["createdAt"],
                      "labels": [l["name"] for l in b.get("labels", []) if l["name"] != "bug"]} for b in bugs],
            "open_issues": open_issues}


def newest_runs(runs, branch="main"):
    """The newest run of each workflow, as engineering_summary's `ci` rows."""
    newest = {}
    for r in sorted(runs, key=lambda r: r["createdAt"], reverse=True):
        newest.setdefault(r["workflowName"], r)
    return [{"branch": branch, "workflow": w, "result": r["conclusion"] or r["status"], "at": r["createdAt"],
             "title": r["displayTitle"], "url": r["url"]} for w, r in sorted(newest.items())]


def repo_summary(repo, runs, merged, open_prs, open_issues):
    """One repository in the Engineering table: CI on main (newest run per workflow), PRs merged in the report's
    days, and its open PR and issue counts."""
    return {"repo": repo, "merged": len(merged),
            "merged_prs": [{"number": p["number"], "title": p["title"], "merged": p["mergedAt"]} for p in merged],
            "open_prs": open_prs, "open_issues": open_issues, "ci": newest_runs(runs)}


SEARCH_SITES = ("showrecorder.app", "soundcheckplayer.app")  # Search Console properties, sc-domain:<site>
SEARCH_DAYS = 28
SEARCH_LAG = 3  # Search Console's numbers lag two or three days
BRANDS = ("showrecorder", "soundcheckplayer")  # matched with spaces and hyphens taken out of the query
GSC_SCOPE = "https://www.googleapis.com/auth/webmasters.readonly"
GSC_TOKEN_URL = "https://oauth2.googleapis.com/token"


def search_windows(today):
    """The SEARCH_DAYS days ending SEARCH_LAG days before `today`, and the same number of days before those."""
    end = today - datetime.timedelta(days=SEARCH_LAG)
    start = end - datetime.timedelta(days=SEARCH_DAYS - 1)
    before_end = start - datetime.timedelta(days=1)
    return wn.Window(start, end), wn.Window(before_end - datetime.timedelta(days=SEARCH_DAYS - 1), before_end)


def is_brand(query):
    """Whether a search names either app ("show recorder", "soundcheck-player", "showrecorder app", ...)."""
    squeezed = "".join(c for c in query.lower() if c.isalnum())
    return any(b in squeezed for b in BRANDS)


def gsc_totals(response):
    """{clicks, impressions, position} from a searchAnalytics response with no dimensions, or None when Google has
    no rows (a site with no data yet)."""
    rows = response.get("rows") or []
    if not rows:
        return None
    r = rows[0]
    return {"clicks": int(r["clicks"]), "impressions": int(r["impressions"]), "position": r["position"]}


def search_summary(site, today, now, before, queries):
    """One site's Google Search numbers from three searchAnalytics responses: totals for the window and the window
    before (search_windows), and its rows by query. Google leaves rare queries out of the query rows, so the brand
    and non-brand sums add up to less than the totals."""
    window, _ = search_windows(today)
    rows = [{"query": r["keys"][0], "clicks": int(r["clicks"]), "impressions": int(r["impressions"]),
             "position": r["position"], "brand": is_brand(r["keys"][0])} for r in queries.get("rows") or []]

    def part(brand):
        picked = [r for r in rows if r["brand"] == brand]
        return {"queries": len(picked), "clicks": sum(r["clicks"] for r in picked),
                "impressions": sum(r["impressions"] for r in picked)}

    top = sorted(rows, key=lambda r: (-r["clicks"], -r["impressions"], r["query"]))[:10]
    return {"site": site, "start": window.start.isoformat(), "end": window.end.isoformat(),
            "now": gsc_totals(now), "before": gsc_totals(before), "queries": top,
            "brand": part(True), "non_brand": part(False)}


def gsc_jwt_parts(email, now):
    """The header and claims of the token request a Search Console service account signs (read only, an hour)."""
    return ({"alg": "RS256", "typ": "JWT"},
            {"iss": email, "scope": GSC_SCOPE, "aud": GSC_TOKEN_URL, "iat": now, "exp": now + 3600})


# ---- Render: the page from numbers.json and the hand-written files. No network.

def esc(value):
    return html.escape(str(value), quote=True)


def money(value):
    return "–" if value is None else f"${value:,.2f}"


def pct(part, whole):
    return f"{part / whole:.1%}" if whole else "–"


def short_day(iso):
    d = datetime.date.fromisoformat(iso[:10])
    return f"{d.month}/{d.day}"


def long_day(iso):
    return datetime.date.fromisoformat(iso[:10]).strftime("%b %-d")


def read_at(iso):
    """'Nov 18, 10:27 ET' from a UTC ISO time."""
    from zoneinfo import ZoneInfo
    t = datetime.datetime.fromisoformat(iso).astimezone(ZoneInfo(TIME_ZONE))
    return t.strftime("%b %-d, %-H:%M ET")


def table(head, rows, right=()):
    th = "".join(f'<th class="r">{esc(h)}</th>' if i in right else f"<th>{esc(h)}</th>" for i, h in enumerate(head))
    body = "".join("<tr>" + "".join(f'<td class="r">{c}</td>' if i in right else f"<td>{c}</td>"
                                    for i, c in enumerate(r)) + "</tr>\n" for r in rows)
    return f'<div class="tablewrap"><table><thead><tr>{th}</tr></thead><tbody>\n{body}</tbody></table></div>'


def points(items):
    return '<ul class="points">' + "".join(f"<li>{i}</li>" for i in items) + "</ul>" if items else ""


def section(title, src, *parts):
    return (f'<section><div class="head"><h2>{esc(title)}</h2><span class="src">{esc(src)}</span></div>'
            + "".join(p for p in parts if p) + "</section>")


def chip(level, text):
    return f'<span class="chip {esc(level)}">{esc(text)}</span>'


REVIEW_CHIPS = {"APPROVED": ("good", "Testing"), "WAITING_FOR_REVIEW": ("warn", "Waiting for review"),
                "IN_REVIEW": ("warn", "In review"), "REJECTED": ("bad", "Rejected"), "NOT_SUBMITTED": ("info", "Not submitted")}


def build_table(reviews):
    """The newest build per platform with its Beta App Review and processing state, and its installs and sessions
    when Apple gave them (betaBuildUsages)."""
    usage = any("installs" in r for r in reviews)
    rows = []
    for r in reviews:
        level, label = REVIEW_CHIPS.get(r["review"], ("info", r["review"].replace("_", " ").capitalize()))
        row = [f'<span class="num">{esc(r["version"])} ({esc(r["build"])})</span>',
               "Mac" if r["platform"] == "MAC_OS" else "iOS", chip(level, label),
               chip("good" if r["processing"] == "VALID" else "warn", r["processing"].capitalize())]
        if usage:
            row += ["–" if r.get("installs") is None else r["installs"], "–" if r.get("sessions") is None else r["sessions"]]
        rows.append(row)
    head = ["Build", "Platform", "Beta App Review", "Processing"] + (["Installs", "Sessions"] if usage else [])
    return table(head, rows, right=(4, 5) if usage else ())


def plural(count, word):
    return f'{count} {word}{"" if count == 1 else "s"}'


SP_TRACKING_START = "2026-12-03"  # soundcheckplayer.app's first day in PostHog; days before it are left out
SP_CAMPAIGN = "xr18-group-beta"  # the Facebook post in the XR18 group that opened the beta (2026-12-03)
LINK_NEARLY_FULL = 0.9  # a public TestFlight link this full goes in Needs you


def sp_site_section(sp, collected_at):
    if sp is None:
        return section("SoundcheckPlayer website", "soundcheckplayer.app · PostHog · SoundcheckPlayer website not read")
    daily = [r for r in sp["daily"] if r["day"] >= SP_TRACKING_START] or sp["daily"][-1:]
    beta = sp["beta"]
    taps = beta["testflight"] + beta["signup"]
    site_points = [
        f'{sum(r["visitors"] for r in daily)} visitors from {long_day(daily[0]["day"])} to {long_day(daily[-1]["day"])}, '
        f'{daily[-1]["visitors"]} of them on {long_day(daily[-1]["day"])} (a part day). A visitor counts once a day: the '
        "site keeps no cookies, so someone who comes back another day counts again. Tracking started Dec 3.",
        f'{sp["campaign_visitors"]} visitors came from links tagged <strong>{esc(sp["campaign"])}</strong>, the '
        "Facebook post.",
        f'{plural(taps, "tap")} on Get the beta: {beta["testflight"]} opened the TestFlight link, {beta["signup"]} went '
        "to the sign-up form.",
        f'{plural(beta["signups"], "sign-up form")} sent.']
    return section("SoundcheckPlayer website", f"soundcheckplayer.app · PostHog, {long_day(daily[0]['day'])} – "
                                               f"{long_day(daily[-1]['day'])} · {read_at(collected_at)}",
                   points(site_points),
                   table(["Source", "Campaign tag", "Visitors"],
                         [[esc(r["source"]), esc(r["campaign"] or "–"), r["visitors"]] for r in sp["sources"][:16]],
                         right=(2,)),
                   table(["Day", "Visitors", "From Facebook"],
                         [[long_day(r["day"]), r["visitors"], r["facebook"]] for r in daily], right=(1, 2)))


def sp_testflight_section(tf, collected_at):
    if tf is None:
        return section("SoundcheckPlayer TestFlight", "App Store Connect API · SoundcheckPlayer TestFlight not read")
    tf_points = []
    for g in tf["external"]:
        how = " (public link)" if g["public_link"] else ""
        tf_points.append(f'{g["testers"]} of {g["limit"]} testers in {esc(g["name"])}{how}.' if g["limit"] else
                         f'{plural(g["testers"], "tester")} in {esc(g["name"])}{how}.')
    tf_points.append(f'{tf["testers"]} testers in all, {tf["installed"]} installed.')
    if tf.get("link_views") is not None:
        tf_points.append(f'Public link, Apple\'s last 30 days: {tf["link_views"]} views and {tf["link_accepted"]} accepts.')
    tf_points.append(f'Apple\'s last 7 days, all testers: {plural(tf["sessions"], "session")}, '
                     f'{plural(tf["crashes"], "crash").replace("crashs", "crashes")} and '
                     f'{plural(tf["feedback"], "feedback report")}.')
    return section("SoundcheckPlayer TestFlight", f"App Store Connect API, app 6841945879 · {read_at(collected_at)}",
                   build_table(tf["beta_review"]), points(tf_points))


def search_section(search, collected_at):
    """Google Search for each site in Search Console: totals against the window before, and the top queries."""
    if search is None:
        return section("Google Search", "Search Console · Google Search not read")
    read = [s for s in search if not s.get("error")]
    when = (f"Search Console, {long_day(read[0]['start'])} – {long_day(read[0]['end'])} against the "
            f"{SEARCH_DAYS} days before · {read_at(collected_at)}") if read else "Search Console"

    def versus(now, before, key, fmt=str):
        return f'{fmt(now[key])} <span class="src">({fmt(before[key])} before)</span>' if before else fmt(now[key])

    rows, tables, notes = [], [], []
    for s in search:
        name = esc(s["site"])
        if s.get("error"):
            rows.append([name, chip("info", "Not read"), "–", "–", "–"])
            continue
        now, before = s["now"], s["before"]
        if now is None:
            rows.append([name, chip("info", "No data yet"), "–", "–", "–"])
            notes.append(f"{name} has no search data yet: Search Console shows a new property's numbers a few days "
                         "after it is verified.")
            continue
        nb, b = s["non_brand"], s["brand"]
        named = nb["clicks"] + b["clicks"]
        rows.append([name, versus(now, before, "clicks"), versus(now, before, "impressions", lambda v: f"{v:,}"),
                     versus(now, before, "position", lambda v: f"{v:.1f}"), f'{nb["clicks"]} of {named} named'])
        notes.append(f"{name}: Google names the query for {named} of the {plural(now['clicks'], 'click')}. Searches "
                     f"that don't name the app brought {plural(nb['clicks'], 'click')} and "
                     f"{plural(nb['impressions'], 'impression')} from {nb['queries']} "
                     f"{'query' if nb['queries'] == 1 else 'queries'}; searches for its name brought "
                     f"{plural(b['clicks'], 'click')}.")
        if s["queries"]:
            tables.append(f"<p><strong>{name}</strong>, the top queries by clicks:</p>")
            tables.append(table(["Query", "Kind", "Clicks", "Impressions", "Position"],
                                [[esc(q["query"]), "Brand" if q["brand"] else "Non-brand", q["clicks"],
                                  f'{q["impressions"]:,}', f'{q["position"]:.1f}'] for q in s["queries"]],
                                right=(2, 3, 4)))
    notes.append("Position is the average place in Google's results, 1 the top, so lower is better. Brand queries "
                 "name ShowRecorder or SoundcheckPlayer; the rest are people who found the site without knowing the "
                 "app. Google leaves rare queries out of its query rows, so the non-brand column counts only clicks "
                 "whose query it names.")
    return section("Google Search", when,
                   table(["Site", "Clicks", "Impressions", "Average position", "Non-brand clicks"], rows,
                         right=(1, 2, 3, 4)),
                   points(notes), *tables)


def download_sources_section(rows, today, collected_at):
    """First-time downloads per Source Type over the last DAYS complete days, from Apple's analytics report
    (asc_campaigns.py), with the biggest days split by source."""
    title = "Where downloads came from"
    if rows is None:
        return section(title, f"App Store Connect analytics · {title} not read")
    end = datetime.date.fromisoformat(today)
    start = (end - datetime.timedelta(days=DAYS)).isoformat()
    last = (end - datetime.timedelta(days=1)).isoformat()
    shown = [r for r in rows if start <= r["date"] <= last]
    src = f"App Store Connect analytics, App Downloads Detailed, {long_day(start)} – {long_day(last)} · {read_at(collected_at)}"
    note = ("App Store search and browse are people who found ShowRecorder in the App Store; App referrer is a link in "
            "another app, such as Facebook or Messages; Web referrer is a link on a website; Unavailable is one Apple can't place. Apple publishes this "
            "report a day or two late and leaves out rows below its privacy threshold, so it can add up to less than "
            "the downloads above.")
    if not shown:
        return section(title, src, "<p>No first-time downloads in Apple's report for these days yet.</p>", points([note]))
    by_source, by_day = collections.Counter(), collections.defaultdict(list)
    for r in shown:
        by_source[r["source"]] += r["first"]
        by_day[r["date"]].append(r)
    source_rows = [[esc(s), n] for s, n in sorted(by_source.items(), key=lambda kv: (-kv[1], kv[0]))]
    source_rows.append(["<strong>Total</strong>", f"<strong>{sum(by_source.values())}</strong>"])
    biggest = sorted(by_day.items(), key=lambda kv: (-sum(r["first"] for r in kv[1]), kv[0]))[:3]
    days = "; ".join(f'{long_day(day)}, {sum(r["first"] for r in day_rows)} ('
                     + ", ".join(f'{esc(r["source"])} {r["first"]}' for r in sorted(day_rows, key=lambda r: -r["first"]))
                     + ")" for day, day_rows in biggest)
    return section(title, src, table(["Source", "First-time downloads"], source_rows, right=(1,)),
                   points([f'{"Biggest days" if len(biggest) > 1 else "Day"}: {days}.', note]))


def repos_table(repos):
    rows = []
    for r in repos:
        name = esc(r["repo"].split("/")[-1])
        if r.get("error"):
            rows.append([name, "–", "–", "–", chip("info", "Not read")])
            continue
        ci = " ".join(f'<a href="{esc(c["url"])}">{esc(c["workflow"])}</a> {result_chip(c["result"])}' for c in r["ci"])
        rows.append([name, r["merged"], r["open_prs"], r["open_issues"], ci or "–"])
    return table(["Repository", f"PRs merged ({DAYS} days)", "Open PRs", "Open issues", "CI on main"], rows,
                 right=(1, 2, 3))


def result_chip(result):
    # GitHub spells a stopped run's conclusion the British way; the page says "Canceled".
    level = "warn" if result.startswith("cancel") else {"success": "good", "failure": "bad"}.get(result, "info")
    return chip(level, "Canceled" if result.startswith("cancel") else result.replace("_", " ").capitalize())


def window_visitors(daily, start, days):
    """Average visitors a day over `days` complete days from `start` (ISO), or None if there are none."""
    first = datetime.date.fromisoformat(start)
    picked = [r["visitors"] for r in daily if 0 <= (datetime.date.fromisoformat(r["day"]) - first).days < days]
    return sum(picked) / len(picked) if picked else None


def downloads_between(store_daily, start, days):
    first = datetime.date.fromisoformat(start)
    picked = [r["downloads"] for r in store_daily if 0 <= (datetime.date.fromisoformat(r["day"]) - first).days < days]
    return sum(picked) if len(picked) == days else None


def glitchtip_summary(app_issues, web_issues, previous, since, now):
    """glitchtip.json from GlitchTip's issue lists: the app's issues seen since `since` (aware datetime) and the
    website's unresolved ones. A note written by hand in the previous file stays with its issue's title."""
    notes = {i["title"]: i["note"] for part in ("app", "web") for i in (previous or {}).get(part, []) if i.get("note")}

    def row(i):
        r = {"title": i["title"], "count": int(i["count"]), "last_seen": i["lastSeen"]}
        if i["title"] in notes:
            r["note"] = notes[i["title"]]
        return r

    seen = [i for i in app_issues if datetime.datetime.fromisoformat(i["lastSeen"].replace("Z", "+00:00")) >= since]
    return {"read_at": now.strftime("%Y-%m-%dT%H:%MZ"), "app": [row(i) for i in seen], "web": [row(i) for i in web_issues]}


def bundle(n, ads=None, glitchtip=None, notes=None, apple_ads=None, now=None):
    """Everything the page is drawn from, as one JSON document (showrecorder-numbers.json, served beside the page as
    numbers.json): the collected numbers and each hand-read file as it was read, with null for a missing one."""
    now = now or datetime.datetime.now(datetime.timezone.utc)
    return {"rendered_at": now.isoformat(timespec="minutes"), "numbers": n, "ads": ads, "apple_ads": apple_ads,
            "glitchtip": glitchtip, "notes": notes}


def render(n, ads=None, glitchtip=None, notes=None, apple_ads=None):
    notes = notes or {}
    site, store, tf = n["site"], n["store"], n["testflight"]
    total = store["total"] or {}
    downloads, pro, trials = total.get("downloads") or 0, total.get("pro") or 0, total.get("trials") or 0
    span = f'{long_day(store["first"])} – {long_day(store["last"])}' if store["first"] else "no reports yet"
    complete = [r for r in site["daily"] if r["day"] < n["today"]]
    shown = [r for r in store["daily"] if store["first"] and r["day"] >= store["first"]]

    # Summary strip.
    tiles = [(downloads, f'App Store downloads, {span} ({total.get("downloads_ios") or 0} iPhone/iPad, '
                         f'{total.get("downloads_mac") or 0} Mac)'),
             (pro, f'Pro purchases, from {trials} trials · about {money(total.get("proceeds_usd"))} proceeds')]
    if ads:
        spent = sum(a["spent"] for a in ads["ads"])
        tiles.append((money(spent), f'Ad spend of {money(ads.get("budget"))} · Ads Manager, {ads["range"]}'))
    else:
        tiles.append((sum(r["visitors"] for r in complete[-7:]), "Site visitors, the last 7 complete days"))
    check = notes.get("price_check")
    rate = pct(pro, downloads)
    tiles.append((rate, "Downloads that bought Pro" + (f' ({esc(check["label"])} needs ≥ {check["needs"]:.1%})'
                                                       if check else "")))
    if n.get("weeks"):
        published = [w for w in n["weeks"] if w["proceeds_usd"] is not None]
        tiles.append((money(sum(w["proceeds_usd"] for w in published)),
                      f'Proceeds since launch, {long_day(wn.LAUNCH.isoformat())} on · USD at today\'s rates'))
    if store["last"]:
        last = datetime.date.fromisoformat(store["last"])
        first = (last - datetime.timedelta(days=6)).isoformat()
        week = [r for r in store["daily"] if first <= r["day"] <= store["last"]]
        tiles.append((money(sum(r["proceeds_usd"] or 0 for r in week)),
                      f'Proceeds, {long_day(first)} – {long_day(store["last"])} · the last 7 days of App Store reports'))
    strip = '<div class="strip" aria-label="Summary">' + "".join(
        f'<div><span class="big">{esc(v)}</span><span class="lbl">{l}</span></div>' for v, l in tiles) + "</div>"

    # Website.
    sources = site["sources"]
    by_tag = {r["campaign"]: r["visitors"] for r in sources if r["campaign"]}
    web_points = []
    if ads and ads.get("start"):
        start = datetime.date.fromisoformat(ads["start"])
        after_days = [r for r in complete if r["day"] >= ads["start"]]
        before = window_visitors(complete, (start - datetime.timedelta(days=7)).isoformat(), 7)
        if after_days and before is not None:
            after = sum(r["visitors"] for r in after_days) / len(after_days)
            web_points.append(f'From <strong>{long_day(ads["start"])}</strong>, when the ads started, to '
                              f'{long_day(after_days[-1]["day"])} the site averaged <strong>{after:.0f}</strong> '
                              f"visitors a day, against {before:.0f} the week before.")
    if complete:
        last = complete[-1]
        web_points.append(f'{long_day(last["day"])} had {last["visitors"]} visitors ({last["facebook"]} from Facebook). '
                          f"Today is a part day.")
    for name in ("ChatGPT", "Search"):
        count = sum(r["visitors"] for r in sources if r["source"] == name)
        if count:
            web_points.append(f"{name} sent {count} visitors, with no ads or posts behind them.")
    if site.get("app_store_clicks") is not None:
        web_points.append(f'{site["app_store_clicks"]} App Store button taps on the site in these days.')
    source_rows = [[esc(r["source"]), esc(r["campaign"] or "–"), r["visitors"]] for r in sources[:16]]
    website = section("Website", f'showrecorder.app · PostHog, {long_day(site["daily"][0]["day"])} – '
                                 f'{long_day(site["daily"][-1]["day"])} · {read_at(n["collected_at"])}',
                      points(web_points),
                      '<div class="chart"><div class="legend"><span><i style="background:var(--accent)"></i>From '
                      'Facebook</span><span><i style="background:var(--accent-soft)"></i>Everything else</span>'
                      '<span>The last day is a part day</span></div><svg id="visitors" viewBox="0 0 760 230" '
                      'role="img" aria-label="Daily site visitors split by Facebook and other sources"></svg></div>',
                      table(["Source", "Campaign tag", "Visitors"], source_rows, right=(2,)))

    # Facebook ads.
    ads_html = ""
    if ads:
        rows, best = [], max(ads["ads"], key=lambda a: a["clicks"] / a["impressions"] if a["impressions"] else 0)
        for a in ads["ads"]:
            mark = ' best' if a is best else ""
            rows.append([esc(a["name"]), money(a["spent"]), f'{a["impressions"]:,}', f'{a["reach"]:,}', a["clicks"],
                         f'<span class="{mark.strip()}">{pct(a["clicks"], a["impressions"])}</span>',
                         money(a["spent"] / a["clicks"]) if a["clicks"] else "–", by_tag.get(a["tag"], 0)])
        spent = sum(a["spent"] for a in ads["ads"])
        clicks = sum(a["clicks"] for a in ads["ads"])
        shows = sum(a["impressions"] for a in ads["ads"])
        rows.append(["<strong>Total</strong>", f"<strong>{money(spent)}</strong>", f"{shows:,}", "–", clicks,
                     pct(clicks, shows), money(spent / clicks) if clicks else "–",
                     sum(by_tag.get(a["tag"], 0) for a in ads["ads"])])
        ad_points = [esc(x) for x in ads.get("notices", [])]
        if ads.get("start"):
            start = datetime.date.fromisoformat(ads["start"])
            after = downloads_between(store["daily"], ads["start"], 7)
            before = downloads_between(store["daily"], (start - datetime.timedelta(days=7)).isoformat(), 7)
            if after is not None and before is not None:
                extra = after - before
                cost = f" If the ads caused the difference, that's about <strong>{money(spent / extra)} per extra " \
                       f"download</strong>." if extra > 0 else ""
                ad_points.append(f"Downloads were <strong>{after}</strong> in the 7 days from {long_day(ads['start'])}, "
                                 f"against {before} in the 7 days before.{cost} Nothing ties a click to a download yet.")
        ads_html = section("Facebook ads", f'Ads Manager · {ads["range"]} · {read_at(ads["read_at"])}',
                           f'<p><strong>{esc(best["name"])} is the better ad</strong>: '
                           f'{pct(best["clicks"], best["impressions"])} click rate at '
                           f'{money(best["spent"] / best["clicks"]) if best["clicks"] else "–"} a click.</p>',
                           table(["Ad", "Spent", "Impressions", "Reached", "Link clicks", "Click rate", "Per click",
                                  "Site visitors"], rows, right=(1, 2, 3, 4, 5, 6, 7)),
                           points(ad_points))

    # App Store.
    countries = ", ".join(f"{c} {k}" for c, k in list(store["countries"].items())[:5])
    extra = "; also " + ", ".join(f"{c} {v:,.2f}" for c, v in sorted(total.get("unconverted", {}).items())) \
        if total.get("unconverted") else ""
    store_rows = [["Downloads", downloads, esc(countries)], ["Redownloads", store["redownloads"], ""],
                  ["Updates", store["updates"], ""], ["Free trials", trials, ""],
                  ["Pro purchases", pro, f'Plus {total.get("pro_codes") or 0} from offer codes. '
                                         f'Pro purchases are {pct(pro, trials)} of trials started.'],
                  ["Pack purchases", total.get("packs") or 0, ""],
                  ["Proceeds", money(total.get("proceeds_usd")), "Converted to USD at today's rates" + esc(extra)]]
    versions = [f'Live: {esc(v["platform"].replace("MAC_OS", "Mac").replace("IOS", "iOS"))} {esc(v["version"])}'
                for v in tf["store_versions"] if v["state"] == "READY_FOR_SALE"][:1]
    for v in tf["store_versions"]:
        if v["state"] != "READY_FOR_SALE":
            name = "Mac" if v["platform"] == "MAC_OS" else "iOS"
            versions.append(f'<strong>{name} {esc(v["version"])} is “{esc(v["state"].replace("_", " ").capitalize())}”'
                            f"</strong>.")
    versions.append(f'{len(tf["reviews"])} written App Store reviews in the last ten.' if tf["reviews"]
                    else "No written App Store reviews.")
    weeks_html = ""
    if n.get("weeks"):
        weeks = n["weeks"]

        def blank(v, fmt=str):
            return "–" if v is None else fmt(v)

        rows = [[esc(wn.Window(datetime.date.fromisoformat(w["start"]), datetime.date.fromisoformat(w["end"])).label),
                 w["visitors"], w["facebook"], blank(w["downloads"]), blank(w["pro"]), blank(w["proceeds_usd"], money)]
                for w in weeks]
        published = [w for w in weeks if w["downloads"] is not None]
        rows.append(["<strong>Since launch</strong>", f'<strong>{sum(w["visitors"] for w in weeks)}</strong>',
                     f'<strong>{sum(w["facebook"] for w in weeks)}</strong>',
                     f'<strong>{sum(w["downloads"] for w in published)}</strong>',
                     f'<strong>{sum(w["pro"] for w in published)}</strong>',
                     f'<strong>{money(sum(w["proceeds_usd"] for w in published))}</strong>'])
        weeks_html = section("Since launch, by week", f"PostHog and App Store Connect, {long_day(wn.LAUNCH.isoformat())} on "
                             f"· {read_at(n['collected_at'])}",
                             table(["Week", "Site visitors", "From Facebook", "Downloads", "Pro purchases", "Proceeds"],
                                   rows, right=(1, 2, 3, 4, 5)),
                             points(["Weeks run Monday to Sunday. A visitor counts once a week, so the total counts "
                                     "someone who came back in a later week again.",
                                     "App Store weeks hold the days Apple has published; the newest is usually short a "
                                     "day or two. Pro purchases leave out offer codes; proceeds are in USD at today's rates."]))
    marker = next((i for i, r in enumerate(shown) if ads and r["day"] == ads.get("start")), None)
    app_store = section("App Store", f"App Store Connect sales reports, {span} · {read_at(n['collected_at'])}",
                        '<div class="chart"><div class="legend"><span><i style="background:var(--accent)"></i>'
                        'Downloads per day</span>' + ('<span>Dashed line: ads start</span>' if marker is not None else "")
                        + '</div><svg id="downloads" viewBox="0 0 760 210" role="img" '
                          'aria-label="App Store downloads per day"></svg></div>',
                        table([f"{len(shown)} days", "Count", "Note"], store_rows, right=(1,)),
                        table(["Day", "Downloads", "Trials", "Pro", "Codes", "Proceeds"],
                              [[long_day(r["day"]), r["downloads"], r["trials"], r["pro"], r["pro_codes"],
                                money(r["proceeds_usd"]) if r["proceeds_usd"] else "–"] for r in shown],
                              right=(1, 2, 3, 4, 5)),
                        points(versions))

    # TestFlight.
    testers = tf["testers"]
    tf_points = [f'{sum(testers.values())} TestFlight testers: '
                 + ", ".join(f"{v} {k}" for k, v in sorted(testers.items(), key=lambda kv: -kv[1])) + "."]
    feedback = tf["feedback"]
    tf_points.append(f'{feedback["total"]} screenshot feedback reports, {feedback["mine"]} of them yours.')
    for f in feedback["others"]:
        note = notes.get("feedback_notes", {}).get(f["date"])
        tf_points.append(f'{long_day(f["date"])}, build {esc(f["build"])}: “{esc(f["comment"])}”'
                         + (f" {esc(note)}" if note else ""))
    testflight = section("TestFlight", f"App Store Connect API · {read_at(n['collected_at'])}",
                         build_table(tf["beta_review"]), points(tf_points))

    # SoundcheckPlayer: its site and TestFlight. Left out for a numbers.json from before they were collected.
    sp_html = ""
    if "sp_site" in n:
        sp_html += sp_site_section(n["sp_site"], n["collected_at"])
    if "sp_testflight" in n:
        sp_html += sp_testflight_section(n["sp_testflight"], n["collected_at"])

    # Where downloads came from. Left out for a numbers.json from before it was collected.
    sources_html = (download_sources_section(n["download_sources"], n["today"], n["collected_at"])
                    if "download_sources" in n else "")

    # Google Search. Left out for a numbers.json from before it was collected.
    search_html = search_section(n["search"], n["collected_at"]) if "search" in n else ""

    # Usage.
    usage = section("App usage", f'PostHog, {long_day(site["daily"][0]["day"])} – {long_day(site["daily"][-1]["day"])} '
                                 "· App Store and TestFlight builds with sharing on · your own devices left out",
                    "<p>App Store installs send usage since 1.2.14 (2026-11-23). From 1.2.15 each event says whether "
                    "the install came from the App Store or TestFlight; earlier events show as unknown. Debug, local "
                    "and Simulator builds are left out.</p>",
                    table(["Event", "From", "People", "Times"],
                          [[esc(USAGE_NAMES.get(u["event"], u["event"])), esc(u.get("source", "")), u["people"],
                            u["times"]] for u in n["usage"]],
                          right=(2, 3)))

    # Errors.
    err_rows = []
    if glitchtip is not None:
        app = glitchtip.get("app", [])
        err_rows.append(["GlitchTip, app", chip("bad", f"{len(app)} open") if app else chip("info", "No reports"),
                         esc("; ".join(f'{i["title"]} ({i["count"]}×)' for i in app) or "Nothing received")])
        web = glitchtip.get("web", [])
        err_rows.append(["GlitchTip, website", chip("bad", f"{len(web)} open") if web else chip("good", "None open"),
                         esc("; ".join(f'{i["title"]} ({i["count"]}×)' + (f' {i["note"]}' if i.get("note") else "")
                                       for i in web))])
    err_rows.append(["TestFlight crash reports", chip("bad", str(tf["crashes"])) if tf["crashes"] else
                     chip("good", "None"), "Sent by testers from TestFlight"])
    for d in tf["diagnostics"]:
        sigs = d["signatures"]
        if sigs is None:
            err_rows.append([f'Apple diagnostics, iOS {esc(d["version"])}', chip("info", "Not available"), ""])
        else:
            kinds = collections.Counter(s["type"] for s in sigs)
            err_rows.append([f'Apple diagnostics, iOS {esc(d["version"])}',
                             chip("bad", f"{len(sigs)} signatures") if sigs else chip("good", "None"),
                             esc(", ".join(f"{k.replace('_', ' ').lower()} {v}" for k, v in kinds.items())
                                 or "Hangs, disk writes, slow launches")])
    errors = section("Errors", "GlitchTip " + (read_at(glitchtip["read_at"]) if glitchtip else "not read")
                     + f" · App Store Connect {read_at(n['collected_at'])}", table(["Where", "Result", "Detail"], err_rows))

    # Apple Ads.
    apple_html = ""
    if apple_ads:
        camps = apple_ads["campaigns"]

        def row(name, r, status="", budget=""):
            return [name, status, budget, money(r["spent"]), f'{r["impressions"]:,}', r["taps"],
                    pct(r["taps"], r["impressions"]), r["installs"],
                    money(r["spent"] / r["installs"]) if r["installs"] else "–"]

        rows = [row(esc(c["name"]), c, esc(c["status"]), money(c["daily_budget"]) + "/day") for c in camps]
        spent = sum(c["spent"] for c in camps)
        if len(camps) > 1:
            rows.append(row("<strong>Total</strong>", {k: sum(c[k] for c in camps)
                                                       for k in ("spent", "impressions", "taps", "installs")}))
        apple_points = []
        if apple_ads.get("credit"):
            apple_points.append(f'{money(max(apple_ads["credit"] - spent, 0))} of the {money(apple_ads["credit"])} '
                                "credit left.")
        apple_points.append("Apple Ads days are UTC. Its installs are installs after a tap on an ad; they're part of "
                            "the App Store downloads above, not extra.")
        keywords = apple_ads.get("keywords") or []
        apple_html = section(
            "Apple Ads", f'Apple Ads · {apple_ads["range"]} · {read_at(apple_ads["read_at"])}',
            table(["Campaign", "Status", "Budget", "Spent", "Impressions", "Taps", "Tap rate", "Installs", "Per install"],
                  rows, right=(2, 3, 4, 5, 6, 7, 8)),
            points(apple_points),
            table(["Keyword", "Spent", "Taps", "Installs"],
                  [[esc(k["text"]), money(k["spent"]), k["taps"], k["installs"]]
                   for k in sorted(keywords, key=lambda k: (-k["taps"], k["text"]))[:12]], right=(1, 2, 3))
            if keywords else "")

    # Support.
    support = n.get("support")
    if support is None:
        support_html = section("Support", "Chatwoot not read")
    else:
        now = datetime.datetime.fromisoformat(n["collected_at"])
        waits = [[f'#{w["id"]}', esc(w["inbox"]), esc(w["subject"] or "(no subject)"), esc(read_at(w["since"])),
                  f'{round((now - datetime.datetime.fromisoformat(w["since"])).total_seconds() / 86400)} days',
                  esc(w["status"])] for w in support["waiting"]]
        support_html = section(
            "Support", f"Chatwoot, ShowRecorder and SoundcheckPlayer inboxes · {read_at(n['collected_at'])}",
            table(["Thread", "Inbox", "Subject", "Waiting since", "Waited", "Status"], waits, right=(4,)) if waits
            else "<p>Nothing is waiting on a reply.</p>",
            points([app_support_line(r) for r in support.get("apps", [])]
                   + [new_threads_line(r) for r in support["new"]]))

    # Engineering.
    eng = n.get("engineering")
    collected = datetime.datetime.fromisoformat(n["collected_at"])

    def age(iso):
        return (collected - datetime.datetime.fromisoformat(iso.replace("Z", "+00:00"))).days

    failing = []
    repos = n.get("repos") or []
    repos_html = repos_table(repos) if repos else ""
    if eng is None:
        eng_html = section("Engineering", "GitHub · Engineering not read", repos_html)
    else:
        failing = [r for r in eng["ci"] if r["result"] == "failure"]
        eng_html = section(
            "Engineering", f"GitHub Actions, pull requests and issues · {read_at(n['collected_at'])}",
            repos_html,
            table(["Branch", "Workflow", "Newest run", "When", "Commit"],
                  [[esc(r["branch"]), esc(r["workflow"]), result_chip(r["result"]), esc(read_at(r["at"].replace("Z", "+00:00"))),
                    f'<a href="{esc(r["url"])}">{esc(r["title"])}</a>'] for r in eng["ci"]]),
            table(["Tag", "TestFlight upload", "When"],
                  [[f'<span class="num">{esc(u["tag"])}</span>', result_chip(u["result"]),
                    esc(read_at(u["at"].replace("Z", "+00:00")))] for u in eng["uploads"]]),
            points([f'{len(eng["prs"])} open pull requests' + (":" if eng["prs"] else ".")]
                   + [f'#{p["number"]} {esc(p["title"])} ({"draft, " if p["draft"] else ""}open {age(p["opened"])} days)'
                      for p in eng["prs"]]
                   + [f'{eng["open_issues"]} open issues, {len(eng["bugs"])} labeled bug.']
                   + [f'#{b["number"]} {esc(b["title"])} ({", ".join(esc(l) for l in b["labels"]) + ", " if b["labels"] else ""}'
                      f'open {age(b["opened"])} days)' for b in eng["bugs"]]))

    extra_sections = "".join(section(s["title"], s.get("src", ""), points([esc(p) for p in s.get("points", [])]))
                             for s in notes.get("sections", []))

    todo = [(t["level"], t["tag"], t["text"]) for t in notes.get("needs_you", [])]
    todo += [("warn", "TestFlight", f'{r["version"]} ({r["build"]}) on {"Mac" if r["platform"] == "MAC_OS" else "iOS"} '
                                    f'is {REVIEW_CHIPS[r["review"]][1].lower()}.')
             for r in tf["beta_review"] if r["review"] in ("WAITING_FOR_REVIEW", "IN_REVIEW", "REJECTED")]
    todo += [("warn", "Support", f'Reply to support thread #{w["id"]} ({w["subject"] or "no subject"}), waiting since '
                                 f'{read_at(w["since"])}.') for w in (support or {}).get("waiting", [])]
    todo += [("bad", "CI", f'CI is failing on {r["branch"]} ({r["workflow"]}: {r["title"]}).') for r in failing]
    todo += [("bad", "CI", f'CI is failing on {r["repo"].split("/")[-1]} main ({c["workflow"]}: {c["title"]}).')
             for r in repos if r["repo"] != REPO and not r.get("error") for c in r["ci"] if c["result"] == "failure"]
    sp_tf = n.get("sp_testflight") or {}
    todo += [("warn", "TestFlight", f'SoundcheckPlayer {r["version"]} ({r["build"]}) on '
                                    f'{"Mac" if r["platform"] == "MAC_OS" else "iOS"} is '
                                    f'{REVIEW_CHIPS[r["review"]][1].lower()}.')
             for r in sp_tf.get("beta_review", []) if r["review"] in ("WAITING_FOR_REVIEW", "IN_REVIEW", "REJECTED")]
    todo += [("warn", "TestFlight", f'SoundcheckPlayer\'s public TestFlight link has {g["testers"]} testers, '
                                    f'{g["testers"]} of its {g["limit"]} places.')
             for g in sp_tf.get("external", []) if g["limit"] and g["testers"] >= LINK_NEARLY_FULL * g["limit"]]
    needs = ('<section><div class="head"><h2>Needs you</h2></div><div class="todo">'
             + "".join(f"<div>{chip(level, tag)}<span>{esc(text)}</span></div>" for level, tag, text in todo)
             + "</div></section>") if todo else ""

    chart = {"days": [short_day(r["day"]) for r in site["daily"]],
             "fb": [r["facebook"] for r in site["daily"]],
             "other": [r["visitors"] - r["facebook"] for r in site["daily"]],
             "dl_days": [short_day(r["day"]) for r in shown],
             "dl": [r["downloads"] for r in shown], "marker": marker}
    updated = read_at(n["collected_at"])
    return (PAGE_HEAD + f'<main><header><div class="eyebrow">ShowRecorder · updated {esc(updated)}</div>'
            "<h1>ShowRecorder numbers</h1><p class=\"lede\">The last two weeks of website traffic, Facebook ads, App "
            "Store sales, TestFlight, app usage and errors, SoundcheckPlayer's site and TestFlight beta, Google Search, and every week since launch. Each section says when its numbers were read.</p>"
            f"</header>{strip}{website}{ads_html}{apple_html}{app_store}{sources_html}{weeks_html}{testflight}{usage}{sp_html}{search_html}{errors}{support_html}{eng_html}"
            f"{extra_sections}{needs}<footer>Built by scripts/numbers_report.py from PostHog (Owned Sites), App Store "
            "Connect, Google Search Console, Chatwoot, GitHub, "
            "and hand-read Apple Ads, "
            "Facebook Ads Manager and GlitchTip numbers.</footer></main>"
            f"<script>var D = {json.dumps(chart)};\n{CHART_JS}</script>\n")


PAGE_HEAD = """<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>ShowRecorder Numbers</title>
<link rel="preconnect" href="https://fonts.googleapis.com"><link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Instrument+Sans:wght@500;600;700&family=Inter:wght@400;500;600&family=JetBrains+Mono:wght@400;500&display=swap">
<style>
:root { --bg: #f6f7f9; --surface: #ffffff; --fg: #16202b; --muted: #5b6875; --line: #dde2e8;
  --accent: #1f5fbf; --accent-soft: #d6e3f7; --good: #1d7a4a; --warn: #a8610a; --bad: #b2332b;
  --chip-good: #dcf1e5; --chip-warn: #fbecd3; --chip-bad: #f8dcd9;
  --font-display: "Instrument Sans", "Inter", system-ui, sans-serif;
  --font-body: "Inter", system-ui, -apple-system, "Segoe UI", sans-serif;
  --font-data: "JetBrains Mono", ui-monospace, "SF Mono", Menlo, monospace; }
@media (prefers-color-scheme: dark) { :root:not([data-theme="light"]) {
  --bg: #0f141a; --surface: #161d25; --fg: #e5ebf1; --muted: #93a1af; --line: #2a3440;
  --accent: #6ea2ef; --accent-soft: #1d3355; --good: #5cc98d; --warn: #e8a64a; --bad: #ef7d73;
  --chip-good: #17382a; --chip-warn: #3d2c12; --chip-bad: #42201d; color-scheme: dark; } }
:root[data-theme="dark"] { --bg: #0f141a; --surface: #161d25; --fg: #e5ebf1; --muted: #93a1af; --line: #2a3440;
  --accent: #6ea2ef; --accent-soft: #1d3355; --good: #5cc98d; --warn: #e8a64a; --bad: #ef7d73;
  --chip-good: #17382a; --chip-warn: #3d2c12; --chip-bad: #42201d; color-scheme: dark; }
* { box-sizing: border-box; }
body { background: var(--bg); color: var(--fg); font-family: var(--font-body); font-size: 15px; line-height: 1.55;
  padding-left: max(16px, env(safe-area-inset-left, 0px)); padding-right: max(16px, env(safe-area-inset-right, 0px));
  padding-block: 32px 64px; margin: 0; }
main { max-width: 860px; margin: 0 auto; display: grid; gap: 40px; }
h1, h2 { font-family: var(--font-display); text-wrap: balance; margin: 0; letter-spacing: -0.01em; }
h1 { font-size: clamp(28px, 5vw, 38px); font-weight: 700; } h2 { font-size: 21px; font-weight: 600; }
p { margin: 0; max-width: 68ch; }
.eyebrow { font-family: var(--font-data); font-size: 12px; letter-spacing: 0.08em; text-transform: uppercase; color: var(--muted); }
header { display: grid; gap: 10px; } header .lede { color: var(--muted); }
.num { font-family: var(--font-data); font-variant-numeric: tabular-nums; }
.strip { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 1px; background: var(--surface); border: 1px solid var(--line); border-radius: 10px; overflow: hidden; }
.strip > div { background: var(--surface); box-shadow: 1px 0 0 var(--line), 0 1px 0 var(--line), 1px 1px 0 var(--line); padding: 16px; display: grid; gap: 4px; align-content: start; }
.strip .big { font-family: var(--font-display); font-size: 28px; font-weight: 600; font-variant-numeric: tabular-nums; }
.strip .lbl { font-size: 13px; color: var(--muted); }
@media (max-width: 640px) { .strip { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
section { display: grid; gap: 14px; }
section > .head { display: flex; flex-wrap: wrap; align-items: baseline; gap: 8px 14px; border-top: 1px solid var(--line); padding-top: 18px; }
.src { font-size: 12.5px; color: var(--muted); }
ul.points { margin: 0; padding-left: 20px; display: grid; gap: 6px; max-width: 72ch; }
.tablewrap { overflow-x: auto; border: 1px solid var(--line); border-radius: 8px; background: var(--surface); }
table { border-collapse: collapse; width: 100%; font-size: 14px; }
th, td { text-align: left; padding: 9px 12px; border-bottom: 1px solid var(--line); white-space: nowrap; }
tr:last-child td { border-bottom: 0; }
th { font-weight: 600; font-size: 12.5px; color: var(--muted); background: var(--bg); }
td.r, th.r { text-align: right; font-family: var(--font-data); font-variant-numeric: tabular-nums; }
.best { color: var(--good); font-weight: 600; }
.chip { display: inline-block; font-size: 12px; font-weight: 600; padding: 2px 9px; border-radius: 999px; white-space: nowrap; }
.chip.good { background: var(--chip-good); color: var(--good); } .chip.warn { background: var(--chip-warn); color: var(--warn); }
.chip.bad { background: var(--chip-bad); color: var(--bad); } .chip.info { background: var(--accent-soft); color: var(--accent); }
.chart { background: var(--surface); border: 1px solid var(--line); border-radius: 8px; padding: 14px 12px 8px; overflow-x: auto; }
.chart svg { display: block; width: 100%; min-width: 520px; height: auto; }
.legend { display: flex; flex-wrap: wrap; gap: 6px 16px; font-size: 12.5px; color: var(--muted); padding: 4px 4px 6px; }
.legend i { display: inline-block; width: 10px; height: 10px; border-radius: 2px; margin-right: 6px; vertical-align: -1px; }
.todo { display: grid; gap: 10px; }
.todo div { display: grid; grid-template-columns: auto minmax(0, 1fr); gap: 12px; align-items: start; background: var(--surface); border: 1px solid var(--line); border-radius: 8px; padding: 12px 14px; }
footer { color: var(--muted); font-size: 12.5px; border-top: 1px solid var(--line); padding-top: 14px; }
</style></head><body>
"""

CHART_JS = """(function () {
  var NS = "http://www.w3.org/2000/svg";
  function el(n, a, t) { var e = document.createElementNS(NS, n); for (var k in a) e.setAttribute(k, a[k]); if (t != null) e.textContent = t; return e; }
  function scale(max) {
    var step = [1, 2, 5, 10, 20, 25, 50, 100, 200, 250, 500, 1000].find(function (s) { return max / s <= 5; }) || 1000;
    var top = Math.max(step, Math.ceil(max / step) * step), ticks = [];
    for (var v = 0; v <= top; v += step) ticks.push(v);
    return { top: top * 1.12, ticks: ticks };
  }
  function chart(id, labels, series, marker) {
    var svg = document.getElementById(id); if (!svg || !labels.length) return;
    var vb = svg.viewBox.baseVal, W = vb.width, H = vb.height, L = 36, R = 8, T = 10, B = 28, pw = W - L - R, ph = H - T - B;
    var totals = labels.map(function (_, i) { return series.reduce(function (s, x) { return s + x.values[i]; }, 0); });
    var sc = scale(Math.max.apply(null, totals.concat([1]))), slot = pw / labels.length, bw = slot * 0.62;
    function y(v) { return T + ph - (v / sc.top) * ph; }
    sc.ticks.forEach(function (t) {
      svg.appendChild(el("line", { x1: L, x2: W - R, y1: y(t), y2: y(t), stroke: "var(--line)", "stroke-width": 1 }));
      svg.appendChild(el("text", { x: L - 6, y: y(t) + 4, "text-anchor": "end", "font-size": 11, fill: "var(--muted)", "font-family": "var(--font-data)" }, t));
    });
    if (marker != null) { var mx = L + slot * marker; svg.appendChild(el("line", { x1: mx, x2: mx, y1: T, y2: T + ph, stroke: "var(--muted)", "stroke-width": 1, "stroke-dasharray": "4 4" })); }
    labels.forEach(function (lab, i) {
      var x = L + slot * i + (slot - bw) / 2, base = 0;
      series.forEach(function (s) { var v = s.values[i]; if (v > 0) svg.appendChild(el("rect", { x: x, y: y(base + v), width: bw, height: y(base) - y(base + v), fill: s.color, rx: 1.5 })); base += v; });
      svg.appendChild(el("text", { x: x + bw / 2, y: y(base) - 4, "text-anchor": "middle", "font-size": 10.5, fill: "var(--fg)", "font-family": "var(--font-data)" }, base));
      svg.appendChild(el("text", { x: x + bw / 2, y: H - 9, "text-anchor": "middle", "font-size": 10.5, fill: "var(--muted)", "font-family": "var(--font-data)" }, lab));
    });
  }
  chart("visitors", D.days, [{ values: D.fb, color: "var(--accent)" }, { values: D.other, color: "var(--accent-soft)" }], null);
  chart("downloads", D.dl_days, [{ values: D.dl, color: "var(--accent)" }], D.marker);
})();"""


# ---- Everything below talks to the network; the tests stop above this line.

def site_query(start, end, host):
    day = f"toDate(toTimeZone(timestamp, '{wn.TIME_ZONE}'))"
    return day, f"properties.$host = '{host}' AND {day} >= toDate('{start}') AND {day} <= toDate('{end}')"


def posthog_rows(sql):
    return [(datetime.date.fromisoformat(r[0]), *r[1:]) for r in wn.posthog(sql + " LIMIT 50000")]


def fetch_visitors(start, end, host):
    """site_days rows for `host`: one per visitor and New York day."""
    day, site = site_query(start, end, host)
    return posthog_rows(f"SELECT toString({day}) d, toString(person_id), argMin(properties.utm_source, timestamp), "
                        f"argMin(properties.utm_campaign, timestamp), argMin(properties.$referring_domain, timestamp) "
                        f"FROM events WHERE event = '$pageview' AND {site} GROUP BY d, person_id")


def fetch_sp_site(start, end):
    """soundcheckplayer.app from PostHog (Owned Sites, read only): visitors per day, sources, the Facebook post's
    visitors and the beta button and form events (beta_clicks)."""
    days = [start + datetime.timedelta(days=i) for i in range((end - start).days + 1)]
    window = wn.Window(start, end)
    visitors = fetch_visitors(start, end, wn.SP_SITE)
    day, site = site_query(start, end, wn.SP_SITE)
    events = posthog_rows(f"SELECT toString({day}), event, coalesce(toString(properties.destination), '') FROM events "
                          f"WHERE event IN ('join_beta_clicked', 'signup_submit') AND {site}")
    return {"daily": site_days(visitors, days, wn.SP_SITE), "sources": site_sources(visitors, window, wn.SP_SITE),
            "campaign": SP_CAMPAIGN, "campaign_visitors": campaign_visitors(visitors, window, SP_CAMPAIGN),
            "beta": beta_clicks(events, window)}


def fetch_site(start, end):
    day, site = site_query(start, end, wn.SITE)
    span = f"{day} >= toDate('{start}') AND {day} <= toDate('{end}')"
    visitors = fetch_visitors(start, end, wn.SITE)
    clicks = posthog_rows(f"SELECT toString({day}), toString(uuid) FROM events WHERE {site} AND {wn.APP_STORE_CLICK}")
    usage = [tuple(r) for r in wn.posthog(f"SELECT event, distinct_id, {wn.ENVIRONMENT} FROM events "
                                          f"WHERE {wn.APP_EVENTS} AND {span} LIMIT 50000")]
    return visitors, clicks, usage


def fetch_site_weeks(start, end):
    """site_days rows for week_rows: one per visitor and Monday-to-Sunday week, from `start` to `end`."""
    day = f"toDate(toTimeZone(timestamp, '{wn.TIME_ZONE}'))"
    site = f"properties.$host = '{wn.SITE}' AND {day} >= toDate('{start}') AND {day} <= toDate('{end}')"
    return [(datetime.date.fromisoformat(r[0]), *r[1:]) for r in wn.posthog(
        f"SELECT toString(greatest(toMonday({day}), toDate('{start}'))) w, toString(person_id), "
        f"argMin(properties.utm_source, timestamp), argMin(properties.utm_campaign, timestamp), "
        f"argMin(properties.$referring_domain, timestamp) FROM events WHERE event = '$pageview' AND {site} "
        f"GROUP BY w, person_id LIMIT 50000")]


def gsc_token(key):
    """A Search Console access token for the service account in `key` (its JSON key file, parsed): a JWT signed
    RS256 by `openssl` (as ci_profile.py signs Apple's), traded at Google's token endpoint. The private key reaches
    openssl through a pipe, never the disk, and neither it nor the token is printed."""
    import base64, subprocess, time, urllib.parse, urllib.request

    def b64url(raw):
        return base64.urlsafe_b64encode(raw).rstrip(b"=").decode()

    header, claims = gsc_jwt_parts(key["client_email"], int(time.time()))
    signing_input = b64url(json.dumps(header).encode()) + "." + b64url(json.dumps(claims).encode())
    read, write = os.pipe()
    try:
        with os.fdopen(write, "w") as pipe:
            pipe.write(key["private_key"])
        signature = subprocess.run(["openssl", "dgst", "-sha256", "-sign", f"/dev/fd/{read}"],
                                   input=signing_input.encode(), capture_output=True, check=True,
                                   pass_fds=(read,)).stdout
    finally:
        os.close(read)
    body = urllib.parse.urlencode({"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
                                   "assertion": signing_input + "." + b64url(signature)}).encode()
    with urllib.request.urlopen(urllib.request.Request(GSC_TOKEN_URL, data=body), timeout=60) as r:
        return json.load(r)["access_token"]


def fetch_search(today):
    """search_summary for each of SEARCH_SITES from the Search Console API, read only, with the service account key
    in GSC_SERVICE_ACCOUNT_JSON (Doppler). A site Google refuses gets {"site", "error"}; a missing key or a failed
    token raises, and collect leaves the section "not read"."""
    import urllib.parse, urllib.request
    key = json.loads(os.environ["GSC_SERVICE_ACCOUNT_JSON"])
    headers = {"Authorization": "Bearer " + gsc_token(key), "Content-Type": "application/json"}
    window, before = search_windows(today)

    def query(site, w, dimensions, rows=1):
        url = ("https://www.googleapis.com/webmasters/v3/sites/"
               + urllib.parse.quote(f"sc-domain:{site}", safe="") + "/searchAnalytics/query")
        body = {"startDate": w.start.isoformat(), "endDate": w.end.isoformat(), "dimensions": dimensions,
                "rowLimit": rows}
        request = urllib.request.Request(url, data=json.dumps(body).encode(), headers=headers)
        with urllib.request.urlopen(request, timeout=60) as r:
            return json.load(r)

    out = []
    for site in SEARCH_SITES:
        try:
            out.append(search_summary(site, today, query(site, window, []), query(site, before, []),
                                      query(site, window, ["query"], 1000)))
        except Exception as e:
            print(f"Google Search, {site} not read: {type(e).__name__} {getattr(e, 'code', '')}".rstrip(),
                  file=sys.stderr)
            out.append({"site": site, "error": type(e).__name__})
    return out


def sales_reports(start, end):
    """wn.fetch_sales_reports, keeping each published day in DIR/sales/<day>.txt: Apple doesn't change a daily report
    once it's out, so each is fetched once, and the folder keeps them past the year Apple serves them for."""
    import asc_stats
    folder = os.path.join(DIR, "sales")
    os.makedirs(folder, mode=0o700, exist_ok=True)
    reports, day = {}, start
    while day <= end:
        path = os.path.join(folder, f"{day.isoformat()}.txt")
        if os.path.exists(path):
            with open(path) as f:
                reports[day.isoformat()] = f.read()
        else:
            text = asc_stats.sales_report(day.isoformat())
            if text is not None:
                with open(os.open(path + ".part", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
                    f.write(text)
                os.replace(path + ".part", path)
                reports[day.isoformat()] = text
        day += datetime.timedelta(days=1)
    return reports


def fetch_download_sources(start):
    """First-time downloads per day and Source Type from `start` (ISO) on: asc_campaigns.py's read of Apple's App
    Downloads Detailed report, through its ONGOING request (never made here). Inside asc_stats.asc_key()."""
    import asc_campaigns as ac
    request_id = ac.ongoing_request(create=False)
    if request_id is None:
        raise LookupError("no ONGOING analytics report request")
    return [r for r in ac.source_rows(ac.first_by_source(ac.report_texts(request_id))) if r["date"] >= start]


def read_download_sources(start, fetch=None):
    """fetch_download_sources, or None when it fails, so the section says "not read" and collect carries on. An HTTP
    error from App Store Connect is a SystemExit (ci_profile.call), so that is caught too."""
    try:
        return (fetch or fetch_download_sources)(start)
    except (Exception, SystemExit) as e:
        print(f"Download sources not read: {type(e).__name__}", file=sys.stderr)
        return None


CHATWOOT = "https://chatwoot.ericdahl.dev"


def fetch_support(start):
    """support_summary from Chatwoot's API, read only (GET). The token is CHATWOOT_API_ACCESS_TOKEN, from Infisical
    when it isn't set. Reads pages, newest activity first, until a page's threads all went quiet before `start`;
    a thread still open is never that old for long, since `waiting` covers only threads not resolved."""
    import urllib.request
    wn.load_secrets(["CHATWOOT_API_ACCESS_TOKEN"])
    headers = {"api_access_token": os.environ["CHATWOOT_API_ACCESS_TOKEN"]}

    def get(path):
        with urllib.request.urlopen(urllib.request.Request(CHATWOOT + path, headers=headers), timeout=60) as r:
            return json.load(r)

    base = f'/api/v1/accounts/{get("/api/v1/profile")["account_id"]}'
    inboxes = {i["id"]: i["name"] for i in get(base + "/inboxes")["payload"]}
    conversations, page = [], 1
    while True:
        batch = get(f"{base}/conversations?status=all&sort_by=last_activity_at_desc&page={page}")["data"]["payload"]
        conversations += batch
        if not batch or all(c["last_activity_at"] < start.timestamp() for c in batch) or page >= 20:
            break
        page += 1
    wanted = [c for c in conversations if (inboxes.get(c["inbox_id"]) or "").startswith(SUPPORT_APPS)
              and (c["status"] != "resolved" or c["created_at"] >= start.timestamp())]
    messages = {c["id"]: get(f'{base}/conversations/{c["id"]}/messages')["payload"] for c in wanted}
    return support_summary(conversations, messages, inboxes, start)


GLITCHTIP = "https://errors.ericdahl.dev/api/0/projects/ericdahldev"


def fetch_glitchtip(since, previous):
    """glitchtip_summary from GlitchTip's API, read only (GET), or None when GLITCHTIP_API_TOKEN isn't set."""
    import urllib.request
    if not os.environ.get("GLITCHTIP_API_TOKEN"):
        return None
    headers = {"Authorization": "Bearer " + os.environ["GLITCHTIP_API_TOKEN"]}

    def issues(project, query):
        url = f"{GLITCHTIP}/{project}/issues/?{query}"
        with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=60) as r:
            return json.load(r)

    return glitchtip_summary(issues("showrecorder", "sort=-last_seen&query="),
                             issues("showrecorder-web", "query=is:unresolved"), previous, since,
                             datetime.datetime.now(datetime.timezone.utc))


META_ADS = "https://graph.facebook.com/v23.0"
META_ACCOUNT = "act_28466173"


def fetch_meta_ads(today, previous):
    """ads.json from Meta's Marketing API, read only (GET), or None when META_ADS_TOKEN_READ isn't set. The current
    campaign is the one whose ad sets' dates include today, else the one that started last.
    A tag is the utm_campaign in the ad's link; an ad whose link can't be read keeps its tag from `previous`."""
    import re, urllib.parse, urllib.request
    if not os.environ.get("META_ADS_TOKEN_READ"):
        return None
    headers = {"Authorization": "Bearer " + os.environ["META_ADS_TOKEN_READ"]}

    def get(path, **query):
        url = f"{META_ADS}/{path}?{urllib.parse.urlencode(query)}"
        with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=60) as r:
            page = json.load(r)
        if page.get("paging", {}).get("next"):  # a partial read would pick the wrong campaign; keep the old file
            raise RuntimeError("more pages")
        return page["data"]

    by_campaign = {}
    for a in get(f"{META_ACCOUNT}/adsets", fields="campaign_id,start_time,end_time,lifetime_budget", limit=500):
        by_campaign.setdefault(a["campaign_id"], []).append(a)

    def window(campaign):
        sets = by_campaign[campaign]
        return min(a["start_time"][:10] for a in sets), max((a["end_time"][:10] for a in sets if "end_time" in a), default="")

    # Old ads keep reading ACTIVE long after they end, so the status says nothing: the campaign is the one running
    # today. An ad set with no end date never counts, so it can only win by starting last.
    now = [c for c in by_campaign if window(c)[0] <= today.isoformat() <= window(c)[1]]
    campaign = max(now or by_campaign, key=lambda c: window(c)[0])
    adsets = by_campaign[campaign]
    start, ends = window(campaign)
    ads = get(f"{campaign}/ads", fields="name,creative{url_tags,object_story_spec,asset_feed_spec}",
              limit=100)
    insights = {i["ad_id"]: i for i in get(
        f"{campaign}/insights", level="ad", fields="ad_id,spend,impressions,reach,inline_link_clicks", limit=100,
        time_range=json.dumps({"since": start, "until": today.isoformat()}))}
    old_tags = {a["name"]: a["tag"] for a in (previous or {}).get("ads", [])}
    rows = []
    for ad in ads:
        found = re.search(r"utm_campaign=([\w-]+)", json.dumps(ad.get("creative", {})))
        i = insights.get(ad["id"], {})
        rows.append({"name": ad["name"], "tag": found.group(1) if found else old_tags.get(ad["name"], ""),
                     "spent": float(i.get("spend", 0)), "impressions": int(i.get("impressions", 0)),
                     "reach": int(i.get("reach", 0)), "clicks": int(i.get("inline_link_clicks", 0)), "ends": ends})
    spent, clicks = sum(r["spent"] for r in rows), sum(r["clicks"] for r in rows)
    first, last = datetime.date.fromisoformat(start), today
    span = f"{first:%b} {first.day} – " + (f"{last.day}" if first.month == last.month else f"{last:%b} {last.day}")
    return {
        "read_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M+00:00"),
        "range": f"{span}, {last.year}", "start": start,
        "budget": sum(int(a.get("lifetime_budget", 0)) for a in adsets) // 100, "ads": rows,
        "notices": [f"${spent:,.2f} spent so far for {clicks} link clicks" + (f", about ${spent / clicks:,.2f} a click." if clicks else ".")]}


REPO = "ericdahl-dev/ShowRecorder"
REPOS = (REPO, "ericdahl-dev/SoundcheckPlayer", "ericdahl-dev/ShowKit")  # the Engineering table's rows


def gh(*args):
    import subprocess
    return json.loads(subprocess.run(["gh", *args], check=True, capture_output=True, text=True).stdout or "null")


def fetch_repo(repo, since):
    """repo_summary from `gh` (signed in), read only: CI on main, PRs merged since `since` (a date), open counts."""
    runs = gh("run", "list", "--repo", repo, "--branch", "main", "--limit", "20", "--json",
              "workflowName,conclusion,status,createdAt,displayTitle,url")
    merged = gh("pr", "list", "--repo", repo, "--state", "merged", "--search", f"merged:>={since.isoformat()}",
                "--limit", "200", "--json", "number,title,mergedAt")
    prs = gh("pr", "list", "--repo", repo, "--state", "open", "--limit", "200", "--json", "number")
    issues = gh("issue", "list", "--repo", repo, "--state", "open", "--limit", "1000", "--json", "number")
    return repo_summary(repo, runs, merged, len(prs), len(issues))


def fetch_engineering():
    """engineering_summary from the `gh` CLI (signed in), read only: main and the newest release/* branch."""

    refs = gh("api", f"repos/{REPO}/git/matching-refs/heads/release/") or []
    releases = sorted((r["ref"].removeprefix("refs/heads/") for r in refs),
                      key=lambda b: [int(p) if p.isdigit() else 0 for p in b.split("/")[-1].split(".")])
    branches = ["main"] + releases[-1:]
    fields = "workflowName,conclusion,status,createdAt,displayTitle,url"
    runs = {b: gh("run", "list", "--repo", REPO, "--branch", b, "--limit", "20", "--json", fields) for b in branches}
    uploads = gh("run", "list", "--repo", REPO, "--workflow", "release.yml", "--limit", "3", "--json",
                 "headBranch,conclusion,status,createdAt")
    prs = gh("pr", "list", "--repo", REPO, "--state", "open", "--json", "number,title,createdAt,isDraft")
    bugs = gh("issue", "list", "--repo", REPO, "--state", "open", "--label", "bug", "--limit", "50", "--json",
              "number,title,createdAt,labels")
    issues = gh("issue", "list", "--repo", REPO, "--state", "open", "--limit", "1000", "--json", "number")
    return engineering_summary(runs, uploads, prs, bugs, len(issues))


def beta_reviews(get, app_id):
    """The newest build of the newest version on each platform: Beta App Review and processing state, and its
    installs and sessions from betaBuildUsages (None when Apple gives none). `get` returns None on an error."""
    newest = get("/builds", {"filter[app]": app_id, "sort": "-uploadedDate", "limit": 1,
                             "include": "preReleaseVersion"}) or {"data": []}
    pre = {i["id"]: i["attributes"]["version"] for i in newest.get("included", [])}
    version = pre.get(newest["data"][0]["relationships"]["preReleaseVersion"]["data"]["id"]) if newest["data"] else None
    reviews = []
    for platform in ("IOS", "MAC_OS"):
        builds = (get("/builds", {"filter[app]": app_id, "filter[preReleaseVersion.version]": version,
                                  "filter[preReleaseVersion.platform]": platform, "sort": "-uploadedDate",
                                  "limit": 1}) or {}).get("data", [])
        if builds:
            b = builds[0]
            sub = (get(f"/builds/{b['id']}/betaAppReviewSubmission") or {}).get("data")
            usage = usage_totals(get(f"/builds/{b['id']}/metrics/betaBuildUsages")) or {}
            reviews.append({"version": version, "build": b["attributes"]["version"], "platform": platform,
                            "review": sub["attributes"].get("betaReviewState") if sub else "NOT_SUBMITTED",
                            "processing": b["attributes"]["processingState"],
                            "installs": usage.get("installs"), "sessions": usage.get("sessions")})
    return reviews


SP_APP_ID = "6841945879"  # SoundcheckPlayer in App Store Connect (dev.ericdahl.SoundcheckPlayer)


def fetch_sp_testflight(get):
    """SoundcheckPlayer's TestFlight, read only: its builds (beta_reviews), the external groups with their testers,
    and wn.testflight_now's totals (testers, installed, public link views and accepts, Apple's last 7 days)."""
    groups = (get(f"/apps/{SP_APP_ID}/betaGroups", {"limit": 50}) or {}).get("data")
    if groups is None:
        return None
    counts = {g["id"]: len((get(f"/betaGroups/{g['id']}/betaTesters", {"limit": 200}) or {}).get("data", []))
              for g in groups if not g["attributes"].get("isInternalGroup")}
    testers = (get("/betaTesters", {"filter[apps]": SP_APP_ID, "limit": 200}) or {}).get("data", [])
    public = next((g for g in groups if g["attributes"].get("publicLinkEnabled")), None)
    link = get(f"/betaGroups/{public['id']}/metrics/publicLinkUsages") if public else None
    usage = get(f"/apps/{SP_APP_ID}/metrics/betaTesterUsages",
                {"period": "P7D", "groupBy": "betaTesters", "limit": 200}) or {}
    now = wn.testflight_now(testers, groups, link, usage)
    return {"beta_review": beta_reviews(get, SP_APP_ID), "external": external_groups(groups, counts),
            **{k: now[k] for k in ("testers", "installed", "link_views", "link_accepted", "sessions", "crashes",
                                   "feedback")}}


def collect(today):
    import asc_stats, ci_profile

    def get(path, query=None):
        try:
            return ci_profile.call("GET", path, query=query)
        except (Exception, SystemExit):  # Apple says 404 for a build with no diagnostics
            return None

    site_start = today - datetime.timedelta(days=DAYS)
    site_days_ = [site_start + datetime.timedelta(days=i) for i in range(DAYS + 1)]
    visitors, clicks, usage = fetch_site(site_start, today)
    window = wn.Window(site_start, today)
    out = {"collected_at": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="minutes"),
           "today": today.isoformat(),
           "site": {"daily": site_days(visitors, site_days_), "sources": site_sources(visitors, window),
                    "app_store_clicks": sum(1 for d, _ in clicks if wn.in_window(d, window))},
           "usage": usage_table(usage)}
    try:  # a Chatwoot outage leaves the section "not read" rather than losing the rest
        from zoneinfo import ZoneInfo
        out["support"] = fetch_support(datetime.datetime.combine(site_start, datetime.time(), ZoneInfo(TIME_ZONE)))
    except Exception as e:
        print(f"Chatwoot not read: {type(e).__name__}", file=sys.stderr)
        out["support"] = None
    try:
        out["engineering"] = fetch_engineering()
    except Exception as e:
        print(f"GitHub not read: {type(e).__name__}", file=sys.stderr)
        out["engineering"] = None
    out["repos"] = []
    for repo in REPOS:
        try:
            out["repos"].append(fetch_repo(repo, site_start))
        except Exception as e:
            print(f"GitHub, {repo} not read: {type(e).__name__}", file=sys.stderr)
            out["repos"].append({"repo": repo, "error": type(e).__name__})
    try:
        out["sp_site"] = fetch_sp_site(site_start, today)
    except (Exception, SystemExit) as e:
        print(f"SoundcheckPlayer site not read: {type(e).__name__}", file=sys.stderr)
        out["sp_site"] = None
    try:
        out["search"] = fetch_search(today)
    except (Exception, SystemExit) as e:
        print(f"Google Search not read: {type(e).__name__}", file=sys.stderr)
        out["search"] = None

    wn.load_asc_secrets()
    mine = {e.strip().lower() for e in os.environ.get("MINE", "").split(",") if e.strip()}
    store_span = [today - datetime.timedelta(days=back) for back in range(2 * DAYS, 0, -1)]
    with asc_stats.asc_key():
        app_id, sku = asc_stats.app_ids()
        reports = sales_reports(min(store_span[0], wn.LAUNCH), store_span[-1])
        rates = wn.usd_rates()
        daily, total = store_days(reports, store_span, app_id, sku, rates)
        weeks = week_windows(today)
        if weeks:
            out["weeks"] = week_rows(fetch_site_weeks(weeks[0].start, weeks[-1].end), reports, weeks, app_id, sku, rates)
        shown = total["report_days"] if total else []
        summary = asc_stats.summarize({d: reports[d] for d in shown}, app_id, sku)
        out["store"] = {"daily": daily, "total": total, "first": shown[0] if shown else None,
                        "last": shown[-1] if shown else None,
                        "redownloads": summary.units["redownloads"], "updates": summary.units["updates"],
                        "countries": dict(summary.downloads_by_country.most_common(8))}
        out["download_sources"] = read_download_sources(store_span[0].isoformat())

        versions = get(f"/apps/{app_id}/appStoreVersions", {"limit": 8}) or {"data": []}
        store_versions = [{"platform": v["attributes"]["platform"], "version": v["attributes"]["versionString"],
                           "state": v["attributes"]["appStoreState"]} for v in versions["data"]]
        reviews = beta_reviews(get, app_id)
        try:
            out["sp_testflight"] = fetch_sp_testflight(get)
        except Exception as e:
            print(f"SoundcheckPlayer TestFlight not read: {type(e).__name__}", file=sys.stderr)
            out["sp_testflight"] = None
        testers = (get("/betaTesters", {"filter[apps]": app_id, "limit": 200}) or {}).get("data", [])
        written = (get(f"/apps/{app_id}/customerReviews", {"sort": "-createdDate", "limit": 10}) or {}).get("data", [])
        feedback = get(f"/apps/{app_id}/betaFeedbackScreenshotSubmissions",
                       {"limit": 100, "sort": "-createdDate", "include": "tester,build"}) or {}
        own, others = split_feedback(feedback, mine)
        crashes = (get(f"/apps/{app_id}/betaFeedbackCrashSubmissions", {"limit": 50}) or {}).get("data", [])
        diagnostics = []
        for v in [v for v in store_versions if v["platform"] == "IOS" and v["state"] == "READY_FOR_SALE"][:3]:
            builds = (get("/builds", {"filter[app]": app_id, "filter[preReleaseVersion.version]": v["version"],
                                      "filter[preReleaseVersion.platform]": "IOS", "sort": "-uploadedDate",
                                      "limit": 1}) or {}).get("data", [])
            found = get(f"/builds/{builds[0]['id']}/diagnosticSignatures", {"limit": 20}) if builds else None
            diagnostics.append({"version": v["version"], "signatures": None if found is None else [
                {"type": s["attributes"].get("diagnosticType"), "weight": s["attributes"].get("weight"),
                 "signature": (s["attributes"].get("signature") or "")[:120]} for s in found.get("data", [])]})
        out["testflight"] = {
            "store_versions": store_versions, "beta_review": reviews,
            "testers": dict(collections.Counter(t["attributes"].get("state", "?").lower() for t in testers)),
            "reviews": [{"date": r["attributes"]["createdDate"][:10], "rating": r["attributes"]["rating"]}
                        for r in written],
            "feedback": {"total": len(feedback.get("data", [])), "mine": own, "others": others},
            "crashes": len(crashes), "diagnostics": diagnostics}
    return out


def load(name):
    path = os.path.join(DIR, name)
    if not os.path.exists(path):
        return None
    with open(path) as f:
        return json.load(f)


def main():
    command = sys.argv[1] if len(sys.argv) > 1 else ""
    os.makedirs(DIR, mode=0o700, exist_ok=True)
    if command == "collect":
        today = datetime.date.fromisoformat(os.environ["TODAY"]) if os.environ.get("TODAY") else datetime.date.today()
        numbers = collect(today)
        with open(os.path.join(DIR, "numbers.json"), "w") as f:
            json.dump(numbers, f, indent=1)
        total = numbers["store"]["total"] or {}
        print(f"wrote {DIR}/numbers.json: {total.get('downloads')} downloads "
              f"{numbers['store']['first']}..{numbers['store']['last']}, "
              f"review {[(r['platform'], r['review']) for r in numbers['testflight']['beta_review']]}")
        since = datetime.datetime.combine(today - datetime.timedelta(days=DAYS), datetime.time(),
                                          datetime.timezone.utc)
        try:
            errors = fetch_glitchtip(since, load("glitchtip.json"))
        except Exception as error:  # the old file stays; the page shows when it was read
            errors = None
            print(f"GlitchTip not read ({type(error).__name__}); glitchtip.json kept.", file=sys.stderr)
        if errors is not None:
            with open(os.path.join(DIR, "glitchtip.json"), "w") as f:
                json.dump(errors, f, indent=1)
            print(f"wrote {DIR}/glitchtip.json: {len(errors['app'])} app, {len(errors['web'])} website issues")
        try:
            ads = fetch_meta_ads(today, load("ads.json"))
        except Exception as error:  # the old file stays; the page shows when it was read
            ads = None
            print(f"Meta ads not read ({type(error).__name__}); ads.json kept.", file=sys.stderr)
        if ads is not None:
            with open(os.path.join(DIR, "ads.json"), "w") as f:
                json.dump(ads, f, indent=1)
            print(f"wrote {DIR}/ads.json: {len(ads['ads'])} ads")
    elif command == "render":
        parts = load("numbers.json"), load("ads.json"), load("glitchtip.json"), load("notes.json"), load("apple_ads.json")
        path = os.path.join(DIR, "showrecorder-numbers.html")
        with open(path, "w") as f:
            f.write(render(*parts))
        with open(os.path.join(DIR, "showrecorder-numbers.json"), "w") as f:
            json.dump(bundle(*parts), f, indent=1)
        print(f"wrote {path} and showrecorder-numbers.json")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
