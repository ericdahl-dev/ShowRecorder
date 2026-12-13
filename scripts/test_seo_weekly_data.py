import datetime
import unittest

import seo_weekly_data as sw

D = datetime.date


class PullPlanTests(unittest.TestCase):
    def test_reads_both_app_sites(self):
        self.assertEqual(sw.SITES, ("showrecorder.app", "soundcheckplayer.app"))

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


if __name__ == "__main__":
    unittest.main()
