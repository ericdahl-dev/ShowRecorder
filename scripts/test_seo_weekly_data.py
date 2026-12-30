import datetime
import unittest

import seo_weekly_data as sw

D = datetime.date


class PullPlanTests(unittest.TestCase):
    def test_reads_all_eight_sites(self):
        self.assertEqual(sw.SITES, ("showrecorder.app", "soundcheckplayer.app", "getdeckbridge.app",
                                    "glenview-ultimate.org", "southbend.tech", "ericdahl.dev", "skeyelab.com",
                                    "ericdahl-dev.github.io"))

    def test_tables_cover_the_window_the_window_before_and_90_days_by_page(self):
        plan = dict(sw.pull_plan(D(2026, 12, 14)))
        # Search Console runs about 2 days behind: the window ends 3 days before today, like the numbers report.
        self.assertEqual(plan["pages"], {"startDate": "2026-11-14", "endDate": "2026-12-11", "dimensions": ["page"],
                                         "rowLimit": 1000})
        self.assertEqual(plan["queries"]["dimensions"], ["query"])
        self.assertEqual(plan["query_pages"]["dimensions"], ["query", "page"])
        self.assertEqual(plan["query_pages"]["rowLimit"], 5000)
        self.assertEqual((plan["pages_before"]["startDate"], plan["pages_before"]["endDate"]),
                         ("2026-10-17", "2026-11-13"))
        self.assertEqual(plan["queries_before"]["dimensions"], ["query"])
        self.assertEqual((plan["daily_pages"]["startDate"], plan["daily_pages"]["endDate"]),
                         ("2026-09-13", "2026-12-11"))
        self.assertEqual(plan["daily_pages"]["dimensions"], ["date", "page"])
        self.assertEqual(plan["daily_pages"]["rowLimit"], 25000)

    def test_property_name_is_url_encoded(self):
        self.assertEqual(sw.query_url("showrecorder.app"),
                         "https://www.googleapis.com/webmasters/v3/sites/sc-domain%3Ashowrecorder.app"
                         "/searchAnalytics/query")

    def test_a_url_prefix_property_is_url_encoded_whole(self):
        self.assertEqual(sw.query_url("skeyelab.com"),
                         "https://www.googleapis.com/webmasters/v3/sites/https%3A%2F%2Fskeyelab.com%2F"
                         "/searchAnalytics/query")


class RowsTests(unittest.TestCase):
    def test_rows_are_flattened_with_keys_named_by_dimension(self):
        response = {"rows": [{"keys": ["x32 usb", "https://showrecorder.app/guides/record/x32"], "clicks": 2,
                              "impressions": 40, "ctr": 0.05, "position": 6.25}]}
        self.assertEqual(sw.rows(response, ["query", "page"]),
                         [{"query": "x32 usb", "page": "https://showrecorder.app/guides/record/x32", "clicks": 2,
                           "impressions": 40, "ctr": 0.05, "position": 6.25}])

    def test_no_rows_is_an_empty_list(self):
        self.assertEqual(sw.rows({}, ["page"]), [])


class TableTests(unittest.TestCase):
    def test_a_table_that_hits_its_row_limit_says_it_was_capped(self):
        body = {"dimensions": ["query"], "rowLimit": 2}
        full = {"rows": [{"keys": ["a"], "clicks": 1, "impressions": 9, "ctr": 0.1, "position": 4},
                         {"keys": ["b"], "clicks": 0, "impressions": 3, "ctr": 0, "position": 9}]}
        self.assertTrue(sw.table(full, body)["capped"])
        self.assertFalse(sw.table({"rows": full["rows"][:1]}, body)["capped"])
        self.assertFalse(sw.table({}, body)["capped"])


class AiEngineTests(unittest.TestCase):
    def test_referrers_and_tags_name_their_engine(self):
        cases = {("$direct", "chatgpt.com"): "ChatGPT", ("chatgpt.com", ""): "ChatGPT", ("chat.openai.com", None): "ChatGPT",
                 ("search.yahoo.co.jp", "openai"): "ChatGPT", ("gemini.google.com", ""): "Gemini",
                 ("www.perplexity.ai", ""): "Perplexity", ("perplexity.ai", ""): "Perplexity", ("claude.ai", ""): "Claude",
                 ("copilot.microsoft.com", ""): "Copilot", ("edgeservices.bing.com", ""): "Copilot",
                 ("$direct", "perplexity"): "Perplexity", ("chat.deepseek.com", ""): "DeepSeek", ("grok.com", ""): "Grok",
                 ("www.meta.ai", ""): "Meta AI"}
        for (ref, utm), engine in cases.items():
            self.assertEqual(sw.ai_engine(ref, utm), engine, (ref, utm))

    def test_search_engines_and_social_are_not_ai(self):
        for ref, utm in [("www.google.com", ""), ("www.bing.com", ""), ("facebook.com", "facebook"), ("$direct", ""),
                         ("showrecorder.app", ""), (None, None), ("duckduckgo.com", "")]:
            self.assertIsNone(sw.ai_engine(ref, utm), (ref, utm))


class AiTablesTests(unittest.TestCase):
    def test_visits_are_summed_per_page_and_engine_in_each_window(self):
        today = datetime.date(2026, 12, 14)
        rows = [["2026-12-13", "showrecorder.app", "/mixers/x32", "$direct", "chatgpt.com", 3],
                ["2026-12-01", "showrecorder.app", "/mixers/x32", "chatgpt.com", "", 2],
                ["2026-11-01", "showrecorder.app", "/mixers/x32", "$direct", "chatgpt.com", 4],
                ["2026-12-13", "showrecorder.app", "/mixers/x32", "www.google.com", "", 50],
                ["2026-12-10", "soundcheckplayer.app", "/", "gemini.google.com", "", 1],
                ["2026-09-01", "showrecorder.app", "/", "chatgpt.com", "", 9]]
        t = sw.ai_tables(rows, today)
        self.assertEqual(t["window"], {"start": "2026-11-16", "end": "2026-12-13", "before_start": "2026-10-19",
                                       "before_end": "2026-11-15"})
        self.assertEqual(t["pages"], [{"site": "showrecorder.app", "page": "/mixers/x32", "engine": "ChatGPT", "visits": 5},
                                      {"site": "soundcheckplayer.app", "page": "/", "engine": "Gemini", "visits": 1}])
        self.assertEqual(t["pages_before"], [{"site": "showrecorder.app", "page": "/mixers/x32", "engine": "ChatGPT",
                                              "visits": 4}])
        self.assertEqual(len(t["daily"]), 4)  # the 90-day rows from AI engines; Sep 1 is older than 90 days



class WwwTests(unittest.TestCase):
    def test_a_www_host_counts_for_its_site(self):
        rows = [["2026-12-10", "www.getdeckbridge.app", "/", "chatgpt.com", "", 2],
                ["2026-12-11", "getdeckbridge.app", "/", "chatgpt.com", "", 1]]
        self.assertEqual(sw.ai_tables(rows, D(2026, 12, 14))["pages"],
                         [{"site": "getdeckbridge.app", "page": "/", "engine": "ChatGPT", "visits": 3}])


class PullAiTests(unittest.TestCase):
    def setUp(self):
        self.real = sw.posthog_query

    def tearDown(self):
        sw.posthog_query = self.real

    def test_each_posthog_project_is_asked_for_its_own_sites_ai_visits_over_90_days(self):
        seen = {}

        def fake(project, sql):
            seen[project] = sql
            return [["2026-12-10", "showrecorder.app" if project == "Owned Sites" else "southbend.tech", "/",
                     "chatgpt.com", "", 2]]
        sw.posthog_query = fake
        t = sw.pull_ai(D(2026, 12, 14))
        self.assertEqual(set(seen), {"Owned Sites", "southbend.tech"})
        for text in ("'showrecorder.app'", "'soundcheckplayer.app'", "'www.getdeckbridge.app'",
                     "toDate('2026-09-15')", "toDate('2026-12-13')", "'chatgpt.com'", "'perplexity'"):
            self.assertIn(text, seen["Owned Sites"])
        self.assertNotIn("southbend", seen["Owned Sites"])
        self.assertIn("'southbend.tech'", seen["southbend.tech"])
        for text in ("'glenview-ultimate.org'", "'ericdahl.dev'", "'skeyelab.com'", "'www.skeyelab.com'"):
            self.assertIn(text, seen["Owned Sites"])
            self.assertNotIn(text, seen["southbend.tech"])
        for sql in seen.values():  # DeluQ's site has no analytics
            self.assertNotIn("github.io", sql)
        self.assertEqual(sorted(p["site"] for p in t["pages"]), ["showrecorder.app", "southbend.tech"])
        self.assertFalse(t["capped"])

    def test_one_project_failing_keeps_the_others_numbers_and_names_it(self):
        def fake(project, sql):
            if project == "southbend.tech":
                raise StopIteration
            return [["2026-12-10", "showrecorder.app", "/", "chatgpt.com", "", 2]]
        sw.posthog_query = fake
        t = sw.pull_ai(D(2026, 12, 14))
        self.assertEqual(t["errors"], {"southbend.tech": "StopIteration"})
        self.assertEqual(t["pages"][0]["visits"], 2)

    def test_a_full_page_from_any_project_is_flagged_capped(self):
        sw.posthog_query = lambda project, sql: ([["2026-12-10", "southbend.tech", "/", "chatgpt.com", "", 1]]
                                                 * (sw.AI_ROW_LIMIT if project == "southbend.tech" else 1))
        self.assertTrue(sw.pull_ai(D(2026, 12, 14))["capped"])


class MainTests(unittest.TestCase):
    def test_a_posthog_failure_keeps_the_search_tables_and_records_only_the_error_type(self):
        import json, os, tempfile
        from unittest import mock

        def boom(sql):
            raise RuntimeError("Bearer phx_FAKESECRET")
        with tempfile.TemporaryDirectory() as d, \
                mock.patch.dict(os.environ, {"GSC_SERVICE_ACCOUNT_JSON": "{}"}), \
                mock.patch.object(sw, "gsc_token", lambda info: "t"), \
                mock.patch.object(sw, "pull", lambda today, token: {"sites": {"showrecorder.app": {"error": "x"}}}), \
                mock.patch.object(sw, "posthog_query", lambda project, sql: boom(sql)), \
                mock.patch("builtins.print"):
            path = os.path.join(d, "data.json")
            sw.main(path)
            text = open(path).read()
        data = json.loads(text)
        self.assertEqual(data["sites"], {"showrecorder.app": {"error": "x"}})
        self.assertEqual(data["ai_referrals"], {"error": "RuntimeError"})
        self.assertNotIn("FAKESECRET", text)


if __name__ == "__main__":
    unittest.main()
