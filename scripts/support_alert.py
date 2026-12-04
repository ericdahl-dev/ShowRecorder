#!/usr/bin/env python3
"""Tells Eric on Discord when a ShowRecorder or SoundcheckPlayer support thread in Chatwoot is waiting on a reply
(the inboxes whose names start with an app's name, numbers_report.SUPPORT_APPS). Runs hourly on hermes
(scripts/hermes/README.md).

  doppler run -p ericdahl-dev -c prd -- python3 scripts/support_alert.py            # posts new waiting threads
  doppler run -p ericdahl-dev -c prd -- python3 scripts/support_alert.py --dry-run  # prints instead, keeps no state

Reads Chatwoot only (GET, through numbers_report.fetch_support): it never replies or changes a thread. A thread is
posted once when it starts waiting, and again only if the customer writes after a reply of ours. The post holds the
thread number, inbox, how long it has waited and a link: no names, addresses, subjects or message text. The webhook
is DISCORD_HERMES_WEBHOOK; what was posted is kept in NUMBERS_DIR/support_alert.json. Never prints a secret.
"""
import datetime, json, os, sys

sys.dont_write_bytecode = True  # scripts/__pycache__ is tracked
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numbers_report as nr

STATE = os.path.join(nr.DIR, "support_alert.json")
LOOK_BACK = datetime.timedelta(days=30)


def to_post(waiting, posted):
    """The waiting threads not yet posted for this wait ({id: since} as posted), and the record to keep: only
    threads still waiting, so a thread answered and then written to again is posted anew."""
    fresh = [w for w in waiting if posted.get(str(w["id"])) != w["since"]]
    return fresh, {str(w["id"]): w["since"] for w in waiting}


def waited(since, now):
    minutes = int((now - datetime.datetime.fromisoformat(since)).total_seconds() // 60)
    if minutes < 60:
        return f"{max(minutes, 1)} min"
    if minutes < 48 * 60:
        return f"{minutes // 60} h"
    return f"{minutes // (24 * 60)} days"


def message(fresh, waiting_count, account, now):
    lines = [f"**Support:** {waiting_count} thread{'s' if waiting_count != 1 else ''} waiting on a reply."]
    for w in fresh:
        link = f"{nr.CHATWOOT}/app/accounts/{account}/conversations/{w['id']}"
        lines.append(f"- #{w['id']} in {w['inbox']}, waiting {waited(w['since'], now)}: <{link}>")
    lines.append("Replies go through Eric.")
    return "\n".join(lines)


# ---- Everything below talks to the network; the tests stop above this line.

def account_id():
    import urllib.request
    request = urllib.request.Request(nr.CHATWOOT + "/api/v1/profile",
                                     headers={"api_access_token": os.environ["CHATWOOT_API_ACCESS_TOKEN"]})
    with urllib.request.urlopen(request, timeout=60) as r:
        return json.load(r)["account_id"]


def post(text):
    import urllib.request
    body = json.dumps({"content": text, "allowed_mentions": {"parse": []}}).encode()
    request = urllib.request.Request(os.environ["DISCORD_HERMES_WEBHOOK"], data=body, method="POST",
                                     headers={"Content-Type": "application/json", "User-Agent": "showrecorder-support-alert"})
    urllib.request.urlopen(request, timeout=30).close()


def main(dry_run):
    now = datetime.datetime.now(datetime.timezone.utc)
    waiting = nr.fetch_support(now - LOOK_BACK)["waiting"]
    try:
        with open(STATE) as f:
            posted = json.load(f)
    except (FileNotFoundError, ValueError):
        posted = {}
    fresh, keep = to_post(waiting, posted)
    if fresh:
        text = message(fresh, len(waiting), account_id(), now)
        if dry_run:
            print(text)
        else:
            post(text)
    elif dry_run:
        print(f"Nothing new: {len(waiting)} waiting, all posted before.")
    if not dry_run:
        os.makedirs(nr.DIR, exist_ok=True)
        with open(STATE, "w") as f:
            json.dump(keep, f)


if __name__ == "__main__":
    main("--dry-run" in sys.argv[1:])
