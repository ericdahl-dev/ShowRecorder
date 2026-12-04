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
