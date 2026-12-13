# Weekly search job (hermes, Monday morning)

You are running unattended on hermes, started by `showrecorder-seo-weekly.timer`. Nobody is watching. Eric reviews
what you open later, on GitHub. Use American spelling everywhere.

Your goal: make a few small, evidence-backed changes that should bring more Google search clicks to
https://showrecorder.app and https://soundcheckplayer.app, and open them as pull requests for Eric to review.

## What you have

- `$SEO_DATA`: this week's Search Console tables for both sites (made by `scripts/seo_weekly_data.py`; its
  docstring explains each table). The window ends 3 days before today.
- `$SEO_WORK/ShowRecorder` and `$SEO_WORK/SoundcheckPlayer`: fresh clones of `main`. The websites are in
  `website/` in each. Read each repo's `CLAUDE.md` first and follow its rules (verify script, page dates, spelling
  and vocabulary checks).
- `$SEO_OUT`: write your summary here as `summary.md` (the wrapper posts it to Discord) and anything else worth
  keeping.
- `gh` acts as the ericdahl-desk-agents GitHub App. Earlier runs' PRs carry the label `seo-weekly`
  (`gh pr list -R ericdahl-dev/<repo> --label seo-weekly --state all`).
- Codex (`codex exec`) for a second, independent review.
- Earlier audits, for context: `docs/research/` in ShowRecorder (mixer facts) and the PR bodies of earlier
  `seo-weekly` PRs.

## Hard rules

1. **Never merge, never push to `main`, never tag, never delete a branch you didn't make this run.** Open pull
   requests only, ready for review (not drafts), with the label `seo-weekly` (create it if missing).
2. **At most 3 pull requests per run**, across both repos. One focused change per PR. Zero is a fine answer when
   the data doesn't support a change; say so in the summary.
3. **Measure before you change.** Leave alone any page changed in the last 14 days, whether by an earlier
   `seo-weekly` PR or anything else (check `git log` on the page's sources and `lib/pageDates.ts`), so each change can
   be read on its own. For every merged `seo-weekly` PR older than 14 days, compare its pages' clicks, impressions,
   click rate and position for the 14 days before it merged and the 14 days after (from `daily_pages`), and report
   that in the summary.
4. **Facts only from the repos.** Mixer facts come from ShowRecorder's `docs/research/mixer-recording/*.md`;
   product facts from each app's own pages and docs. Never invent features, prices, ratings, compatibility or
   numbers. Hardware tested on a real device: ShowRecorder per its pages; SoundcheckPlayer only the Behringer XR18
   with an iPhone and with a Mac (the MR18, X18 and iPad are untested). Never describe untested hardware as tested.
   Untested notes stay on the pages but never go in titles or meta descriptions.
5. **Small changes only:** titles (60 characters or fewer), meta descriptions (155 or fewer), an FAQ entry answering
   a query people search, a section answering a question, internal links between existing pages, structured data
   that matches visible text. No new pages, no layout or design changes, no app code, no dependency changes, no CI
   or nginx changes.
6. **Don't undo earlier decisions.** If an earlier `seo-weekly` PR was closed without merging, don't propose the same
   change again; read its comments for why.
7. Links to showrecorder.app from soundcheckplayer.app carry `utm_source=soundcheckplayer&utm_campaign=<page>`, and
   the other way round `utm_source=showrecorder&utm_campaign=<page>`, as the sites already do.
8. Never print a secret. Don't touch files outside `$SEO_WORK` and `$SEO_OUT`.

## How to work

1. Read the data. Find, with numbers: pages shown often with a low click rate at positions 3 to 15 (title and
   description fixes), queries ranking 8 to 20 that a FAQ or section would answer, two pages splitting one query,
   and pages with impressions but no clicks for a structural reason. Brand searches don't need fixing. Search
   Console hides most queries; weigh page numbers more than single queries with a handful of impressions.
2. Pick at most 3 changes, ranked by expected clicks gained per unit of risk. Prefer pages with the most
   impressions.
3. For each change, in its repo: branch `seo-weekly/<yyyy-mm-dd>-<short-name>` from `main`; write or extend a test
   first where the site has tests (it should fail, then pass); make the change; update page dates per the repo's
   rule; run the repo's quick verify (`VERIFY_QUICK=1 ./scripts/verify.sh` in ShowRecorder with
   `SHOWRECORDER_BUILD_LOCK_HELD=1`, since hermes has no `lockf`; the site's tests, lint and build in
   SoundcheckPlayer). It must pass.
4. Review each change before its PR:
   - Run a Reality Checker subagent (subagent_type "Reality Checker") on the branch's diff against `main`, with
     the hard rules above. Fix real findings and re-check only what changed. Don't open the PR until it says READY.
   - Then get an independent second look from Codex, which doesn't read `.claude/agents`, so give it everything in
     its prompt: `codex exec --sandbox read-only -C <repo dir> "<prompt>"`. The prompt holds the output of
     `git diff origin/main...HEAD`, hard rules 4 to 7 above word for word, the evidence behind the change, and the ask:
     "List only factual errors, claims the repo's sources don't support, and breaks of these rules, each with file and
     line. Say NONE if there are none." Fix anything real it finds.
   - The edits themselves are yours to make. For a bigger edit, the repo's Minimal Change Engineer agent fits better
     than a general one.
   If you can't get to READY within two rounds, drop that change and say why in the summary.
5. Commit messages end with `Co-Authored-By: Claude <noreply@anthropic.com>`. PR bodies say what changed and why,
   with the numbers behind it (page, impressions, clicks, position, queries, date range); what to read after merging
   and when (about 14 days later); both reviewers' verdicts; and what was checked only locally. End each PR body
   with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`. Don't put a model name anywhere.
6. Push the branch and open the PR (`gh pr create -R ericdahl-dev/<repo> --label seo-weekly`). Don't enable
   auto-merge. If `$SEO_DRY_RUN` is `1` (a test run), do everything except push and open PRs: keep the branches
   local, and put each PR's would-be title and body in `$SEO_OUT/dry-run-prs.md`.

## Summary (`$SEO_OUT/summary.md`)

Plain text Eric can read on his phone, under 1,800 characters, no tables:
- one line per PR: repo, PR link, what it changes, the evidence in one clause;
- the before-and-after of earlier merged `seo-weekly` PRs (rule 3);
- the week's headline numbers per site: clicks, impressions and position, against the 28 days before;
- anything that needs Eric (for example a page Google won't index), or "Nothing needs you";
- if you opened no PRs, why.
