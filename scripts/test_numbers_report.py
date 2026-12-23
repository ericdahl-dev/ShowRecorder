#!/usr/bin/env python3
"""Tests for numbers_report.py: the numbers it collects and the page it renders. No network, no keys.
Run: python3 scripts/test_numbers_report.py"""
import datetime, json, os, sys, unittest

sys.dont_write_bytecode = True  # scripts/__pycache__ is tracked; running the tests mustn't change it

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numbers_report as nr
import weekly_numbers as wn
from test_asc_stats import report

D = datetime.date


class SiteTests(unittest.TestCase):
    ROWS = [
        (D(2026, 11, 10), "a", "facebook", "fbad-x32", ""),
        (D(2026, 11, 10), "b", "", "", "m.facebook.com"),
        (D(2026, 11, 10), "c", "", "", "chatgpt.com"),
        (D(2026, 11, 11), "a", "", "", ""),
        (D(2026, 11, 11), "d", "facebook", "x32-group-app", ""),
    ]

    def test_counts_visitors_and_facebook_visitors_per_day(self):
        days = nr.site_days(self.ROWS, [D(2026, 11, 9), D(2026, 11, 10), D(2026, 11, 11)])
        self.assertEqual(days, [{"day": "2026-11-09", "visitors": 0, "facebook": 0},
                                {"day": "2026-11-10", "visitors": 3, "facebook": 2},
                                {"day": "2026-11-11", "visitors": 2, "facebook": 1}])

    def test_counts_each_visitor_once_by_their_first_source_and_campaign(self):
        sources = nr.site_sources(self.ROWS, wn.Window(D(2026, 11, 10), D(2026, 11, 11)))
        self.assertEqual(sources, [{"source": "ChatGPT", "campaign": "", "visitors": 1},
                                   {"source": "Facebook", "campaign": "", "visitors": 1},
                                   {"source": "Facebook", "campaign": "fbad-x32", "visitors": 1},
                                   {"source": "Facebook", "campaign": "x32-group-app", "visitors": 1}])


class SoundcheckPlayerSiteTests(unittest.TestCase):
    ROWS = [
        (D(2026, 12, 3), "a", "facebook", "xr18-group-beta", ""),
        (D(2026, 12, 3), "b", "", "", "soundcheckplayer.app"),
        (D(2026, 12, 3), "c", "", "", "www.google.com"),
        (D(2026, 12, 4), "a", "facebook", "xr18-group-beta", ""),
        (D(2026, 12, 4), "d", "facebook", "xr18-group-beta", ""),
        (D(2026, 12, 4), "e", "reddit", "sp-launch", ""),
    ]
    WINDOW = wn.Window(D(2026, 12, 3), D(2026, 12, 4))

    def test_its_own_site_as_a_referrer_is_direct(self):
        sources = nr.site_sources(self.ROWS, self.WINDOW, wn.SP_SITE)
        self.assertIn({"source": "Direct", "campaign": "", "visitors": 1}, sources)
        self.assertIn({"source": "Facebook", "campaign": "xr18-group-beta", "visitors": 2}, sources)
        days = nr.site_days(self.ROWS, [D(2026, 12, 3), D(2026, 12, 4)], wn.SP_SITE)
        self.assertEqual([d["visitors"] for d in days], [3, 3])

    def test_counts_visitors_tagged_with_a_campaign_once_each(self):
        self.assertEqual(nr.campaign_visitors(self.ROWS, self.WINDOW, "xr18-group-beta"), 2)
        self.assertEqual(nr.campaign_visitors(self.ROWS, wn.Window(D(2026, 12, 4), D(2026, 12, 4)), "sp-launch"), 1)
        self.assertEqual(nr.campaign_visitors(self.ROWS, self.WINDOW, "nothing"), 0)

    def test_counts_get_the_beta_taps_by_destination_and_form_sign_ups(self):
        events = [(D(2026, 12, 3), "join_beta_clicked", "testflight"), (D(2026, 12, 3), "join_beta_clicked", "testflight"),
                  (D(2026, 12, 4), "join_beta_clicked", "signup"), (D(2026, 12, 4), "signup_submit", ""),
                  (D(2026, 11, 1), "join_beta_clicked", "testflight")]
        self.assertEqual(nr.beta_clicks(events, self.WINDOW), {"testflight": 2, "signup": 1, "signups": 1})


class UsageTests(unittest.TestCase):
    def test_counts_people_and_times_without_internal_installs(self):
        eric = next(iter(wn.INTERNAL_INSTALLS))
        rows = [("take_started", "x"), ("take_started", "x"), ("take_started", "y"), ("app_opened", "x"),
                ("take_started", eric)]
        unknown = wn.UNKNOWN_SOURCE
        self.assertEqual(nr.usage_table(rows), [{"event": "take_started", "source": unknown, "people": 2, "times": 3},
                                                {"event": "app_opened", "source": unknown, "people": 1, "times": 1}])

    def test_splits_each_event_by_source(self):
        rows = [("take_started", "a", "testflight"), ("take_started", "b", "appstore"),
                ("take_started", "c", "appstore"), ("app_opened", "a", "testflight")]
        self.assertEqual(nr.usage_table(rows), [
            {"event": "take_started", "source": "App Store", "people": 2, "times": 2},
            {"event": "take_started", "source": "TestFlight", "people": 1, "times": 1},
            {"event": "app_opened", "source": "TestFlight", "people": 1, "times": 1}])


class StoreTests(unittest.TestCase):
    def test_gives_each_published_day_and_the_total(self):
        pro = {"Product Type Identifier": "IA1", "SKU": "pro", "Parent Identifier": "showrecorder",
               "Developer Proceeds": "3.50", "Apple Identifier": "proid"}
        reports = {"2026-11-14": report({"Product Type Identifier": "1", "Units": "4"}, pro),
                   "2026-11-15": report({"Product Type Identifier": "1F", "Units": "2"})}
        days = [D(2026, 11, 13), D(2026, 11, 14), D(2026, 11, 15)]
        daily, total = nr.store_days(reports, days, "app", "showrecorder", {"USD": 1})
        _, last_day = nr.store_days(reports, days, "app", "showrecorder", {"USD": 1}, total_days=1)
        self.assertEqual(last_day["report_days"], ["2026-11-15"])
        self.assertEqual([(r["day"], r["downloads"], r["pro"], r["proceeds_usd"]) for r in daily],
                         [("2026-11-14", 4, 1, 3.5), ("2026-11-15", 2, 0, 0.0)])
        self.assertEqual((total["downloads"], total["pro"], total["report_days"]), (6, 1, ["2026-11-14", "2026-11-15"]))

    def test_no_published_day_means_no_total(self):
        self.assertEqual(nr.store_days({}, [D(2026, 11, 15)], "app", "showrecorder", {"USD": 1}), ([], None))


class WeekTests(unittest.TestCase):
    def test_weeks_run_monday_to_sunday_from_launch_to_yesterday(self):
        weeks = nr.week_windows(D(2026, 11, 11))
        self.assertEqual([(w.start, w.end) for w in weeks],
                         [(D(2026, 10, 28), D(2026, 11, 1)), (D(2026, 11, 2), D(2026, 11, 8)),
                          (D(2026, 11, 9), D(2026, 11, 10))])
        self.assertEqual(nr.week_windows(wn.LAUNCH), [])

    def test_counts_visitors_and_app_store_numbers_per_week(self):
        weeks = nr.week_windows(D(2026, 11, 11))
        site = [(D(2026, 10, 28), "a", "facebook", "fbad-x32", ""), (D(2026, 10, 28), "b", "", "", ""),
                (D(2026, 11, 2), "a", "", "", "")]
        pro = {"Product Type Identifier": "IA1", "SKU": "pro", "Parent Identifier": "showrecorder",
               "Developer Proceeds": "3.50", "Apple Identifier": "proid"}
        reports = {"2026-10-30": report({"Product Type Identifier": "1", "Units": "4"}, pro),
                   "2026-11-03": report({"Product Type Identifier": "1", "Units": "2"})}
        rows = nr.week_rows(site, reports, weeks, "app", "showrecorder", {"USD": 1})
        self.assertEqual([(r["start"], r["visitors"], r["facebook"], r["downloads"], r["pro"], r["proceeds_usd"],
                           r["report_days"]) for r in rows],
                         [("2026-10-28", 2, 1, 4, 1, 3.5, 1), ("2026-11-02", 1, 0, 2, 0, 0.0, 1),
                          ("2026-11-09", 0, 0, None, None, None, 0)])


class FeedbackTests(unittest.TestCase):
    def test_counts_erics_feedback_and_lists_the_rest_without_names(self):
        response = {
            "data": [
                {"attributes": {"createdDate": "2026-11-14T17:24:00Z", "comment": " Delete is hard ", "appPlatform": "IOS"},
                 "relationships": {"tester": {"data": {"id": "t1"}}, "build": {"data": {"id": "b1"}}}},
                {"attributes": {"createdDate": "2026-11-13T10:00:00Z", "comment": "mine"},
                 "relationships": {"tester": {"data": {"id": "t2"}}}},
            ],
            "included": [
                {"type": "betaTesters", "id": "t1", "attributes": {"email": "tester@example.com", "firstName": "Pat"}},
                {"type": "betaTesters", "id": "t2", "attributes": {"email": "Eric@Example.com"}},
                {"type": "builds", "id": "b1", "attributes": {"version": "61.1"}},
            ],
        }
        own, others = nr.split_feedback(response, {"eric@example.com"})
        self.assertEqual(own, 1)
        self.assertEqual(others, [{"date": "2026-11-14T17:24", "platform": "IOS", "build": "61.1",
                                   "comment": "Delete is hard"}])


class TestFlightPartsTests(unittest.TestCase):
    GROUPS = [{"id": "g1", "attributes": {"name": "Internal", "isInternalGroup": True}},
              {"id": "g2", "attributes": {"name": "Public beta", "isInternalGroup": False, "publicLinkEnabled": True,
                                          "publicLinkLimit": 100, "publicLinkLimitEnabled": True}}]

    def test_lists_external_groups_with_their_tester_count_and_link_limit(self):
        self.assertEqual(nr.external_groups(self.GROUPS, {"g1": 3, "g2": 41}),
                         [{"name": "Public beta", "testers": 41, "public_link": True, "limit": 100}])

    def test_a_group_with_no_limit_on_says_none(self):
        groups = [{"id": "g", "attributes": {"name": "Friends", "isInternalGroup": False, "publicLinkLimit": 100}}]
        self.assertEqual(nr.external_groups(groups, {})[0], {"name": "Friends", "testers": 0, "public_link": False,
                                                             "limit": None})

    def test_sums_a_builds_usage_metrics(self):
        usage = {"data": [{"dataPoints": [{"values": {"installCount": 4, "sessionCount": 10, "crashCount": 1}},
                                          {"values": {"installCount": 2, "sessionCount": 5}}]}]}
        self.assertEqual(nr.usage_totals(usage), {"installs": 6, "sessions": 15, "crashes": 1, "feedback": 0})
        self.assertIsNone(nr.usage_totals(None))


def ts(text):
    """Unix time of an ISO UTC time, as Chatwoot sends it."""
    return int(datetime.datetime.fromisoformat(text + "+00:00").timestamp())


def message(kind, at, private=False):
    return {"message_type": kind, "created_at": ts(at), "private": private}


class SupportTests(unittest.TestCase):
    INBOXES = {1: "ShowRecorder", 2: "ShowRecorder Website", 3: "Other Site Support", 6: "SoundcheckPlayer Website"}
    START = datetime.datetime(2026, 11, 8, tzinfo=datetime.timezone.utc)

    def conv(self, cid, inbox, status, created, subject=None):
        return {"id": cid, "inbox_id": inbox, "status": status, "created_at": ts(created),
                "additional_attributes": {"mail_subject": subject} if subject else {}}

    def test_a_thread_waits_from_the_first_customer_message_after_our_last_public_reply(self):
        convs = [self.conv(7, 1, "open", "2026-11-10T09:00", "USB error")]
        msgs = {7: [message(0, "2026-11-10T09:00"), message(1, "2026-11-11T10:00"),
                    message(0, "2026-11-12T08:00"), message(1, "2026-11-12T09:00", private=True),
                    message(2, "2026-11-12T09:01"), message(0, "2026-11-13T07:00")]}
        support = nr.support_summary(convs, msgs, self.INBOXES, self.START)
        self.assertEqual(support["waiting"], [{"id": 7, "inbox": "ShowRecorder", "subject": "USB error",
                                               "status": "open", "since": "2026-11-12T08:00+00:00"}])

    def test_answered_resolved_and_other_inboxes_dont_wait(self):
        convs = [self.conv(1, 1, "open", "2026-11-10T09:00"), self.conv(2, 1, "resolved", "2026-11-10T09:00"),
                 self.conv(3, 3, "open", "2026-11-10T09:00"), self.conv(4, 2, "snoozed", "2026-11-10T09:00")]
        msgs = {1: [message(0, "2026-11-10T09:00"), message(1, "2026-11-10T10:00")],
                2: [message(0, "2026-11-10T09:00")], 3: [message(0, "2026-11-10T09:00")],
                4: [message(0, "2026-11-10T09:00"), message(1, "2026-11-10T10:00")]}
        self.assertEqual(nr.support_summary(convs, msgs, self.INBOXES, self.START)["waiting"], [])

    def test_counts_new_threads_per_inbox_in_the_window_and_how_many_we_answered(self):
        convs = [self.conv(1, 1, "resolved", "2026-11-10T09:00"), self.conv(2, 1, "resolved", "2026-11-12T09:00"),
                 self.conv(3, 2, "open", "2026-11-14T09:00"), self.conv(4, 1, "resolved", "2026-11-01T09:00"),
                 self.conv(5, 3, "open", "2026-11-14T09:00")]
        msgs = {1: [message(0, "2026-11-10T09:00"), message(1, "2026-11-10T10:00")],
                2: [message(0, "2026-11-12T09:00")], 3: [message(0, "2026-11-14T09:00")],
                4: [message(0, "2026-11-01T09:00")], 5: [message(0, "2026-11-14T09:00")]}
        self.assertEqual(nr.support_summary(convs, msgs, self.INBOXES, self.START)["new"],
                         [{"inbox": "ShowRecorder", "threads": 2, "answered": 1, "closed": 1},
                          {"inbox": "ShowRecorder Website", "threads": 1, "answered": 0, "closed": 0}])


    def test_counts_soundcheckplayer_inboxes_and_totals_each_app(self):
        convs = [self.conv(1, 1, "resolved", "2026-11-10T09:00"), self.conv(8, 6, "open", "2026-11-14T09:00"),
                 self.conv(9, 6, "resolved", "2026-11-15T09:00")]
        msgs = {1: [message(0, "2026-11-10T09:00"), message(1, "2026-11-10T10:00")],
                8: [message(0, "2026-11-14T09:00")],
                9: [message(0, "2026-11-15T09:00"), message(1, "2026-11-15T10:00")]}
        support = nr.support_summary(convs, msgs, self.INBOXES, self.START)
        self.assertEqual([w["id"] for w in support["waiting"]], [8])
        self.assertEqual(support["waiting"][0]["inbox"], "SoundcheckPlayer Website")
        self.assertIn({"inbox": "SoundcheckPlayer Website", "threads": 2, "answered": 1, "closed": 0}, support["new"])
        self.assertEqual(support["apps"], [
            {"app": "ShowRecorder", "threads": 1, "answered": 1, "closed": 0, "waiting": 0},
            {"app": "SoundcheckPlayer", "threads": 2, "answered": 1, "closed": 0, "waiting": 1}])

    def test_an_app_with_no_threads_still_gets_its_line(self):
        support = nr.support_summary([], {}, self.INBOXES, self.START)
        self.assertEqual([a["app"] for a in support["apps"]], ["ShowRecorder", "SoundcheckPlayer"])
        n = numbers()
        n["support"] = support
        self.assertIn("SoundcheckPlayer: no new threads, none waiting on a reply.", nr.render(n))

    def test_says_plainly_when_every_new_thread_was_answered_and_reads_older_data(self):
        n = numbers()
        n["support"] = {"waiting": [], "new": [{"inbox": "ShowRecorder", "threads": 2, "answered": 2, "closed": 0},
                                              {"inbox": "ShowRecorder Website", "threads": 3, "answered": 1}]}
        page = nr.render(n)
        self.assertIn("2 new threads in ShowRecorder: all answered.", page)
        # A numbers.json from before "closed" was counted still reads.
        self.assertIn("3 new threads in ShowRecorder Website: 1 answered, 2 not answered", page)


class EngineeringTests(unittest.TestCase):
    def test_keeps_the_newest_run_of_each_workflow_per_branch(self):
        runs = {"main": [{"workflowName": "CI", "conclusion": "failure", "status": "completed",
                          "createdAt": "2026-11-20T10:00:00Z", "displayTitle": "Newer", "url": "u2"},
                         {"workflowName": "CI", "conclusion": "success", "status": "completed",
                          "createdAt": "2026-11-19T10:00:00Z", "displayTitle": "Older", "url": "u1"}]}
        eng = nr.engineering_summary(runs, [], [], [], 0)
        self.assertEqual(eng["ci"], [{"branch": "main", "workflow": "CI", "result": "failure",
                                      "at": "2026-11-20T10:00:00Z", "title": "Newer", "url": "u2"}])

    def test_a_run_in_progress_shows_its_status(self):
        runs = {"release/1.2": [{"workflowName": "CI", "conclusion": "", "status": "in_progress",
                                 "createdAt": "2026-11-20T10:00:00Z", "displayTitle": "Fix", "url": "u"}]}
        self.assertEqual(nr.engineering_summary(runs, [], [], [], 0)["ci"][0]["result"], "in_progress")

    def test_lists_uploads_prs_and_bugs(self):
        uploads = [{"headBranch": "v1.2.14", "conclusion": "success", "status": "completed",
                    "createdAt": "2026-11-18T00:42:02Z"}]
        prs = [{"number": 9, "title": "Draft thing", "createdAt": "2026-11-10T00:00:00Z", "isDraft": True}]
        bugs = [{"number": 5, "title": "Crash", "createdAt": "2026-11-01T00:00:00Z", "labels": [{"name": "P1"}]}]
        eng = nr.engineering_summary({}, uploads, prs, bugs, 74)
        self.assertEqual(eng["uploads"], [{"tag": "v1.2.14", "result": "success", "at": "2026-11-18T00:42:02Z"}])
        self.assertEqual(eng["prs"], [{"number": 9, "title": "Draft thing", "opened": "2026-11-10T00:00:00Z",
                                       "draft": True}])
        self.assertEqual(eng["bugs"], [{"number": 5, "title": "Crash", "opened": "2026-11-01T00:00:00Z",
                                        "labels": ["P1"]}])
        self.assertEqual(eng["open_issues"], 74)


class RepoTests(unittest.TestCase):
    def test_sums_up_a_repo_with_its_newest_main_runs(self):
        runs = [{"workflowName": "CI", "conclusion": "failure", "status": "completed", "createdAt": "2026-12-02T10:00:00Z",
                 "displayTitle": "Newer", "url": "u2"},
                {"workflowName": "CI", "conclusion": "success", "status": "completed", "createdAt": "2026-12-01T10:00:00Z",
                 "displayTitle": "Older", "url": "u1"}]
        merged = [{"number": 4, "title": "Add a thing", "mergedAt": "2026-12-01T00:00:00Z"}]
        r = nr.repo_summary("ericdahl-dev/ShowKit", runs, merged, 2, 7)
        self.assertEqual(r, {"repo": "ericdahl-dev/ShowKit", "merged": 1,
                             "merged_prs": [{"number": 4, "title": "Add a thing", "merged": "2026-12-01T00:00:00Z"}],
                             "open_prs": 2, "open_issues": 7,
                             "ci": [{"branch": "main", "workflow": "CI", "result": "failure",
                                     "at": "2026-12-02T10:00:00Z", "title": "Newer", "url": "u2"}]})


def numbers():
    days = [D(2026, 11, 4) + datetime.timedelta(days=i) for i in range(15)]
    store_days = [D(2026, 10, 21) + datetime.timedelta(days=i) for i in range(28)]
    store = [{"day": d.isoformat(), "downloads": 5 if d < D(2026, 11, 10) else 12, "downloads_ios": 0,
              "downloads_mac": 0, "trials": 1, "pro": 1 if d.day % 2 else 0, "pro_codes": 0, "packs": 0,
              "proceeds_usd": 3.5 if d.day % 2 else 0.0, "unconverted": {}} for d in store_days]
    return {
        "collected_at": "2026-11-18T15:27+00:00", "today": "2026-11-18",
        "site": {"daily": [{"day": d.isoformat(), "visitors": 10 if d < D(2026, 11, 10) else 100,
                            "facebook": 0 if d < D(2026, 11, 10) else 80} for d in days],
                 "sources": [{"source": "Facebook", "campaign": "fbad-x32", "visitors": 300},
                             {"source": "ChatGPT", "campaign": "", "visitors": 40},
                             {"source": "Direct", "campaign": "", "visitors": 20}],
                 "app_store_clicks": 90},
        "usage": [{"event": "take_started", "people": 22, "times": 54}],
        "store": {"daily": store, "first": "2026-11-04", "last": "2026-11-17", "redownloads": 116, "updates": 308,
                  "countries": {"US": 78, "GB": 8},
                  "total": {"downloads": 141, "downloads_ios": 138, "downloads_mac": 3, "trials": 27, "pro": 11,
                            "pro_codes": 2, "packs": 0, "proceeds_usd": 48.1, "unconverted": {"XYZ": 5.0}}},
        "testflight": {
            "store_versions": [{"platform": "MAC_OS", "version": "1.1.21", "state": "PREPARE_FOR_SUBMISSION"},
                               {"platform": "IOS", "version": "1.1.21", "state": "READY_FOR_SALE"}],
            "beta_review": [{"version": "1.2.14", "build": "65.1", "platform": "IOS", "review": "WAITING_FOR_REVIEW",
                             "processing": "VALID"}],
            "testers": {"installed": 49, "accepted": 4, "revoked": 1}, "reviews": [],
            "feedback": {"total": 2, "mine": 1, "others": [{"date": "2026-11-14T17:24", "platform": "IOS",
                                                             "build": "61.1", "comment": "<b>No</b> Drive copy"}]},
            "crashes": 0, "diagnostics": [{"version": "1.1.21", "signatures": [
                {"type": "DISK_WRITES", "weight": 94.0, "signature": "StemWriter"}]}]},
    }


ADS = {"read_at": "2026-11-17T17:46+00:00", "range": "Nov 3 – 16, 2026", "start": "2026-11-10", "budget": 60,
       "ads": [{"name": "Ad A, XR18 still", "tag": "fbad-xr18", "spent": 27.57, "impressions": 3748, "reach": 3241,
                "clicks": 236},
               {"name": "Ad B, X32 still", "tag": "fbad-x32", "spent": 26.32, "impressions": 3482, "reach": 3224,
                "clicks": 351}],
       "notices": ["Both ads end Nov 18."]}


class RenderTests(unittest.TestCase):
    def test_renders_the_summary_and_every_section(self):
        page = nr.render(numbers(), ADS, {"read_at": "2026-11-18T15:27+00:00", "app": [], "web": []},
                         {"price_check": {"label": "Nov 20 check", "needs": 0.055},
                          "sections": [{"title": "Dante", "src": "#1234", "points": ["Planned price: $19.99."]}],
                          "needs_you": [{"tag": "Mac", "level": "warn", "text": "Record a Mac Take."}],
                          "feedback_notes": {"2026-11-14T17:24": "Fixed in 1.2.13."}})
        for text in ("<title>ShowRecorder Numbers</title>", ">141<", "138 iPhone/iPad, 3 Mac", "from 27 trials",
                     "$48.10", "$53.89", ">7.8%<", "Nov 20 check needs ≥ 5.5%", "Ad B, X32 still is the better ad",
                     "10.1%", "Dante", "Record a Mac Take.", "Fixed in 1.2.13.", "1.2.14 (65.1)",
                     "Waiting for review", "Mac 1.1.21 is “Prepare for submission”", "XYZ 5.00",
                     "averaged <strong>100</strong> visitors a day, against 10 the week before", "<th>14 days</th>"):
            self.assertIn(text, page)

    def test_shows_every_week_since_launch_with_a_total(self):
        n = numbers()
        n["weeks"] = [{"start": "2026-10-28", "end": "2026-11-01", "visitors": 30, "facebook": 0, "downloads": 40,
                       "pro": 2, "pro_codes": 0, "proceeds_usd": 7.0, "report_days": 5},
                      {"start": "2026-11-16", "end": "2026-11-17", "visitors": 12, "facebook": 5, "downloads": None,
                       "pro": None, "pro_codes": None, "proceeds_usd": None, "report_days": 0}]
        page = nr.render(n)
        for text in ("Since launch, by week", "<td>Oct 28-Nov 1</td>", "<td>Nov 16-17</td>",
                     "<strong>42</strong>", "<strong>40</strong>", "<strong>$7.00</strong>"):
            self.assertIn(text, page)
        self.assertNotIn("Since launch, by week", nr.render(numbers()))

    def test_summary_shows_proceeds_since_launch_and_for_the_last_7_report_days(self):
        n = numbers()
        n["weeks"] = [{"start": "2026-10-28", "end": "2026-11-01", "visitors": 30, "facebook": 0, "downloads": 40,
                       "pro": 2, "pro_codes": 0, "proceeds_usd": 7.0, "report_days": 5},
                      {"start": "2026-11-02", "end": "2026-11-08", "visitors": 30, "facebook": 0, "downloads": 40,
                       "pro": 2, "pro_codes": 0, "proceeds_usd": 10.5, "report_days": 7},
                      {"start": "2026-11-16", "end": "2026-11-17", "visitors": 12, "facebook": 5, "downloads": None,
                       "pro": None, "pro_codes": None, "proceeds_usd": None, "report_days": 0}]
        strip = nr.render(n).split('<div class="strip"', 1)[1].split("</div></div>", 1)[0]
        # Since launch: the published weeks. The last 7 report days, Nov 11-17: four Pro days at $3.50.
        for text in (">$17.50<", "Proceeds since launch", ">$14.00<", "Proceeds, Nov 11 – Nov 17"):
            self.assertIn(text, strip)
        self.assertNotIn("Proceeds since launch", nr.render(numbers()))
        no_reports = numbers()
        no_reports["store"].update(first=None, last=None, total=None)
        self.assertNotIn("the last 7 days of App Store reports", nr.render(no_reports))

    def test_compares_downloads_in_the_week_from_the_ads_start_with_the_week_before(self):
        page = nr.render(numbers(), ADS)
        self.assertIn("Downloads were <strong>84</strong> in the 7 days from Nov 10, against 35", page)
        self.assertIn("about <strong>$1.10 per extra download</strong>", page)

    def test_escapes_tester_text(self):
        page = nr.render(numbers())
        self.assertIn("&lt;b&gt;No&lt;/b&gt; Drive copy", page)
        self.assertNotIn("<b>No</b>", page)

    def test_lists_threads_waiting_on_a_reply_and_puts_them_in_needs_you(self):
        n = numbers()
        n["support"] = {"waiting": [{"id": 26, "inbox": "ShowRecorder", "subject": "<i>USB</i> error", "status": "open",
                                     "since": "2026-11-16T16:37+00:00"}],
                        "new": [{"inbox": "ShowRecorder", "threads": 4, "answered": 2, "closed": 1}]}
        page = nr.render(n)
        self.assertIn("<h2>Support</h2>", page)
        self.assertIn("#26", page)
        self.assertIn("&lt;i&gt;USB&lt;/i&gt; error", page)
        self.assertIn("Nov 16, 11:37 ET", page)
        self.assertIn("2 days", page)
        self.assertIn("4 new threads in ShowRecorder: 2 answered, 1 closed without a reply (sales email or spam), "
                      "1 still open", page)
        self.assertIn("Reply to support thread #26", page)

    def test_shows_ci_uploads_prs_and_bugs_and_flags_a_failing_branch(self):
        n = numbers()
        n["engineering"] = {
            "ci": [{"branch": "main", "workflow": "CI", "result": "failure", "at": "2026-11-18T14:00:00Z",
                    "title": "<b>Break</b>", "url": "https://github.com/x/y/actions/runs/1"},
                   {"branch": "release/1.2", "workflow": "CI", "result": "success", "at": "2026-11-17T14:00:00Z",
                    "title": "Fix", "url": "https://github.com/x/y/actions/runs/2"}],
            "uploads": [{"tag": "v1.2.14", "result": "success", "at": "2026-11-18T00:42:02Z"}],
            "prs": [{"number": 9, "title": "Draft thing", "opened": "2026-11-10T00:00:00Z", "draft": True}],
            "bugs": [{"number": 5, "title": "Crash", "opened": "2026-11-01T00:00:00Z", "labels": ["P1"]}],
            "open_issues": 74}
        page = nr.render(n)
        self.assertIn("<h2>Engineering</h2>", page)
        self.assertIn("&lt;b&gt;Break&lt;/b&gt;", page)
        self.assertIn("v1.2.14", page)
        self.assertIn("#9 Draft thing (draft, open 8 days)", page)
        self.assertIn("#5 Crash (P1, open 17 days)", page)
        self.assertIn("74 open issues, 1 labeled bug.", page)
        self.assertIn("CI is failing on main", page)
        self.assertIn("Engineering not read", nr.render(numbers()))

    def test_shows_apple_ads_with_credit_left_and_keywords(self):
        apple = {"read_at": "2026-11-22T16:06+00:00", "range": "Nov 22 – 23, 2026 (UTC)", "start": "2026-11-22",
                 "credit": 100, "campaigns": [{"name": "SR Search US", "status": "Running", "daily_budget": 10,
                                               "spent": 12.5, "impressions": 400, "taps": 20, "installs": 5}],
                 "keywords": [{"text": "multitrack recorder", "spent": 6.0, "taps": 9, "installs": 3},
                              {"text": "<x>", "spent": 0.0, "taps": 0, "installs": 0}]}
        page = nr.render(numbers(), apple_ads=apple)
        self.assertIn("<h2>Apple Ads</h2>", page)
        self.assertIn("$12.50", page)
        self.assertIn("$87.50 of the $100.00 credit left", page)
        self.assertIn("5.0%", page)  # taps per impression
        self.assertIn("$2.50", page)  # per install
        self.assertIn("multitrack recorder", page)
        self.assertIn("&lt;x&gt;", page)
        self.assertIn("UTC", page)
        self.assertNotIn("<h2>Apple Ads</h2>", nr.render(numbers()))

    def test_says_when_nothing_waits_and_when_support_wasnt_read(self):
        n = numbers()
        n["support"] = {"waiting": [], "new": []}
        self.assertIn("Nothing is waiting on a reply.", nr.render(n))
        self.assertIn("Chatwoot not read", nr.render(numbers()))

    def test_leaves_out_the_ads_and_glitchtip_when_not_read(self):
        page = nr.render(numbers())
        self.assertNotIn("<h2>Facebook ads</h2>", page)
        self.assertIn("GlitchTip not read", page)
        self.assertIn("Site visitors, the last 7 complete days", page)


SP_SITE_NUMBERS = {
    "daily": [{"day": "2026-12-02", "visitors": 0, "facebook": 0}, {"day": "2026-12-03", "visitors": 12, "facebook": 9},
              {"day": "2026-12-04", "visitors": 20, "facebook": 15}],
    "sources": [{"source": "Facebook", "campaign": "xr18-group-beta", "visitors": 21},
                {"source": "<script>", "campaign": "", "visitors": 3}],
    "campaign": "xr18-group-beta", "campaign_visitors": 22,
    "beta": {"testflight": 6, "signup": 2, "signups": 1}}
SP_TESTFLIGHT = {
    "beta_review": [{"version": "0.3.0", "build": "12.1", "platform": "IOS", "review": "APPROVED", "processing": "VALID",
                     "installs": 30, "sessions": 80},
                    {"version": "0.3.0", "build": "12.1", "platform": "MAC_OS", "review": "WAITING_FOR_REVIEW",
                     "processing": "VALID", "installs": None, "sessions": None}],
    "external": [{"name": "Public beta", "testers": 41, "public_link": True, "limit": 100}],
    "testers": 45, "installed": 33, "link_views": 120, "link_accepted": 44,
    "sessions": 210, "crashes": 1, "feedback": 1}


class SoundcheckPlayerRenderTests(unittest.TestCase):
    def test_shows_the_site_with_the_campaign_and_beta_taps(self):
        n = numbers()
        n["sp_site"] = SP_SITE_NUMBERS
        page = nr.render(n)
        self.assertIn("<h2>SoundcheckPlayer website</h2>", page)
        self.assertIn("soundcheckplayer.app", page)
        self.assertIn("32 visitors from Dec 3 to Dec 4", page)
        self.assertNotIn("<td>Dec 2</td>", page)  # before its tracking started
        self.assertIn("22 visitors came from links tagged <strong>xr18-group-beta</strong>", page)
        self.assertIn("8 taps on Get the beta: 6 opened the TestFlight link, 2 went to the sign-up form", page)
        self.assertIn("1 sign-up form sent", page)
        self.assertIn("&lt;script&gt;", page)
        self.assertNotIn("<h2>SoundcheckPlayer website</h2>", nr.render(numbers()))  # an old numbers.json

    def test_says_when_the_site_wasnt_read(self):
        n = numbers()
        n["sp_site"] = None
        self.assertIn("SoundcheckPlayer website not read", nr.render(n))

    def test_shows_testflight_builds_the_external_group_and_usage(self):
        n = numbers()
        n["sp_testflight"] = SP_TESTFLIGHT
        page = nr.render(n)
        self.assertIn("<h2>SoundcheckPlayer TestFlight</h2>", page)
        self.assertIn("0.3.0 (12.1)", page)
        self.assertIn("41 of 100 testers in Public beta (public link)", page)
        self.assertIn("45 testers in all, 33 installed", page)
        self.assertIn("120 views and 44 accepts", page)
        self.assertIn("210 sessions, 1 crash and 1 feedback report", page)
        self.assertIn("SoundcheckPlayer 0.3.0 (12.1) on Mac is waiting for review.", page)
        n["sp_testflight"] = None
        self.assertIn("SoundcheckPlayer TestFlight not read", nr.render(n))

    def test_a_nearly_full_public_link_goes_in_needs_you(self):
        n = numbers()
        n["sp_testflight"] = {**SP_TESTFLIGHT, "external": [{"name": "Public beta", "testers": 92, "public_link": True,
                                                              "limit": 100}]}
        self.assertIn("92 of its 100 places", nr.render(n))

    def test_lists_each_repo_and_flags_failing_ci_on_main(self):
        n = numbers()
        n["repos"] = [
            {"repo": "ericdahl-dev/ShowRecorder", "merged": 12, "merged_prs": [], "open_prs": 3, "open_issues": 70,
             "ci": [{"branch": "main", "workflow": "CI", "result": "success", "at": "2026-11-18T14:00:00Z",
                     "title": "Fine", "url": "u"}]},
            {"repo": "ericdahl-dev/SoundcheckPlayer", "merged": 5, "merged_prs": [], "open_prs": 1, "open_issues": 9,
             "ci": [{"branch": "main", "workflow": "CI", "result": "failure", "at": "2026-11-18T14:00:00Z",
                     "title": "<b>Broke</b>", "url": "u"}]}]
        page = nr.render(n)
        self.assertIn("SoundcheckPlayer", page)
        self.assertIn("<td>ShowRecorder</td>", page)
        self.assertIn("CI is failing on SoundcheckPlayer main (CI: <b>Broke</b>)".replace("<b>", "&lt;b&gt;")
                      .replace("</b>", "&lt;/b&gt;"), page)
        self.assertIn("PRs merged", page)


class GlitchTipTests(unittest.TestCase):
    NOW = datetime.datetime(2026, 11, 28, 22, 0, tzinfo=datetime.timezone.utc)
    SINCE = datetime.datetime(2026, 11, 14, tzinfo=datetime.timezone.utc)
    WEB = [{"title": "RangeError: Maximum call stack size exceeded.", "count": 4, "lastSeen": "2026-11-26T06:24:40.4+00:00"}]

    def test_keeps_app_issues_seen_in_the_window_and_every_open_website_issue(self):
        app = [{"title": "new", "count": 2, "lastSeen": "2026-11-27T10:00:00Z"},
               {"title": "old", "count": 9, "lastSeen": "2026-11-01T10:00:00Z"}]
        g = nr.glitchtip_summary(app, self.WEB, None, self.SINCE, self.NOW)
        self.assertEqual([i["title"] for i in g["app"]], ["new"])
        self.assertEqual(g["web"][0]["count"], 4)
        self.assertEqual(g["read_at"], "2026-11-28T22:00Z")

    def test_a_hand_written_note_stays_with_its_issue(self):
        previous = {"web": [{"title": self.WEB[0]["title"], "count": 3, "note": "One visitor on the WING guide."}]}
        g = nr.glitchtip_summary([], self.WEB, previous, self.SINCE, self.NOW)
        self.assertEqual(g["web"][0]["note"], "One visitor on the WING guide.")
        self.assertNotIn("note", nr.glitchtip_summary([], self.WEB, None, self.SINCE, self.NOW)["web"][0])


class MetaAdsTests(unittest.TestCase):
    """fetch_meta_ads against fake Graph API answers: no network, no token."""
    TODAY = D(2026, 12, 23)
    LINK = "https://showrecorder.app/mixers/x32?utm_source=facebook&utm_medium=paid&utm_campaign=%s"
    ADSETS = [  # Round 3 (id 3) runs today; Round 1 ended in November; a 2018 ad set still reads ACTIVE
        {"campaign_id": "3", "start_time": "2026-12-21T00:00:00-0800", "end_time": "2026-12-31T21:00:00-0800",
         "lifetime_budget": "3400"},
        {"campaign_id": "3", "start_time": "2026-12-21T00:00:00-0800", "end_time": "2026-12-31T21:00:00-0800",
         "lifetime_budget": "6600"},
        {"campaign_id": "1", "start_time": "2026-11-09T00:10:21-0800", "end_time": "2026-11-18T00:00:00-0800",
         "lifetime_budget": "3000"},
        {"campaign_id": "2", "start_time": "2018-10-30T15:39:30-0700", "end_time": "2018-10-31T15:39:29-0700",
         "effective_status": "ACTIVE"},
        {"campaign_id": "4", "start_time": "2019-04-01T04:37:41-0700"}]  # no end_time at all
    ADS = [{"id": "a1", "name": "R3 X32 ad",
            "creative": {"url_tags": "utm_content={{site_source_name}}",
                         "object_story_spec": {"link_data": {"link": LINK % "fbad3-x32"}}}},
           {"id": "a2", "name": "R3 XR18 ad",
            "creative": {"asset_feed_spec": {"link_urls": [{"website_url": LINK % "fbad3-xr18"}]}}},
           {"id": "a3", "name": "R3 any mixer ad", "creative": {}}]
    INSIGHTS = [{"ad_id": "a1", "spend": "9.15", "impressions": "792", "reach": "676", "inline_link_clicks": "41"},
                {"ad_id": "a2", "spend": "8.93", "impressions": "809", "reach": "682", "inline_link_clicks": "42"}]

    def run_fetch(self, adsets=None, previous=None, today=None, paging=None):
        """(result, requests): fetch_meta_ads with META_ADS_TOKEN_READ set and every request answered from the fakes."""
        import io, unittest.mock, urllib.parse
        requests = []

        def urlopen(request, timeout=None):
            requests.append(request)
            path = urllib.parse.urlparse(request.full_url).path
            data = {"adsets": adsets or self.ADSETS, "ads": self.ADS, "insights": self.INSIGHTS}[path.rsplit("/", 1)[1]]
            response = unittest.mock.MagicMock()
            response.__enter__.return_value = io.BytesIO(json.dumps({"data": data, **(paging or {})}).encode())
            return response

        with unittest.mock.patch.dict(os.environ, {"META_ADS_TOKEN_READ": "sekrit"}), \
                unittest.mock.patch("urllib.request.urlopen", urlopen):
            return nr.fetch_meta_ads(today or self.TODAY, previous), requests

    def test_reads_the_current_campaigns_ads_in_the_ads_json_shape(self):
        ads, _ = self.run_fetch(previous={"ads": [{"name": "R3 any mixer ad", "tag": "fbad3-anymixer"}]})
        self.assertEqual(ads["start"], "2026-12-21")
        self.assertEqual(ads["budget"], 100)
        self.assertEqual(ads["range"], "Dec 21 \u2013 23, 2026")
        self.assertEqual(ads["ads"], [
            {"name": "R3 X32 ad", "tag": "fbad3-x32", "spent": 9.15, "impressions": 792, "reach": 676, "clicks": 41,
             "ends": "2026-12-31"},
            {"name": "R3 XR18 ad", "tag": "fbad3-xr18", "spent": 8.93, "impressions": 809, "reach": 682, "clicks": 42,
             "ends": "2026-12-31"},
            {"name": "R3 any mixer ad", "tag": "fbad3-anymixer", "spent": 0, "impressions": 0, "reach": 0, "clicks": 0,
             "ends": "2026-12-31"}])
        self.assertRegex(ads["read_at"], r"^\d{4}-\d\d-\d\dT\d\d:\d\d\+00:00$")
        self.assertEqual(ads["notices"][0], "$18.08 spent so far for 83 link clicks, about $0.22 a click.")
        self.assertEqual(len(ads["notices"]), 1)

    def test_only_gets_with_the_token_in_a_header_never_the_url(self):
        _, requests = self.run_fetch()
        self.assertTrue(requests)
        for r in requests:
            self.assertEqual(r.get_method(), "GET")
            self.assertTrue(r.full_url.startswith("https://graph.facebook.com/v23.0/"))
            self.assertNotIn("sekrit", r.full_url)
            self.assertEqual(r.get_header("Authorization"), "Bearer sekrit")

    def test_asks_only_the_current_campaign_for_link_clicks_from_its_start_to_today(self):
        _, requests = self.run_fetch()
        urls = [r.full_url for r in requests if "/act_28466173/" not in r.full_url]
        self.assertTrue(urls and all("/3/" in u for u in urls))  # not Round 1 (id 1), not the 2018 ad that reads ACTIVE (id 2)
        insights = next(u for u in urls if "/insights" in u)
        for part in ("inline_link_clicks", "level=ad", "2026-12-21", "2026-12-23"):
            self.assertIn(part, insights)

    def test_with_no_campaign_running_today_the_one_that_started_last_is_read(self):
        _, requests = self.run_fetch(adsets=[a for a in self.ADSETS if a["campaign_id"] not in ("3", "4")])
        self.assertTrue(any("/1/ads" in r.full_url for r in requests))
        self.assertFalse(any("/2/" in r.full_url for r in requests))

    def test_an_ad_set_with_no_end_date_never_counts_as_running_today(self):
        _, requests = self.run_fetch(today=D(2027, 1, 2))  # Round 3 has just ended; the open-ended 2019 ad set must lose
        self.assertTrue(any("/3/ads" in r.full_url for r in requests))
        self.assertFalse(any("/4/" in r.full_url for r in requests))

    def test_more_pages_of_ad_sets_is_an_error(self):
        with self.assertRaises(RuntimeError):
            self.run_fetch(paging={"paging": {"next": "https://graph.facebook.com/v23.0/x?after=y"}})

    def test_without_a_token_nothing_is_read(self):
        import unittest.mock
        with unittest.mock.patch.dict(os.environ, {}, clear=True), \
                unittest.mock.patch("urllib.request.urlopen", side_effect=AssertionError("network")):
            self.assertIsNone(nr.fetch_meta_ads(self.TODAY, None))

    def test_an_error_keeps_the_old_file_and_prints_only_its_type(self):
        import contextlib, io, tempfile, unittest.mock
        numbers = {"store": {"total": {"downloads": 1}, "first": "a", "last": "b"}, "testflight": {"beta_review": []}}
        with tempfile.TemporaryDirectory() as d:
            old = os.path.join(d, "ads.json")
            with open(old, "w") as f:
                f.write('{"old": true}')
            err = io.StringIO()
            with unittest.mock.patch.object(nr, "DIR", d), unittest.mock.patch.object(nr, "collect", return_value=numbers), \
                    unittest.mock.patch.object(nr, "fetch_glitchtip", return_value=None), \
                    unittest.mock.patch.object(nr, "fetch_meta_ads", side_effect=RuntimeError("Bearer sekrit")), \
                    unittest.mock.patch.object(sys, "argv", ["numbers_report.py", "collect"]), \
                    contextlib.redirect_stderr(err), contextlib.redirect_stdout(io.StringIO()):
                nr.main()
            with open(old) as f:
                self.assertEqual(json.load(f), {"old": True})
            self.assertIn("RuntimeError", err.getvalue())
            self.assertNotIn("sekrit", err.getvalue())


def gsc_rows(*rows):
    """A Search Console searchAnalytics response: each row (keys, clicks, impressions, position)."""
    return {"rows": [{"keys": list(k), "clicks": c, "impressions": i, "ctr": c / i if i else 0, "position": p}
                     for k, c, i, p in rows]} if rows else {"responseAggregationType": "byProperty"}


class SearchTests(unittest.TestCase):
    def test_reads_28_days_ending_3_days_ago_and_the_28_days_before(self):
        now, before = nr.search_windows(D(2026, 12, 9))
        self.assertEqual(now, wn.Window(D(2026, 11, 9), D(2026, 12, 6)))
        self.assertEqual(before, wn.Window(D(2026, 10, 12), D(2026, 11, 8)))

    def test_brand_queries_name_either_app_however_it_is_spaced(self):
        for q in ("show recorder", "ShowRecorder app", "show-recorder x32", "soundcheck player", "sound check player",
                  "soundcheckplayer ios"):
            self.assertTrue(nr.is_brand(q), q)
        for q in ("x32 multitrack recording iphone", "record a show", "virtual soundcheck xr18"):
            self.assertFalse(nr.is_brand(q), q)

    def test_sums_up_totals_against_before_with_the_top_queries_and_the_brand_split(self):
        queries = gsc_rows(*[((f"x32 recording {i}",), 1, 10 + i, 20.0) for i in range(12)],
                           (("showrecorder",), 9, 30, 1.2), (("record xr18 to iphone",), 3, 80, 8.5),
                           (("show recorder app",), 2, 5, 1.0), (("ipad multitrack",), 0, 200, 40.0))
        r = nr.search_summary("showrecorder.app", D(2026, 12, 9), gsc_rows(((), 30, 900, 18.24)),
                              gsc_rows(((), 12, 400, 25.0)), queries)
        self.assertEqual(r["site"], "showrecorder.app")
        self.assertEqual((r["start"], r["end"]), ("2026-11-09", "2026-12-06"))
        self.assertEqual(r["now"], {"clicks": 30, "impressions": 900, "position": 18.24})
        self.assertEqual(r["before"], {"clicks": 12, "impressions": 400, "position": 25.0})
        self.assertEqual([q["query"] for q in r["queries"][:2]], ["showrecorder", "record xr18 to iphone"])
        self.assertEqual(len(r["queries"]), 10)
        self.assertEqual(r["queries"][0], {"query": "showrecorder", "clicks": 9, "impressions": 30, "position": 1.2,
                                           "brand": True})
        self.assertEqual(r["brand"], {"queries": 2, "clicks": 11, "impressions": 35})
        self.assertEqual(r["non_brand"], {"queries": 14, "clicks": 15, "impressions": 80 + 200 + sum(10 + i for i in range(12))})

    def test_a_site_with_no_data_yet_has_no_totals(self):
        r = nr.search_summary("soundcheckplayer.app", D(2026, 12, 9), gsc_rows(), gsc_rows(), gsc_rows())
        self.assertIsNone(r["now"])
        self.assertIsNone(r["before"])
        self.assertEqual(r["queries"], [])
        self.assertEqual(r["non_brand"], {"queries": 0, "clicks": 0, "impressions": 0})

    def test_the_token_request_asks_only_to_read_search_console(self):
        header, claims = nr.gsc_jwt_parts("reader@example.iam.gserviceaccount.com", 1000)
        self.assertEqual(header, {"alg": "RS256", "typ": "JWT"})
        self.assertEqual(claims, {"iss": "reader@example.iam.gserviceaccount.com",
                                  "scope": "https://www.googleapis.com/auth/webmasters.readonly",
                                  "aud": "https://oauth2.googleapis.com/token", "iat": 1000, "exp": 4600})


SEARCH = [{"site": "showrecorder.app", "start": "2026-11-09", "end": "2026-12-06",
           "now": {"clicks": 30, "impressions": 900, "position": 18.24},
           "before": {"clicks": 12, "impressions": 400, "position": 25.0},
           "queries": [{"query": "showrecorder", "clicks": 9, "impressions": 30, "position": 1.2, "brand": True},
                       {"query": "<b>record xr18</b>", "clicks": 3, "impressions": 80, "position": 8.5, "brand": False}],
           "brand": {"queries": 2, "clicks": 11, "impressions": 35},
           "non_brand": {"queries": 14, "clicks": 15, "impressions": 358}},
          {"site": "soundcheckplayer.app", "start": "2026-11-09", "end": "2026-12-06", "now": None, "before": None,
           "queries": [], "brand": {"queries": 0, "clicks": 0, "impressions": 0},
           "non_brand": {"queries": 0, "clicks": 0, "impressions": 0}}]


class SearchRenderTests(unittest.TestCase):
    def test_shows_each_sites_totals_against_before_and_its_top_queries(self):
        n = numbers()
        n["search"] = SEARCH
        page = nr.render(n)
        self.assertIn("<h2>Google Search</h2>", page)
        self.assertIn("Search Console, Nov 9 – Dec 6 against the 28 days before", page)
        for text in ("<td>showrecorder.app</td>", ">30 <span", "(12 before)", "900", "18.2", "(25.0 before)",
                     "15 of 26", "names the query for 26 of the 30 clicks","<td>showrecorder</td>", "&lt;b&gt;record xr18&lt;/b&gt;", "No data yet"):
            self.assertIn(text, page)
        self.assertIn("soundcheckplayer.app has no search data yet", page)

    def test_says_when_search_wasnt_read_and_leaves_it_out_for_an_old_numbers_json(self):
        n = numbers()
        n["search"] = None
        self.assertIn("Google Search not read", nr.render(n))
        self.assertNotIn("<h2>Google Search</h2>", nr.render(numbers()))

    def test_a_site_that_failed_says_not_read(self):
        n = numbers()
        n["search"] = [SEARCH[0], {"site": "soundcheckplayer.app", "error": "HTTPError"}]
        page = nr.render(n)
        self.assertIn("<td>soundcheckplayer.app</td>", page)
        self.assertIn("Not read", page)


DOWNLOAD_SOURCES = [  # first-time downloads per day and Source Type, as asc_campaigns.source_rows gives them
    {"date": "2026-11-03", "source": "Web referrer", "first": 40},  # before the 14 days: left out
    {"date": "2026-11-09", "source": "App Store search", "first": 3},
    {"date": "2026-11-12", "source": "App Store search", "first": 11},
    {"date": "2026-11-12", "source": "App referrer", "first": 2},
    {"date": "2026-11-12", "source": "<Web referrer>", "first": 2},
    {"date": "2026-11-14", "source": "App Store browse", "first": 1},
    {"date": "2026-11-18", "source": "App referrer", "first": 9}]  # today, a part day: left out


class DownloadSourcesReadTests(unittest.TestCase):
    def test_an_app_store_connect_error_leaves_the_sources_not_read(self):
        def refused(start):
            sys.exit("App Store Connect said 403")  # what ci_profile.call does on an HTTP error

        def broken(start):
            raise LookupError("no ONGOING analytics report request")

        self.assertIsNone(nr.read_download_sources("2026-11-04", refused))
        self.assertIsNone(nr.read_download_sources("2026-11-04", broken))
        self.assertEqual(nr.read_download_sources("2026-11-04", lambda start: DOWNLOAD_SOURCES), DOWNLOAD_SOURCES)


class DownloadSourcesRenderTests(unittest.TestCase):
    def test_shows_first_time_downloads_per_source_over_the_14_days_with_the_biggest_days(self):
        n = numbers()
        n["download_sources"] = DOWNLOAD_SOURCES
        page = nr.render(n)
        self.assertIn("<h2>Where downloads came from</h2>", page)
        self.assertIn("App Downloads Detailed, Nov 4 – Nov 17", page)
        for row in ("<td>App Store search</td><td class=\"r\">14</td>", "<td>App referrer</td><td class=\"r\">2</td>",
                    "<td>&lt;Web referrer&gt;</td><td class=\"r\">2</td>", "<td>App Store browse</td><td class=\"r\">1</td>",
                    "<td><strong>Total</strong></td><td class=\"r\"><strong>19</strong></td>"):
            self.assertIn(row, page)
        self.assertLess(page.index("<td>App Store search</td>"), page.index("<td>App Store browse</td>"))
        self.assertIn("Biggest days: Nov 12, 15 (App Store search 11, App referrer 2, &lt;Web referrer&gt; 2); "
                      "Nov 9, 3 (App Store search 3); Nov 14, 1 (App Store browse 1).", page)
        self.assertIn("privacy threshold", page)
        self.assertLess(page.index("<h2>App Store</h2>"), page.index("<h2>Where downloads came from</h2>"))

    def test_a_single_day_is_not_called_the_biggest(self):
        n = numbers()
        n["download_sources"] = DOWNLOAD_SOURCES[2:4]
        page = nr.render(n)
        self.assertIn("Day: Nov 12, 13 (App Store search 11, App referrer 2).", page)
        self.assertNotIn("Biggest days", page)

    def test_says_when_the_14_days_have_none_yet(self):
        n = numbers()
        n["download_sources"] = DOWNLOAD_SOURCES[:1]
        page = nr.render(n)
        self.assertIn("<h2>Where downloads came from</h2>", page)
        self.assertIn("No first-time downloads in Apple's report for these days yet", page)

    def test_says_when_not_read_and_leaves_it_out_for_an_old_numbers_json(self):
        n = numbers()
        n["download_sources"] = None
        self.assertIn("Where downloads came from not read", nr.render(n))
        self.assertNotIn("Where downloads came from", nr.render(numbers()))


class BundleTests(unittest.TestCase):
    def test_holds_every_part_and_null_for_a_missing_file(self):
        now = datetime.datetime(2026, 11, 28, 21, 30, tzinfo=datetime.timezone.utc)
        b = nr.bundle({"store": {}}, ads={"ads": []}, notes={"needs_you": []}, now=now)
        self.assertEqual(b["rendered_at"], "2026-11-28T21:30+00:00")
        self.assertEqual(b["numbers"], {"store": {}})
        self.assertEqual(b["ads"], {"ads": []})
        self.assertIsNone(b["glitchtip"])
        self.assertIsNone(b["apple_ads"])
        self.assertEqual(set(b), {"rendered_at", "numbers", "ads", "apple_ads", "glitchtip", "notes"})


if __name__ == "__main__":
    unittest.main()
