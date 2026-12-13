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


class RpcTests(unittest.TestCase):
    def test_a_json_rpc_error_is_a_failure(self):
        with self.assertRaises(RuntimeError):
            sn.check_rpc('{"jsonrpc":"2.0","id":1,"error":{"code":-32602,"message":"bad"}}')
        with self.assertRaises(RuntimeError):
            sn.check_rpc('event: message\ndata: {"jsonrpc":"2.0","id":1,"result":{"isError":true,"content":[]}}\n')

    def test_a_tool_result_is_success(self):
        sn.check_rpc('event: message\ndata: {"jsonrpc":"2.0","id":1,"result":{"content":[{"type":"text"}]}}\n')
        sn.check_rpc('{"jsonrpc":"2.0","id":1,"result":{"content":[]}}')


class FallbackTests(unittest.TestCase):
    def test_a_failed_discord_post_falls_back_to_a_todo(self):
        calls = []

        def discord(summary):
            calls.append("discord")
            raise OSError("webhook gone")

        sent = sn.deliver("x", {"DISCORD_HERMES_WEBHOOK": "u"}, discord, lambda s: calls.append("todo"))
        self.assertEqual(calls, ["discord", "todo"])
        self.assertIn("todo", sent)

    def test_without_a_webhook_it_goes_straight_to_a_todo(self):
        calls = []
        sn.deliver("x", {}, lambda s: calls.append("discord"), lambda s: calls.append("todo"))
        self.assertEqual(calls, ["todo"])


if __name__ == "__main__":
    unittest.main()
