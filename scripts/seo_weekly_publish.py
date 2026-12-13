"""Publishes the weekly search job's branches (scripts/hermes/README.md, "Weekly search job"). Runs on hermes, outside
the devvm VM where the agent worked, and is the only step with a GitHub login that can write.

The agent commits to local branches in its clones and lists them in `prs.json`:
    [{"repo": "ShowRecorder", "branch": "seo-weekly/2026-12-14-sq-title", "title": "...", "body": "..."}]
This script treats that list and those clones as untrusted. For each entry it checks the repo, branch name, title and
body; fetches the branch into a clean clone of its own (git hooks off, so nothing in the agent's clone runs here);
refuses changes outside website sources, to dependencies, build or server files, or bigger than a small change; then
pushes it and opens a PR labeled `seo-weekly` as the ericdahl-desk-agents GitHub App, with a token scoped to that one
repo. It never merges, never touches `main` and never tags. At most 3 PRs a run.

    python3 scripts/seo_weekly_publish.py PRS_JSON VM_WORK_DIR SCRATCH_DIR RESULTS_TXT [--dry-run]
"""
import base64
import json
import os
import re
import shutil
import subprocess
import sys

OWNER = "ericdahl-dev"
REPOS = ("ShowRecorder", "SoundcheckPlayer")
MAX_PRS = 3
MAX_COMMITS = 10
MAX_CHANGED_LINES = 400
BRANCH = re.compile(r"seo-weekly/\d{4}-\d{2}-\d{2}-[a-z0-9][a-z0-9-]{0,39}")
# Under website/, but not dependencies, build settings, server config or CI.
REFUSED_IN_WEBSITE = re.compile(
    r"^website/(package(-lock)?\.json|pnpm-lock\.yaml|yarn\.lock|\.npmrc|Dockerfile[^/]*|next\.config\.[a-z]+"
    r"|nginx[^/]*(/.*)?|.*/?\.github/.*|.*\.sh)$")
LABEL = "seo-weekly"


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


def path_problems(paths):
    if not paths:
        return ["the branch changes nothing"]
    problems = []
    for path in paths:
        if not path.startswith("website/") or "/../" in path:
            problems.append(f"{path} is outside website/")
        elif REFUSED_IN_WEBSITE.match(path):
            problems.append(f"{path} is a dependency, build, server or CI file")
    return problems


def size_problems(commits, changed_lines):
    problems = []
    if commits > MAX_COMMITS:
        problems.append(f"{commits} commits (limit {MAX_COMMITS})")
    if changed_lines > MAX_CHANGED_LINES:
        problems.append(f"{changed_lines} changed lines (limit {MAX_CHANGED_LINES})")
    return problems


def git(repo_dir, *args, env=None, check=True):
    # Hooks off and no fsmonitor: the branches come from a clone the agent controlled.
    cmd = ["git", "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false", "-C", repo_dir, *args]
    return subprocess.run(cmd, check=check, capture_output=True, text=True, env=env).stdout


def app_token(repo):
    return subprocess.run([os.path.expanduser("~/.local/bin/gh-app-token"), OWNER, "--repo", repo, "--permissions",
                           "contents=write,pull_requests=write,issues=write"],
                          check=True, capture_output=True, text=True).stdout.strip()


def auth_env(token):
    basic = base64.b64encode(f"x-access-token:{token}".encode()).decode()
    env = dict(os.environ, GIT_TERMINAL_PROMPT="0", GIT_CONFIG_COUNT="1",
               GIT_CONFIG_KEY_0="http.https://github.com/.extraheader",
               GIT_CONFIG_VALUE_0=f"AUTHORIZATION: basic {basic}")
    return env


def check_branch(clean, vm_repo, branch):
    """Fetches the branch from the agent's clone into our clean clone. Returns problems, or [] when it may go up."""
    git(clean, "fetch", "-q", "--no-tags", vm_repo, f"+refs/heads/{branch}:refs/heads/{branch}")
    base = git(clean, "merge-base", "origin/main", branch).strip()
    if not base:
        return ["the branch doesn't start from main"]
    paths = [p for p in git(clean, "diff", "--name-only", f"{base}..{branch}").splitlines() if p]
    commits = int(git(clean, "rev-list", "--count", f"{base}..{branch}").strip() or 0)
    changed = 0
    for line in git(clean, "diff", "--numstat", f"{base}..{branch}").splitlines():
        added, removed = (line.split("\t") + ["0", "0"])[:2]
        changed += (int(added) if added.isdigit() else 0) + (int(removed) if removed.isdigit() else 0)
    return path_problems(paths) + size_problems(commits, changed)


def publish(entry, clean, dry_run):
    repo, branch = entry["repo"], entry["branch"]
    if dry_run:
        return f"would open: {repo} {branch}: {entry['title']}"
    token = app_token(repo)
    env = auth_env(token)
    git(clean, "push", "-q", "origin", f"refs/heads/{branch}:refs/heads/{branch}", env=env)
    gh_env = dict(os.environ, GH_TOKEN=token)
    subprocess.run(["/usr/bin/gh", "label", "create", LABEL, "-R", f"{OWNER}/{repo}", "--color", "0E8A16",
                    "--description", "Opened by the weekly search job on hermes"],
                   capture_output=True, text=True, env=gh_env)  # fails harmlessly when the label exists
    body = (entry["body"].rstrip()
            + "\n\nOpened by the weekly search job on hermes. It never merges; review and merge.\n")
    url = subprocess.run(["/usr/bin/gh", "pr", "create", "-R", f"{OWNER}/{repo}", "--base", "main", "--head", branch,
                          "--title", entry["title"], "--body", body, "--label", LABEL],
                         check=True, capture_output=True, text=True, env=gh_env).stdout.strip()
    return f"opened: {url} ({entry['title']})"


def main(prs_json, vm_work, scratch, results_path, dry_run):
    lines = []
    try:
        with open(prs_json) as f:
            entries = json.load(f)
        if not isinstance(entries, list):
            raise ValueError("prs.json is not a list")
    except FileNotFoundError:
        entries = []
    except (ValueError, OSError) as e:
        entries = []
        lines.append(f"refused prs.json: {e}")
    keep, refused = select(entries)
    for entry, reason in refused:
        name = entry.get("branch") if isinstance(entry, dict) else entry
        lines.append(f"refused {name!r}: {reason}")
    clones = {}
    for entry in keep:
        repo, branch = entry["repo"], entry["branch"]
        try:
            if repo not in clones:
                clean = os.path.join(scratch, repo)
                shutil.rmtree(clean, ignore_errors=True)
                subprocess.run(["git", "clone", "-q", "--no-tags", f"https://github.com/{OWNER}/{repo}.git", clean],
                               check=True, capture_output=True, text=True)
                clones[repo] = clean
            problems = check_branch(clones[repo], os.path.join(vm_work, repo), branch)
            lines.append(f"refused {repo} {branch}: {'; '.join(problems)}" if problems
                         else publish(entry, clones[repo], dry_run))
        except subprocess.CalledProcessError as e:
            step = " ".join(e.cmd[7:8] if e.cmd[0] == "git" and len(e.cmd) > 7 else e.cmd[:3])
            lines.append(f"failed {repo} {branch}: {step} exited {e.returncode}: "
                         f"{(e.stderr or '').strip()[:300]}")
    if not entries:
        lines.append("the agent listed no PRs")
    with open(results_path, "w") as f:
        f.write("\n".join(lines) + "\n")
    print("\n".join(lines))


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--dry-run"]
    main(*args, dry_run="--dry-run" in sys.argv[1:])
