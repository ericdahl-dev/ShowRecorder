#!/usr/bin/env python3
"""Tests for support_alert.py: which waiting threads are posted, and what the post says. No network, no keys.
Run: python3 scripts/test_support_alert.py"""
import datetime, os, sys, unittest

sys.dont_write_bytecode = True  # scripts/__pycache__ is tracked; running the tests mustn't change it

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import support_alert as sa

NOW = datetime.datetime(2026, 11, 28, 21, 0, tzinfo=datetime.timezone.utc)
A = {"id": 31, "inbox": "ShowRecorder", "subject": "Help with my X32", "status": "open", "since": "2026-11-28T20:15+00:00"}
B = {"id": 32, "inbox": "ShowRecorder Website", "subject": None, "status": "pending", "since": "2026-11-25T09:00+00:00"}


class ToPostTests(unittest.TestCase):
    def test_a_new_waiting_thread_is_posted_once(self):
        fresh, keep = sa.to_post([A], {})
        self.assertEqual(fresh, [A])
        fresh, _ = sa.to_post([A], keep)
        self.assertEqual(fresh, [])

    def test_a_thread_waiting_again_after_a_reply_is_posted_again(self):
        _, keep = sa.to_post([A], {})
        later = dict(A, since="2026-11-29T10:00+00:00")
        fresh, _ = sa.to_post([later], keep)
        self.assertEqual(fresh, [later])

    def test_answered_threads_are_forgotten(self):
        _, keep = sa.to_post([A, B], {})
        _, keep = sa.to_post([B], keep)
        self.assertEqual(keep, {"32": B["since"]})
        fresh, _ = sa.to_post([A, B], keep)
        self.assertEqual(fresh, [A])


class MessageTests(unittest.TestCase):
    def test_says_how_many_wait_and_links_each_new_one(self):
        text = sa.message([A], 2, 1, NOW)
        self.assertIn("2 threads waiting on a reply", text)
        self.assertIn("#31 in ShowRecorder, waiting 45 min: <https://chatwoot.ericdahl.dev/app/accounts/1/conversations/31>", text)

    def test_names_soundcheckplayer_threads_by_their_inbox(self):
        sp = {"id": 40, "inbox": "SoundcheckPlayer Website", "subject": None, "status": "open",
              "since": "2026-11-28T20:15+00:00"}
        text = sa.message([sp], 1, 1, NOW)
        self.assertTrue(text.startswith("**Support:**"))
        self.assertIn("#40 in SoundcheckPlayer Website", text)

    def test_never_holds_the_subject(self):
        self.assertNotIn("X32", sa.message([A], 1, 1, NOW))

    def test_one_thread_is_singular(self):
        self.assertIn("1 thread waiting", sa.message([A], 1, 1, NOW))

    def test_waits_read_in_minutes_hours_or_days(self):
        self.assertEqual(sa.waited("2026-11-28T20:59+00:00", NOW), "1 min")
        self.assertEqual(sa.waited("2026-11-28T15:00+00:00", NOW), "6 h")
        self.assertEqual(sa.waited(B["since"], NOW), "3 days")


if __name__ == "__main__":
    unittest.main()
