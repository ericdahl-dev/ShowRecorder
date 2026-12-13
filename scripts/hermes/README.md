# ShowRecorder jobs on hermes

Two hourly systemd user timers on hermes (Eric, 2026-11-28), next to `showrecorder-daily` and
`showrecorder-weekly`. Both only read: Chatwoot, PostHog, App Store Connect and GitHub.

| Timer | When | What |
|---|---|---|
| `showrecorder-support-alert.timer` | :05 every hour | `scripts/support_alert.py`: posts to Discord #hermes-home (`DISCORD_HERMES_WEBHOOK`) when a ShowRecorder or SoundcheckPlayer support thread starts waiting on a reply. No names, addresses, subjects or message text. Never replies. |
| `showrecorder-numbers-page.timer` | :20 every hour | `numbers_report.py collect` and `render`, copied into `~/www`, which `tailscale serve` shows on the tailnet only: the page at `https://hermes.tail1fdac.ts.net:8444/numbers/`, and everything it is drawn from as JSON at `https://hermes.tail1fdac.ts.net:8444/numbers.json` (for Claude to read on demand). |

The page's hand-read parts (Facebook ads, Apple Ads, GlitchTip, notes) are the JSON files in
`~/.cache/showrecorder-numbers` on hermes. They are copied there from the machine that reads them, after each update:
`scp ~/.cache/showrecorder-numbers/{ads,apple_ads,glitchtip,notes}.json hermes:.cache/showrecorder-numbers/`.

History stays in the same folder, which is private to hermes:
- `history/YYYY-MM-DD.json` holds the day's last `showrecorder-numbers.json`, with the snapshot-only parts (TestFlight
  testers and Beta Review, support, the hand-read ads) as they stood that day.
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

1. `scripts/seo_weekly_data.py` pulls Search Console tables for showrecorder.app and soundcheckplayer.app (read-only
   service account, `GSC_SERVICE_ACCOUNT_JSON`).
2. Claude Code runs headless on `seo-weekly-prompt.md` in fresh clones of both repos under `~/.cache/seo-weekly/work`,
   kept apart from `~/Projects/ShowRecorder`, which the hourly jobs reset. It opens up to 3 small search PRs a week:
   titles, descriptions, FAQs, internal links and structured data. Every PR is labeled `seo-weekly`. Before opening a
   PR, it has the change reviewed twice: by the repo's Reality Checker (`.claude/agents/testing-reality-checker.md`,
   which the wrapper copies next to the clones) and by Codex (`~/.hermes/node/bin/codex`). It leaves alone any page
   changed in the last 14 days, and reports how earlier merged PRs did.
3. `scripts/seo_weekly_notify.py` posts the summary to Discord #hermes-home (`DISCORD_HERMES_WEBHOOK`). Until that
   webhook is in Doppler, it logs a todo on app.ericdahl.dev/todos instead (`OPS_MCP_TOKEN`).

The agent gets only `CLAUDE_CODE_OAUTH_TOKEN` from Doppler, not the rest of `prd`. `gh` and `git push` act as the
ericdahl-desk-agents GitHub App, which must be installed on ShowRecorder and SoundcheckPlayer. Each run's data, log,
agent output and summary are in `~/.cache/seo-weekly/runs/YYYY-MM-DD/`.

```bash
cd ~/Projects/ShowRecorder/scripts/hermes
install -m 755 seo-weekly ~/.local/bin/showrecorder-seo-weekly
install -m 644 showrecorder-seo-weekly.service showrecorder-seo-weekly.timer ~/.config/systemd/user/
systemctl --user daemon-reload && systemctl --user enable --now showrecorder-seo-weekly.timer
```

Test run that opens nothing: `SEO_DRY_RUN=1 showrecorder-seo-weekly`. Its would-be PRs land in the run folder's
`dry-run-prs.md`. Logs: `journalctl --user -u showrecorder-seo-weekly`.
