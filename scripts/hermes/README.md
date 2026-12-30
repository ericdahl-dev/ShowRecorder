# ShowRecorder jobs on hermes

Two hourly systemd user timers on hermes (Eric, 2026-11-28), next to `showrecorder-daily` and
`showrecorder-weekly`. Both only read: Chatwoot, PostHog, App Store Connect and GitHub.

| Timer | When | What |
|---|---|---|
| `showrecorder-support-alert.timer` | :05 every hour | `scripts/support_alert.py`: posts to Discord #hermes-home (`DISCORD_HERMES_WEBHOOK`) when a ShowRecorder or SoundcheckPlayer support thread starts waiting on a reply. No names, addresses, subjects or message text. Never replies. |
| `showrecorder-numbers-page.timer` | :20 every hour | `numbers_report.py collect` and `render`, copied into `~/www`, which `tailscale serve` shows on the tailnet only: the page at `https://hermes.tail1fdac.ts.net:8444/numbers/`, and everything it is drawn from as JSON at `https://hermes.tail1fdac.ts.net:8444/numbers.json` (for Claude to read on demand). |

The page's hand-read parts (Apple Ads, notes) are the JSON files in
`~/.cache/showrecorder-numbers` on hermes. They are copied there from the machine that reads them, after each update:
`scp ~/.cache/showrecorder-numbers/{apple_ads,notes}.json hermes:.cache/showrecorder-numbers/`.

History stays in the same folder, which is private to hermes:
- `history/YYYY-MM-DD.json` holds the day's last `showrecorder-numbers.json`, with the snapshot-only parts (TestFlight
  testers and Beta Review, support, the ads) as they stood that day.
- `sales/YYYY-MM-DD.txt` holds Apple's daily sales reports, each fetched once. Apple serves daily reports for about
  a year, so this copy is the only one after that.

The page's "Since launch, by week" table is built from PostHog and those reports on every run.

`~/.config/showrecorder/numbers.env` (not in git) sets `MINE`, Eric's TestFlight addresses.

## Install or update

The wrappers run from `~/.local/bin`, not from the repo, because they reset the checkout while running.

```bash
cd ~/Projects/ShowRecorder/scripts/hermes
install -m 755 numbers-page ~/.local/bin/showrecorder-numbers-page
install -m 755 support-alert ~/.local/bin/showrecorder-support-alert
install -m 644 showrecorder-*.service showrecorder-*.timer ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user enable --now showrecorder-support-alert.timer showrecorder-numbers-page.timer
sudo tailscale serve --bg --https=8444 ~/www
```

Run one now: `systemctl --user start showrecorder-numbers-page.service`; logs: `journalctl --user -u showrecorder-numbers-page`.

## Weekly search job

`showrecorder-seo-weekly.timer` (Eric, 2026-12-13) runs every Monday around 5:40 in the morning (hermes is on New York
time). It is the first job here that writes: it opens pull requests, and never merges them.

The job covers eight sites, listed with their repos and the page sources it may change in
`scripts/seo_weekly_sites.py` (Eric, 2026-12-13): showrecorder.app, soundcheckplayer.app, getdeckbridge.app
(`deckbridge`), glenview-ultimate.org (`Skeyelab/glenview-ultimate`, a client's site), southbend.tech
(`southbend_tech`, private), ericdahl.dev (`Skeyelab/ericdahl-dev-next`, private; added 2026-12-13),
skeyelab.com (`Skeyelab/skeyelab.com_static`, private, static HTML; added 2026-12-13), and
ericdahl-dev.github.io/DeluQ (`DeluQ`, its home page only; added 2026-12-30).

1. The wrapper fetches each repo's default branch into hermes's own mirror (`~/.cache/seo-weekly/mirrors/`; the
   private ones with a read-only App token) and gives the VM a git bundle of it. The mirror calls that branch `main`
   even where GitHub calls it `master` (skeyelab.com_static and DeluQ, whose `branch` in `seo_weekly_sites.py` says so), so the
   VM and the publisher's checks read `origin/main` for every repo; only the PRs go to the real name. A repo it can't
   fetch is left out that week and named in the summary.
2. `scripts/seo_weekly_data.py` pulls Search Console tables for the eight sites (read-only
   service account, `GSC_SERVICE_ACCOUNT_JSON`) and, for answer engines, visits from ChatGPT, Gemini, Perplexity,
   Claude and Copilot per page from PostHog (`POSTHOG_PERSONAL_API_KEY`, read only; a PostHog failure leaves the
   search tables in place). Each site is a Search Console domain property (`sc-domain:`), except skeyelab.com and
   DeluQ, URL-prefix properties (the site's `search_console`; on DeluQ's the service account is a Full user, not an owner). southbend.tech reads from its own
   PostHog project, DeluQ has no analytics, and the other six read from Owned Sites (glenview-ultimate.org and skeyelab.com since 2026-12-13;
   glenview also keeps Umami, which the job doesn't read). The wrapper also lists earlier `seo-weekly` PRs.
3. Claude Code runs headless on `seo-weekly-prompt.md` inside the `seo-weekly` devvm VM (`seo-weekly-vm`), in fresh
   clones made from those bundles. It makes up to 3 small search changes a week (titles, descriptions, FAQs, internal links,
   structured data, answer-first openings, `llms.txt` kept in step with the pages), each on a local branch, reviewed
   first by the Reality Checker (`.claude/agents/testing-reality-checker.md`) and then by Codex. The repo's SEO
   Specialist and AEO Foundations Architect agents (from agency-agents' marketing folder) advise on what to change.
   It leaves alone any page changed in the last 14 days, and reports how earlier merged changes did.
4. `scripts/seo_weekly_publish.py`, back on hermes, checks the branches the agent lists against hermes's mirror (at
   most 3, `seo-weekly/` names; only the page sources `seo_weekly_sites.py` allows for that repo; no renames,
   symlinks, binaries or secrets; small), squashes each into one commit made on hermes (the agent's own commits and messages never
   leave hermes), then pushes them and opens the PRs, labeled `seo-weekly`, as the ericdahl-desk-agents GitHub
   App with a token for that one repo. The App must be installed on all eight repos (`ericdahl-dev` and `Skeyelab`
   installations).
5. `scripts/seo_weekly_notify.py` emails a summary with the PR links to Eric (`SEO_WEEKLY_EMAIL_TO`, sent from
   hermes's own Forward Email mailbox over SMTP, as the weekly numbers email sends from the ShowRecorder one) and also posts it to Discord #hermes-home when
   `DISCORD_HERMES_WEBHOOK` exists. If neither gets through, it logs a todo on app.ericdahl.dev/todos instead
   (`OPS_MCP_TOKEN`). A failed run still sends a notice, saying which step failed.

**What the agent can reach.** The VM mounts only `~/seo-weekly` (`in/`, `work/`, `out/`), not the home folder, so it
can't see Doppler, the GitHub App key, hermes's `gh` login or any other key. Its network is devvm's allowlist: Anthropic
and OpenAI, GitHub (read only: it has no GitHub token), npm, PyPI, OS packages and the eight sites. Claude Code's token
(`CLAUDE_CODE_OAUTH_TOKEN` from Doppler) stays on hermes in devvm's secret store; the VM gets a placeholder that devvm's
proxy swaps for the real one on the way to Anthropic. Codex signs in with `OPENAI_API_KEY` (Eric, 2026-12-13), which
does sit in the VM: Codex can't use the placeholder scheme. Nothing in the VM can push, merge or tag. hermes treats
what comes back as data: once the VM has stopped, it copies `out/summary.md`, `out/prs.json` and the branches' git
bundles into its own run folder, refusing symlinks (the VM writes hermes's disk, so a symlink there would point at
hermes's files), and reads only that copy. It fetches branches from the bundles with git hooks off, never from the
VM's clones. Only Eric's comments on earlier PRs reach the agent.

Each run's log, summary and copy of the agent's output are in `~/.cache/seo-weekly/runs/YYYY-MM-DD/`.

One-time setup (done 2026-12-13; repeat if the VM is ever deleted):

```bash
mkdir -p ~/seo-weekly && cd ~/seo-weekly
devvm --no-input --here --agents claude,codex --tools node,python --layers none --network allowlist --ports none \
  --no-git-protect --cpus 4 --memory 6 < /dev/null
# devvm 0.1.0's base image lacks jq, which devvm's own setup needs: install it in the VM once.
vm="$(devvm limactl list -q | grep '^devvm-seo-weekly-')"
devvm limactl shell "$vm" -- sudo apt-get update && devvm limactl shell "$vm" -- sudo apt-get install -y jq
doppler secrets get OPENAI_API_KEY --plain -p ericdahl-dev -c prd | devvm agent login codex --api-key --stdin --no-input
devvm network allow showrecorder.app soundcheckplayer.app getdeckbridge.app glenview-ultimate.org southbend.tech \
  ericdahl.dev skeyelab.com ericdahl-dev.github.io --no-input
devvm stop --no-input --here
```

A VM set up before a site joined needs that site allowed once, in `~/seo-weekly` (skeyelab.com, 2026-12-13;
DeluQ joined 2026-12-30): `devvm network allow ericdahl-dev.github.io --no-input`.

The wrapper sets Claude Code's devvm secret from Doppler on every run. Then install the timer:

```bash
cd ~/Projects/ShowRecorder/scripts/hermes
install -m 755 seo-weekly ~/.local/bin/showrecorder-seo-weekly
install -m 644 showrecorder-seo-weekly.service showrecorder-seo-weekly.timer ~/.config/systemd/user/
systemctl --user daemon-reload && systemctl --user enable --now showrecorder-seo-weekly.timer
```

Test run that publishes nothing: `SEO_DRY_RUN=1 showrecorder-seo-weekly` (`SEO_REF=<branch>` tests a branch of this
job before it merges; `SEO_NOTIFY=0` prints the summary instead of sending it). Logs: `journalctl --user -u showrecorder-seo-weekly`.
