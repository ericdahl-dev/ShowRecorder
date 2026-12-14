import os
import subprocess
import tempfile
import unittest
from unittest import mock

import seo_weekly_publish as sp

GOOD = {"repo": "ShowRecorder", "branch": "seo-weekly/2026-12-14-sq-title", "title": "Website: SQ guide title",
        "body": "Why: 900 impressions, 0.4% click rate."}


class EntryTests(unittest.TestCase):
    def test_a_well_formed_entry_passes(self):
        self.assertEqual(sp.entry_problems(GOOD), [])

    def test_only_the_seven_site_repos_are_allowed(self):
        self.assertIn("repo", " ".join(sp.entry_problems({**GOOD, "repo": "ops"})))
        self.assertEqual(sp.entry_problems({**GOOD, "repo": "skeyelab.com_static"}), [])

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


class FailureLineTests(unittest.TestCase):
    def test_a_git_failure_names_only_its_subcommand(self):
        import subprocess as sub
        cmd = ["git", "-c", "core.hooksPath=/dev/null", "-c", "x=y", "-C", "/scratch/repo", "push", "-q",
               "https://github.com/o/r.git", "abc:refs/heads/b"]
        line = sp.failure_line("r", "b", sub.CalledProcessError(1, cmd, stderr="denied"))
        self.assertEqual(line, "failed r b: push exited 1: denied")

    def test_another_failure_shows_its_first_words(self):
        import subprocess as sub
        line = sp.failure_line("r", "b", sub.CalledProcessError(2, ["/usr/bin/gh", "pr", "create", "--body", "x"]))
        self.assertEqual(line, "failed r b: /usr/bin/gh pr create exited 2: ")


class PublishTests(unittest.TestCase):
    """publish() with git, the token and gh replaced: which base branch each repo's PR goes to."""

    def opened_base(self, repo):
        from unittest import mock
        calls = []

        def run(cmd, **kwargs):
            calls.append(cmd)
            return subprocess.CompletedProcess(cmd, 0, stdout="https://github.com/o/r/pull/1\n", stderr="")
        with mock.patch.object(sp, "squash", lambda clean, branch, title: "abc"), \
                mock.patch.object(sp, "app_token", lambda r: "token"), \
                mock.patch.object(sp, "git", lambda *a, **k: ""), \
                mock.patch.object(sp.subprocess, "run", run):
            sp.publish({**GOOD, "repo": repo}, "/scratch/clean", dry_run=False)
        create = next(cmd for cmd in calls if cmd[1:3] == ["pr", "create"])
        return create[create.index("--base") + 1]

    def test_prs_go_to_main(self):
        self.assertEqual(self.opened_base("ShowRecorder"), "main")

    def test_skeyelab_prs_go_to_master(self):
        self.assertEqual(self.opened_base("skeyelab.com_static"), "master")


class AppTokenTests(unittest.TestCase):
    def test_the_token_asks_only_for_what_the_app_has(self):
        # The ericdahl-desk-agents App has Contents and Pull requests access but no Issues access, so GitHub refuses a
        # token that asks for issues (it did for every repo on 2026-12-13). Pull requests write covers the label.
        calls = []
        run = lambda args, **k: calls.append(args) or subprocess.CompletedProcess(args, 0, "tok\n", "")
        with mock.patch.object(sp.subprocess, "run", run):
            self.assertEqual(sp.app_token("skeyelab.com_static"), "tok")
        perms = calls[0][calls[0].index("--permissions") + 1]
        self.assertEqual(perms, "contents=write,pull_requests=write")
        self.assertEqual(calls[0][1:4], ["Skeyelab", "--repo", "skeyelab.com_static"])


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
        # No background gc or maintenance, which could still be writing when tearDown removes the folder.
        env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t",
                   GIT_COMMITTER_EMAIL="t@t", GIT_CONFIG_COUNT="2", GIT_CONFIG_KEY_0="gc.auto",
                   GIT_CONFIG_VALUE_0="0", GIT_CONFIG_KEY_1="maintenance.auto", GIT_CONFIG_VALUE_1="false")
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
        return sp.check_branch(self.clean, self.bundle(), "seo-weekly/2026-12-14-x", "ShowRecorder")

    def test_each_repo_checks_its_own_page_sources(self):
        self.commit("website/index.html", "<title>x</title>\n")
        self.assertEqual(sp.check_branch(self.clean, self.bundle(), "seo-weekly/2026-12-14-x", "deckbridge"), [])
        self.assertTrue(sp.check_branch(self.clean, self.bundle(), "seo-weekly/2026-12-14-x", "ShowRecorder"))

    def test_a_dry_run_clones_hermes_mirror_and_would_open_the_pr(self):
        import json
        self.commit("website/app/page.tsx", "new\n")
        out = os.path.join(self.tmp.name, "out")
        mirrors = os.path.join(self.tmp.name, "mirrors")
        os.makedirs(out)
        os.makedirs(mirrors)
        os.rename(self.bundle(), os.path.join(out, "ShowRecorder.bundle"))
        os.symlink(self.origin, os.path.join(mirrors, "ShowRecorder.git"))
        with open(os.path.join(out, "prs.json"), "w") as f:
            json.dump([{**GOOD, "branch": "seo-weekly/2026-12-14-x"}], f)
        results = os.path.join(self.tmp.name, "published.txt")
        sp.main(os.path.join(out, "prs.json"), out, mirrors, os.path.join(self.tmp.name, "scratch"), results,
                dry_run=True)
        with open(results) as f:
            self.assertEqual(f.read(), "would open: ShowRecorder seo-weekly/2026-12-14-x: Website: SQ guide title\n")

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

    def test_an_added_script_tag_is_refused_but_structured_data_passes(self):
        for ok in ('<script type="application/ld+json">{}</script>', "<script type='application/ld+json'>",
                   '<script type=application/ld+json>{}</script>', '<p>Turn it on = done.</p>',
                   '<script key="faq" type="application/ld+json" dangerouslySetInnerHTML={{ __html: x }} />',
                   '<script\n  type="application/ld+json"\n  dangerouslySetInnerHTML={{ __html: x }}\n/>'):
            self.commit("website/app/page.tsx", ok + "\n")
            self.assertEqual(self.check(), [], ok)
        for tag in ('<script src="https://x.example/a.js"></script>', "<SCRIPT>alert(1)</SCRIPT>",
                    '<Script id="x" strategy="afterInteractive">',
                    '<script src="https://evil.example/a.js" data-x="application/ld+json"></script>',
                    '<script type="module" class="application/ld+json">x</script>',
                    '<script data-type="application/ld+json">x</script>',
                    '<script type="application/ld+json" src="https://evil.example/a.js"></script>',
                    '<script title="type=application/ld+json">alert(1)</script>',
                    """<script type="text/javascript" x='type="application/ld+json"'>alert(1)</script>""",
                    '<script type="text/javascript" type="application/ld+json">x</script>',
                    '<img src=x onerror="alert(1)">', '<button onClick={() => go()}>Go</button>',
                    '<a href="javascript:alert(1)">x</a>'):
            self.commit("website/app/page.tsx", tag + "\n")
            self.assertTrue(self.check(), tag)

    def test_each_code_running_addition_is_named_on_its_own(self):
        # The branch test above stacks its commits, so after the first refusal it can't tell the rest apart.
        for text in ('<script src="https://x.example/a.js"></script>', '<img src=x onerror="alert(1)">',
                     '<a href="javascript:alert(1)">x</a>', '<a href="&#106;avascript:alert(1)">x</a>',
                     '<a href="java&#x09;script:alert(1)">x</a>', '<a href="java\tscript:alert(1)">x</a>',
                     '<a href="javascript&colon;alert(1)">x</a>', '<a href="JAVA\nSCRIPT:alert(1)">x</a>'):
            self.assertTrue(sp.script_problems(text), text)
        self.assertEqual(sp.script_problems('<a href="/mixers/x32">The X32 &amp; its scripts: a guide</a>'), [])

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
