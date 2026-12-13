import unittest

import seo_weekly_notify as sn


class DiscordTests(unittest.TestCase):
    def test_short_summary_is_posted_as_is_with_no_mentions(self):
        body = sn.discord_body("Two PRs opened.")
        self.assertEqual(body, {"content": "Weekly search job\n\nTwo PRs opened.", "allowed_mentions": {"parse": []}})

    def test_long_summary_is_cut_to_discords_limit_and_says_so(self):
        content = sn.discord_body("x" * 5000)["content"]
        self.assertLessEqual(len(content), 2000)
        self.assertTrue(content.endswith("(cut; the full summary is on hermes)"))


class TodoTests(unittest.TestCase):
    def test_todo_carries_the_summary_and_the_pr_links_it_names(self):
        text = ("ShowRecorder: https://github.com/ericdahl-dev/ShowRecorder/pull/1400 retitles the SQ guide.\n"
                "SoundcheckPlayer: https://github.com/ericdahl-dev/SoundcheckPlayer/pull/200 adds a FAQ.")
        args = sn.todo_args(text, "2026-12-14")
        self.assertEqual(args["title"], "Review this week's search PRs (2026-12-14)")
        self.assertEqual(args["project"], "ShowRecorder")
        self.assertEqual(args["priority"], "this_week")
        self.assertEqual(args["links"], ["https://github.com/ericdahl-dev/ShowRecorder/pull/1400",
                                         "https://github.com/ericdahl-dev/SoundcheckPlayer/pull/200"])
        self.assertIn("retitles the SQ guide", args["steps"])
        self.assertEqual(args["logged_by"], "hermes seo-weekly")


if __name__ == "__main__":
    unittest.main()
