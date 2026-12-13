"""Tells Eric the weekly search job's PRs are ready (scripts/hermes/README.md, "Weekly search job"): posts the
summary to Discord #hermes-home through DISCORD_HERMES_WEBHOOK. Until that webhook is in Doppler, it logs a todo on
app.ericdahl.dev/todos instead (OPS_MCP_TOKEN, plain JSON-RPC as ericdahl-ops docs/TODOS.md describes), so the
week's PRs never go unannounced. Never prints a secret.

    doppler run -p ericdahl-dev -c prd -- python3 scripts/seo_weekly_notify.py SUMMARY.md
"""
import datetime
import json
import os
import re
import sys
import urllib.request

DISCORD_LIMIT = 2000
CUT = "\n(cut; the full summary is on hermes)"
PR_LINK = re.compile(r"https://github\.com/[\w.-]+/[\w.-]+/pull/\d+")


def discord_body(summary):
    content = "Weekly search job\n\n" + summary.strip()
    if len(content) > DISCORD_LIMIT:
        content = content[:DISCORD_LIMIT - len(CUT)] + CUT
    return {"content": content, "allowed_mentions": {"parse": []}}


def todo_args(summary, day):
    links = list(dict.fromkeys(PR_LINK.findall(summary)))
    return {"title": f"Review this week's search PRs ({day})", "steps": summary.strip(), "project": "ShowRecorder",
            "priority": "this_week", "links": links, "logged_by": "hermes seo-weekly", "reply_to": "hermes seo-weekly"}


def post_discord(summary):
    request = urllib.request.Request(os.environ["DISCORD_HERMES_WEBHOOK"],
                                     data=json.dumps(discord_body(summary)).encode(), method="POST",
                                     headers={"Content-Type": "application/json", "User-Agent": "showrecorder-seo-weekly"})
    urllib.request.urlopen(request, timeout=30).close()


def add_todo(summary):
    call = {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
            "params": {"name": "add_todo", "arguments": todo_args(summary, datetime.date.today().isoformat())}}
    request = urllib.request.Request("https://app.ericdahl.dev/mcp", data=json.dumps(call).encode(), method="POST",
                                     headers={"Authorization": f"Bearer {os.environ['OPS_MCP_TOKEN']}",
                                              "Content-Type": "application/json",
                                              "Accept": "application/json, text/event-stream",
                                              "User-Agent": "showrecorder-seo-weekly"})
    urllib.request.urlopen(request, timeout=30).close()


def main(path):
    with open(path) as f:
        summary = f.read()
    if os.environ.get("DISCORD_HERMES_WEBHOOK"):
        post_discord(summary)
        print("posted to Discord")
    else:
        add_todo(summary)
        print("no DISCORD_HERMES_WEBHOOK: logged a todo instead")


if __name__ == "__main__":
    main(sys.argv[1])
