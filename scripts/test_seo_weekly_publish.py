import os
import subprocess
import tempfile
import unittest

import seo_weekly_publish as sp

GOOD = {"repo": "ShowRecorder", "branch": "seo-weekly/2026-12-14-sq-title", "title": "Website: SQ guide title",
        "body": "Why: 900 impressions, 0.4% click rate."}


class EntryTests(unittest.TestCase):
    def test_a_well_formed_entry_passes(self):
        self.assertEqual(sp.entry_problems(GOOD), [])

    def test_only_the_two_site_repos_are_allowed(self):
        self.assertIn("repo", " ".join(sp.entry_problems({**GOOD, "repo": "ops"})))

    def test_branch_must_be_a_seo_weekly_branch(self):
        for branch in ["main", "seo-weekly/x", "seo-weekly/2026-12-14-a b", "seo-weekly/2026-12-14-x/../main",
                       "refs/heads/main", "seo-weekly/2026-12-14-" + "a" * 60]:
            self.assertTrue(sp.entry_problems({**GOOD, "branch": branch}), branch)

    def test_title_is_one_short_line(self):
        self.assertTrue(sp.entry_problems({**GOOD, "title": ""}))
        self.assertTrue(sp.entry_problems({**GOOD, "title": "a\nb"}))
        self.assertTrue(sp.entry_problems({**GOOD, "title": "x" * 121}))

    def test_body_must_be_text(self):
        self.assertTrue(sp.entry_problems({**GOOD, "body": None}))
        self.assertTrue(sp.entry_problems({**GOOD, "body": "x" * 20001}))

    def test_missing_fields_are_problems_not_crashes(self):
        self.assertTrue(sp.entry_problems({}))
        self.assertTrue(sp.entry_problems("not a dict"))


class SelectTests(unittest.TestCase):
    def test_at_most_three_are_kept_and_the_rest_are_refused(self):
        entries = [{**GOOD, "branch": f"seo-weekly/2026-12-14-p{i}"} for i in range(5)]
        keep, refused = sp.select(entries)
        self.assertEqual([e["branch"] for e in keep], [f"seo-weekly/2026-12-14-p{i}" for i in range(3)])
        self.assertEqual(len(refused), 2)

    def test_a_repeated_branch_is_refused(self):
        keep, refused = sp.select([GOOD, dict(GOOD)])
        self.assertEqual(len(keep), 1)
        self.assertEqual(len(refused), 1)

    def test_bad_entries_are_refused_without_using_a_slot(self):
        entries = [{**GOOD, "repo": "ops"}] + [{**GOOD, "branch": f"seo-weekly/2026-12-14-p{i}"} for i in range(3)]
        keep, refused = sp.select(entries)
        self.assertEqual(len(keep), 3)
        self.assertEqual(len(refused), 1)


class PathTests(unittest.TestCase):
    def test_website_sources_are_allowed(self):
        self.assertEqual(sp.path_problems(["website/app/mixers/[slug]/page.tsx", "website/lib/pageDates.ts",
                                           "website/tests/faq.test.ts", "website/components/Faq.tsx",
                                           "website/app/guides/x/page.mdx", "website/app/globals.css"]), [])

    def test_anything_outside_the_website_is_refused(self):
        for path in ["App/ShowRecorderApp.swift", ".github/workflows/ci.yml", "scripts/verify.sh", "CLAUDE.md",
                     ".claude/agents/testing-reality-checker.md", "project.yml"]:
            self.assertTrue(sp.path_problems([path]), path)

    def test_dependencies_build_and_server_files_in_the_website_are_refused(self):
        for path in ["website/package.json", "website/package-lock.json", "website/nginx.conf",
                     "website/nginx/redirects.conf", "website/Dockerfile", "website/next.config.ts",
                     "website/.npmrc", "website/.github/x.yml", "website/.yarnrc.yml", "website/vitest.config.mts",
                     "website/eslint.config.mjs", "website/scripts/page-dates.mjs", "website/lib/run.sh",
                     "website/app/.env", "website/lib/x.config.ts", "website/app/../package.json",
                     "website/public/logo.png", "website/mdx-components.tsx", "website/app/package.json",
                     "website/lib/tsconfig.json", "website/lib/tsconfig.base.json"]:
            self.assertTrue(sp.path_problems([path]), path)

    def test_an_empty_change_is_refused(self):
        self.assertTrue(sp.path_problems([]))


class SizeTests(unittest.TestCase):
    def test_small_changes_pass_and_big_ones_are_refused(self):
        self.assertEqual(sp.size_problems(commits=2, changed_lines=120), [])
        self.assertTrue(sp.size_problems(commits=11, changed_lines=10))
        self.assertTrue(sp.size_problems(commits=1, changed_lines=401))


class BranchCheckTests(unittest.TestCase):
    """Real git repos: an origin, the agent's clone with a branch, and the clean clone that fetches it."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        root = self.tmp.name
        self.origin = os.path.join(root, "origin.git")
        self.vm = os.path.join(root, "vm")
        self.clean = os.path.join(root, "clean")
        env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t",
                   GIT_COMMITTER_EMAIL="t@t")
        self.run_git = lambda *a: subprocess.run(["git", *a], check=True, capture_output=True, env=env)
        self.run_git("init", "-q", "--bare", "-b", "main", self.origin)
        self.run_git("clone", "-q", self.origin, self.vm)
        self.write("website/app/page.tsx", "old\n")
        self.run_git("-C", self.vm, "add", "-A")
        self.run_git("-C", self.vm, "commit", "-qm", "base")
        self.run_git("-C", self.vm, "push", "-q", "origin", "main")
        self.run_git("clone", "-q", self.origin, self.clean)
        self.run_git("-C", self.vm, "checkout", "-qb", "seo-weekly/2026-12-14-x")

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, path, text):
        full = os.path.join(self.vm, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w") as f:
            f.write(text)

    def commit(self, path, text):
        self.write(path, text)
        self.run_git("-C", self.vm, "add", "-A")
        self.run_git("-C", self.vm, "commit", "-qm", "change")

    def bundle(self):
        path = os.path.join(self.tmp.name, "out.bundle")
        self.run_git("-C", self.vm, "bundle", "create", path, "--branches=seo-weekly/*", "--not", "origin/main")
        return path

    def check(self):
        return sp.check_branch(self.clean, self.bundle(), "seo-weekly/2026-12-14-x")

    def test_a_small_website_change_passes(self):
        self.commit("website/app/page.tsx", "new\n")
        self.assertEqual(self.check(), [])

    def test_a_file_renamed_into_the_website_is_refused(self):
        self.commit("scripts/verify.sh", "x\n" * 50)
        self.run_git("-C", self.vm, "push", "-q", "origin", "HEAD:main")
        self.run_git("-C", self.clean, "pull", "-q")
        self.run_git("-C", self.vm, "fetch", "-q")
        self.run_git("-C", self.vm, "mv", "scripts/verify.sh", "website/app/verify.ts")
        self.run_git("-C", self.vm, "commit", "-qm", "move")
        self.assertTrue(self.check())

    def test_a_symlink_is_refused(self):
        os.symlink("/etc/passwd", os.path.join(self.vm, "website", "app", "leak.ts"))
        self.run_git("-C", self.vm, "add", "-A")
        self.run_git("-C", self.vm, "commit", "-qm", "link")
        self.assertTrue(self.check())

    def test_a_binary_file_is_refused(self):
        with open(os.path.join(self.vm, "website", "app", "x.json"), "wb") as f:
            f.write(bytes(range(256)) * 4)
        self.run_git("-C", self.vm, "add", "-A")
        self.run_git("-C", self.vm, "commit", "-qm", "bin")
        self.assertTrue(self.check())

    def test_hermes_publishes_one_commit_of_its_own_without_the_agents_history(self):
        self.commit("website/app/leak.ts", "k = 'sk-" + "B" * 40 + "'\n")
        self.run_git("-C", self.vm, "rm", "-q", "website/app/leak.ts")
        self.run_git("-C", self.vm, "commit", "-qm", "key sk-" + "C" * 40)
        self.commit("website/app/page.tsx", "new\n")
        self.assertEqual(self.check(), [])
        sha = sp.squash(self.clean, "seo-weekly/2026-12-14-x", "Website: a title")
        parents = subprocess.run(["git", "-C", self.clean, "rev-list", "--parents", "-n1", sha], check=True,
                                 capture_output=True, text=True).stdout.split()
        main = subprocess.run(["git", "-C", self.clean, "rev-parse", "origin/main"], check=True,
                              capture_output=True, text=True).stdout.strip()
        self.assertEqual(parents[1:], [main])
        log = subprocess.run(["git", "-C", self.clean, "log", "-p", "--format=%an %ae%n%B", f"{main}..{sha}"],
                             check=True, capture_output=True, text=True).stdout
        self.assertNotIn("sk-", log)
        self.assertIn("Website: a title", log)
        self.assertIn("new", log)

    def test_a_secret_in_an_added_line_is_refused(self):
        self.commit("website/app/page.tsx", "const k = 'sk-proj-" + "a" * 40 + "'\n")
        self.assertTrue(self.check())

    def test_a_change_outside_the_website_is_refused(self):
        self.commit("scripts/verify.sh", "evil\n")
        self.assertTrue(self.check())

    def test_a_hook_in_the_agents_clone_never_runs_here(self):
        marker = os.path.join(self.tmp.name, "ran")
        hooks = os.path.join(self.clean, ".git", "hooks")
        for name in ("post-checkout", "reference-transaction", "post-merge"):
            with open(os.path.join(hooks, name), "w") as f:
                f.write(f"#!/bin/sh\ntouch {marker}\n")
            os.chmod(os.path.join(hooks, name), 0o755)
        self.commit("website/app/page.tsx", "new\n")
        self.check()
        self.assertFalse(os.path.exists(marker))


class SecretTests(unittest.TestCase):
    def test_key_shapes_are_found(self):
        for text in ["sk-proj-" + "A" * 30, "sk-ant-oat01-" + "b" * 30, "ghp_" + "c" * 36, "github_pat_" + "d" * 40,
                     "-----BEGIN RSA PRIVATE KEY-----", "AKIA" + "E" * 16, "xoxb-1234-5678-abcdefghij"]:
            self.assertTrue(sp.secret_problems(text), text)

    def test_a_known_value_is_found_even_without_a_known_shape(self):
        self.assertTrue(sp.secret_problems("hello plainvalue123456 there", known=["plainvalue123456"]))

    def test_ordinary_text_passes(self):
        self.assertEqual(sp.secret_problems("The X32 records 32 channels over USB at 48 kHz."), [])

    def test_an_entry_with_a_secret_in_its_body_is_refused(self):
        keep, refused = sp.select([{**GOOD, "body": "key: sk-proj-" + "a" * 40}])
        self.assertEqual(keep, [])
        self.assertEqual(len(refused), 1)


class SafeReadTests(unittest.TestCase):
    def test_a_symlinked_file_is_not_read(self):
        with tempfile.TemporaryDirectory() as tmp:
            secret = os.path.join(tmp, "secret")
            with open(secret, "w") as f:
                f.write("[]")
            link = os.path.join(tmp, "prs.json")
            os.symlink(secret, link)
            with self.assertRaises(OSError):
                sp.read_regular(link)

    def test_a_regular_file_is_read(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = os.path.join(tmp, "prs.json")
            with open(path, "w") as f:
                f.write("[]")
            self.assertEqual(sp.read_regular(path), "[]")


if __name__ == "__main__":
    unittest.main()
