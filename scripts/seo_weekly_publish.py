"""Publishes the weekly search job's branches (scripts/hermes/README.md, "Weekly search job"). Runs on hermes, outside
the devvm VM where the agent worked, and is the only step with a GitHub login that can write.

The agent commits to local branches, and lists them in `prs.json`:
    [{"repo": "ShowRecorder", "branch": "seo-weekly/2026-12-14-sq-title", "title": "...", "body": "..."}]
The VM script then bundles each repo's `seo-weekly/*` branches into `<repo>.bundle`. The wrapper copies `prs.json` and
the bundles out of the VM's folder (refusing symlinks) after the VM has stopped, and this script treats all of it as
untrusted. For each entry it:
- checks the repo, branch name, title and body, and scans the text for secrets;
- fetches the branch from the bundle into a fresh clone of hermes's own mirror of the repo (made by the wrapper this
  run, from GitHub), with git hooks off (a bundle is a plain file, so no config of the agent's repo is ever read);
- refuses anything but the page sources the repo allows (seo_weekly_sites.py); renames, symlinks, submodules and
  binary files; secrets, script tags (other than structured data), event handlers or javascript: links in added
  lines; and more than a small change;
- squashes it into one commit made on hermes (so the agent's commit history and messages never leave hermes);
- pushes that and opens a PR labeled `seo-weekly` as the ericdahl-desk-agents GitHub App, with a token for that one
  repo.
It never merges, never touches a repo's default branch and never tags. At most 3 PRs a run. Each result line is written as it
happens, so a crash still leaves the PRs already opened on record.

    python3 scripts/seo_weekly_publish.py PRS_JSON BUNDLE_DIR MIRROR_DIR SCRATCH_DIR RESULTS_TXT [--dry-run]

MIRROR_DIR holds `<repo>.git`, a bare clone of each repo's default branch, kept there as `main` whatever GitHub calls
it (the wrapper's fetch_mirror), so `origin/main` below is that branch. PRs go to its real name (base_branch).
"""
import base64
import html
import json
import os
import re
import shutil
import subprocess
import sys

from seo_weekly_sites import SITES, base_branch, page_problems

REPOS = tuple(SITES)
MAX_PRS = 3
MAX_COMMITS = 10
MAX_CHANGED_LINES = 400
BRANCH = re.compile(r"seo-weekly/\d{4}-\d{2}-\d{2}-[a-z0-9][a-z0-9-]{0,39}")
SECRET = re.compile(r"sk-[A-Za-z0-9_-]{20,}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}"
                    r"|-----BEGIN [A-Z ]*PRIVATE KEY-----|AKIA[0-9A-Z]{16}|xox[abposr]-[A-Za-z0-9-]{10,}")
# A script tag the agent adds runs on the live site. Structured data is the only kind allowed: a tag whose own type
# attribute is application/ld+json, with no src. A text check of added lines, so it backs up review, not replaces it
# (a script made with createElement or dangerouslySetInnerHTML has no tag to find).
# Event-handler attributes (onerror=, onClick=) and javascript: links run code too, so added lines may hold none.
SCRIPT_OPEN = re.compile(r"<script\b([^>]*)", re.IGNORECASE)
ATTRIBUTE = re.compile(r"""([^\s"'>/=]+)(?:\s*=\s*("[^"]*"|'[^']*'|[^\s"'>]+))?""")
EVENT_HANDLER = re.compile(r"(?<![\w-])on[a-z]+\s*=", re.IGNORECASE)
JAVASCRIPT_URL = re.compile(r"javascript\s*:", re.IGNORECASE)


def attributes(tag_text):
    """A tag's attributes as a browser reads them: name -> unquoted value, keeping the first of a repeated name."""
    found = {}
    for name, value in ATTRIBUTE.findall(tag_text):
        found.setdefault(name.lower(), value[1:-1] if value[:1] in "\"'" and len(value) > 1 else value)
    return found


def script_problems(added_text):
    problems = []
    for tag_text in SCRIPT_OPEN.findall(added_text):
        attrs = attributes(tag_text)
        if attrs.get("type", "").strip().lower() != "application/ld+json" or "src" in attrs:
            problems.append("adds a script tag other than structured data (type application/ld+json, no src)")
            break
    if EVENT_HANDLER.search(added_text):
        problems.append("adds an event-handler attribute (on...=)")
    # Read as a browser reads a link: character references decoded (&#106;, &colon;), tabs and newlines dropped.
    if JAVASCRIPT_URL.search(re.sub(r"[\t\n\r]", "", html.unescape(added_text))):
        problems.append("adds a javascript: link")
    return problems


LABEL = "seo-weekly"


def secret_problems(text, known=()):
    found = [m.group(0)[:6] + "…" for m in SECRET.finditer(text or "")]
    found += ["a known secret value" for value in known if value and len(value) >= 12 and value in (text or "")]
    return [f"looks like a secret ({', '.join(found)})"] if found else []


def known_secrets():
    """Values the agent could have seen, which hermes holds at run time (doppler run)."""
    return [os.environ.get(name, "") for name in ("OPENAI_API_KEY", "CLAUDE_CODE_OAUTH_TOKEN")]


def entry_problems(entry):
    if not isinstance(entry, dict):
        return ["entry is not an object"]
    problems = []
    if entry.get("repo") not in REPOS:
        problems.append(f"repo must be one of {', '.join(REPOS)}")
    branch = entry.get("branch")
    if not isinstance(branch, str) or not BRANCH.fullmatch(branch):
        problems.append("branch must look like seo-weekly/YYYY-MM-DD-short-name")
    title = entry.get("title")
    if not isinstance(title, str) or not title.strip() or "\n" in title or len(title) > 120:
        problems.append("title must be one line of 1 to 120 characters")
    body = entry.get("body")
    if not isinstance(body, str) or not body.strip() or len(body) > 20000:
        problems.append("body must be text of up to 20000 characters")
    if not problems:
        problems += secret_problems(title + "\n" + body, known_secrets())
    return problems


def select(entries):
    """Returns (entries to publish, [(entry, reason)] refused), keeping the first MAX_PRS good ones."""
    keep, refused, seen = [], [], set()
    for entry in entries:
        problems = entry_problems(entry)
        if problems:
            refused.append((entry, "; ".join(problems)))
        elif (entry["repo"], entry["branch"]) in seen:
            refused.append((entry, "branch listed twice"))
        elif len(keep) >= MAX_PRS:
            refused.append((entry, f"over the limit of {MAX_PRS} PRs a run"))
        else:
            seen.add((entry["repo"], entry["branch"]))
            keep.append(entry)
    return keep, refused


def size_problems(commits, changed_lines):
    problems = []
    if commits > MAX_COMMITS:
        problems.append(f"{commits} commits (limit {MAX_COMMITS})")
    if changed_lines > MAX_CHANGED_LINES:
        problems.append(f"{changed_lines} changed lines (limit {MAX_CHANGED_LINES})")
    return problems


def read_regular(path, limit=1_000_000):
    """Reads a file the VM wrote, refusing a symlink (which would point at hermes's own files)."""
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    with os.fdopen(fd) as f:
        return f.read(limit)


def git(repo_dir, *args, env=None, check=True):
    # Hooks off and no fsmonitor: what we fetch came from the agent. No automatic gc or maintenance either: they run
    # in the background and would still be writing when a scratch clone is removed.
    cmd = ["git", "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false", "-c", "gc.auto=0",
           "-c", "maintenance.auto=false", "-C", repo_dir, *args]
    return subprocess.run(cmd, check=check, capture_output=True, text=True, env=env).stdout


def check_branch(clean, bundle, branch, repo):
    """Fetches the branch from the agent's bundle into our clean clone. Returns problems, or [] when it may go up."""
    if os.path.islink(bundle) or not os.path.isfile(bundle):
        return [f"{os.path.basename(bundle)} is missing or not a regular file"]
    git(clean, "fetch", "-q", "--no-tags", bundle, f"+refs/heads/{branch}:refs/heads/{branch}")
    base = git(clean, "merge-base", "origin/main", branch).strip()
    if not base:
        return ["the branch doesn't start from main"]
    span = f"{base}..{branch}"
    problems, paths = [], []
    for line in git(clean, "diff", "--no-renames", "--raw", span).splitlines():
        meta, _, path = line.partition("\t")
        old_mode, new_mode = meta.lstrip(":").split()[:2]
        paths.append(path)
        if {old_mode, new_mode} & {"120000", "160000"}:
            problems.append(f"{path} is a symlink or submodule")
    problems += page_problems(repo, paths)
    changed = 0
    for line in git(clean, "diff", "--no-renames", "--numstat", span).splitlines():
        added, removed, path = (line.split("\t", 2) + ["", "", ""])[:3]
        if not (added.isdigit() and removed.isdigit()):
            problems.append(f"{path} is a binary file")
            continue
        changed += int(added) + int(removed)
    added_text = "\n".join(line[1:] for line in git(clean, "diff", "--no-renames", "-U0", span).splitlines()
                           if line.startswith("+") and not line.startswith("+++"))
    problems += secret_problems(added_text, known_secrets())
    problems += script_problems(added_text)
    commits = int(git(clean, "rev-list", "--count", span).strip() or 0)
    return problems + size_problems(commits, changed)


HERMES_IDENTITY = {"GIT_AUTHOR_NAME": "hermes seo-weekly", "GIT_AUTHOR_EMAIL": "seo-weekly@hermes.invalid",
                   "GIT_COMMITTER_NAME": "hermes seo-weekly", "GIT_COMMITTER_EMAIL": "seo-weekly@hermes.invalid"}


def squash(clean, branch, title):
    """One commit made here from the branch's checked tree, on top of main: the agent's own commits, their messages
    and anything it added and later removed never leave hermes."""
    base = git(clean, "merge-base", "origin/main", branch).strip()
    message = f"{title}\n\nMade by the weekly search job on hermes.\n\nCo-Authored-By: Claude <noreply@anthropic.com>\n"
    env = dict(os.environ, **HERMES_IDENTITY)
    return subprocess.run(["git", "-C", clean, "commit-tree", f"{branch}^{{tree}}", "-p", base, "-F", "-"],
                          input=message, check=True, capture_output=True, text=True, env=env).stdout.strip()


def app_token(repo):
    """A token for one repo. Only Contents and Pull requests: the App has no Issues access (GitHub refuses a token that
    asks for it), and Pull requests write is enough to create and add the seo-weekly label."""
    return subprocess.run([os.path.expanduser("~/.local/bin/gh-app-token"), SITES[repo]["owner"], "--repo", repo,
                           "--permissions",
                           "contents=write,pull_requests=write"],
                          check=True, capture_output=True, text=True).stdout.strip()


def auth_env(token):
    basic = base64.b64encode(f"x-access-token:{token}".encode()).decode()
    return dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_CONFIG_COUNT="1",
                GIT_CONFIG_KEY_0="http.https://github.com/.extraheader",
                GIT_CONFIG_VALUE_0=f"AUTHORIZATION: basic {basic}")


def publish(entry, clean, dry_run):
    repo, branch = entry["repo"], entry["branch"]
    slug = f"{SITES[repo]['owner']}/{repo}"
    if dry_run:
        return f"would open: {repo} {branch}: {entry['title']}"
    commit = squash(clean, branch, entry["title"])
    token = app_token(repo)
    git(clean, "push", "-q", f"https://github.com/{slug}.git", f"{commit}:refs/heads/{branch}", env=auth_env(token))
    gh_env = dict(os.environ, GH_TOKEN=token)
    subprocess.run(["/usr/bin/gh", "label", "create", LABEL, "-R", slug, "--color", "0E8A16",
                    "--description", "Opened by the weekly search job on hermes"],
                   capture_output=True, text=True, env=gh_env)  # fails harmlessly when the label exists
    body = (entry["body"].rstrip()
            + "\n\nOpened by the weekly search job on hermes, from an unattended agent. It never merges. Read the diff"
              " before running anything on this branch.\n")
    url = subprocess.run(["/usr/bin/gh", "pr", "create", "-R", slug, "--base", base_branch(repo),
                          "--head", branch,
                          "--title", entry["title"], "--body", body, "--label", LABEL],
                         check=True, capture_output=True, text=True, env=gh_env).stdout.strip()
    return f"opened: {url} ({entry['title']})"


def failure_line(repo, branch, error):
    if isinstance(error, subprocess.CalledProcessError):
        cmd = list(error.cmd)
        # git's subcommand follows "-C <dir>"; never echo more than that (arguments can hold paths or URLs).
        step = cmd[cmd.index("-C") + 2] if cmd[0] == "git" and "-C" in cmd[:-2] else " ".join(cmd[:3])
        return f"failed {repo} {branch}: {step} exited {error.returncode}: {(error.stderr or '').strip()[:300]}"
    return f"failed {repo} {branch}: {type(error).__name__}: {str(error)[:300]}"


def main(prs_json, bundle_dir, mirrors, scratch, results_path, dry_run):
    with open(results_path, "w") as results:
        def note(line):
            print(line)
            results.write(line + "\n")
            results.flush()

        try:
            entries = json.loads(read_regular(prs_json))
            if not isinstance(entries, list):
                raise ValueError("prs.json is not a list")
        except FileNotFoundError:
            entries = []
        except (ValueError, OSError) as e:
            entries = []
            note(f"refused prs.json: {e}")
        keep, refused = select(entries)
        for entry, reason in refused:
            note(f"refused {(entry.get('branch') if isinstance(entry, dict) else entry)!r}: {reason}")
        clones = {}
        for entry in keep:
            repo, branch = entry["repo"], entry["branch"]
            try:
                if repo not in clones:
                    clean = os.path.join(scratch, repo)
                    shutil.rmtree(clean, ignore_errors=True)
                    subprocess.run(["git", "clone", "-q", "--no-tags", os.path.join(mirrors, f"{repo}.git"), clean],
                                   check=True, capture_output=True, text=True)
                    clones[repo] = clean
                problems = check_branch(clones[repo], os.path.join(bundle_dir, f"{repo}.bundle"), branch, repo)
                note(f"refused {repo} {branch}: {'; '.join(problems)}" if problems
                     else publish(entry, clones[repo], dry_run))
            except Exception as e:  # one entry's failure must not hide the PRs already opened
                note(failure_line(repo, branch, e))
        if not entries:
            note("the agent listed no PRs")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--dry-run"]
    main(*args, dry_run="--dry-run" in sys.argv[1:])
