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


class EmailTests(unittest.TestCase):
    def test_email_names_the_week_and_carries_the_summary(self):
        msg = sn.email_message("Two PRs opened.", "2026-12-14", "hermes@example.dev", "eric@example.com")
        self.assertEqual(msg["Subject"], "Weekly search job (2026-12-14)")
        self.assertEqual((msg["From"], msg["To"]), ("hermes@example.dev", "eric@example.com"))
        self.assertIn("Two PRs opened.", msg.get_content())


class DeliverTests(unittest.TestCase):
    def setUp(self):
        self.calls = []

    def channel(self, name, fail=False):
        def send(summary):
            self.calls.append(name)
            if fail:
                raise OSError(f"{name} down")
        return send

    def test_email_and_discord_both_go_when_both_are_set(self):
        sent = sn.deliver("x", {"SEO_WEEKLY_EMAIL_TO": "a", "DISCORD_HERMES_WEBHOOK": "u"}, self.channel("email"),
                          self.channel("discord"), self.channel("todo"))
        self.assertEqual(self.calls, ["email", "discord"])
        self.assertEqual(sent, "emailed; posted to Discord")

    def test_email_alone_is_enough_without_a_webhook(self):
        sn.deliver("x", {"SEO_WEEKLY_EMAIL_TO": "a"}, self.channel("email"), self.channel("discord"),
                   self.channel("todo"))
        self.assertEqual(self.calls, ["email"])

    def test_a_todo_only_when_nothing_else_got_through(self):
        sent = sn.deliver("x", {"SEO_WEEKLY_EMAIL_TO": "a", "DISCORD_HERMES_WEBHOOK": "u"},
                          self.channel("email", fail=True), self.channel("discord", fail=True), self.channel("todo"))
        self.assertEqual(self.calls, ["email", "discord", "todo"])
        self.assertIn("todo", sent)

    def test_with_nothing_set_it_logs_a_todo(self):
        sn.deliver("x", {}, self.channel("email"), self.channel("discord"), self.channel("todo"))
        self.assertEqual(self.calls, ["todo"])

if __name__ == "__main__":
    unittest.main()
