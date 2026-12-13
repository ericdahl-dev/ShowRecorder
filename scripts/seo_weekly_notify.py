"""Tells Eric the weekly search job's PRs are ready (scripts/hermes/README.md, "Weekly search job"): emails the summary
to SEO_WEEKLY_EMAIL_TO from hermes's own Forward Email mailbox (FORWARDEMAIL_HERMES_USERNAME and _PASSWORD; SMTP over SSL
on port 465, like the weekly numbers email, which sends from the ShowRecorder mailbox), and posts it to Discord #hermes-home when DISCORD_HERMES_WEBHOOK exists. If neither gets
through, it logs a todo on app.ericdahl.dev/todos instead (OPS_MCP_TOKEN, plain JSON-RPC as ericdahl-ops
docs/TODOS.md describes), so the week's PRs never go unannounced. Never prints a secret or the address.

    doppler run -p ericdahl-dev -c prd -- python3 scripts/seo_weekly_notify.py SUMMARY.md
"""
import datetime
import json
import smtplib
from email.message import EmailMessage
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
                                     headers={"Content-Type": "application/json",
                                              "User-Agent": "showrecorder-seo-weekly"})
    urllib.request.urlopen(request, timeout=30).close()


def email_message(summary, day, sender, to):
    msg = EmailMessage()
    msg["Subject"] = f"Weekly search job ({day})"
    msg["From"], msg["To"] = sender, to
    msg.set_content(summary.strip() + "\n")
    return msg


def send_email(summary):
    sender = os.environ["FORWARDEMAIL_HERMES_USERNAME"]
    msg = email_message(summary, datetime.date.today().isoformat(), sender, os.environ["SEO_WEEKLY_EMAIL_TO"])
    with smtplib.SMTP_SSL("smtp.forwardemail.net", 465, timeout=30) as smtp:
        smtp.login(sender, os.environ["FORWARDEMAIL_HERMES_PASSWORD"])
        smtp.send_message(msg)


def check_rpc(text):
    """Raises when the add_todo answer (plain JSON or one server-sent event) is an error."""
    data = [line[5:].strip() for line in text.splitlines() if line.startswith("data:")]
    answer = json.loads(data[-1] if data else text)
    if "error" in answer or answer.get("result", {}).get("isError"):
        raise RuntimeError(f"add_todo failed: {json.dumps(answer)[:300]}")


def add_todo(summary):
    call = {"jsonrpc": "2.0", "id": 1, "method": "tools/call",
            "params": {"name": "add_todo", "arguments": todo_args(summary, datetime.date.today().isoformat())}}
    request = urllib.request.Request("https://app.ericdahl.dev/mcp", data=json.dumps(call).encode(), method="POST",
                                     headers={"Authorization": f"Bearer {os.environ['OPS_MCP_TOKEN']}",
                                              "Content-Type": "application/json",
                                              "Accept": "application/json, text/event-stream",
                                              "User-Agent": "showrecorder-seo-weekly"})
    with urllib.request.urlopen(request, timeout=30) as response:
        check_rpc(response.read().decode())


def deliver(summary, env, email, discord, todo):
    """Email and Discord, each when it's set up; a todo only when neither got through. Returns where it went."""
    went = []
    for name, setting, send, done in (("email", "SEO_WEEKLY_EMAIL_TO", email, "emailed"),
                                      ("Discord post", "DISCORD_HERMES_WEBHOOK", discord, "posted to Discord")):
        if env.get(setting):
            try:
                send(summary)
                went.append(done)
            except Exception as e:  # any failure: the other channel, or the todo list, still tells Eric
                print(f"{name} failed ({type(e).__name__})")
    if went:
        return "; ".join(went)
    todo(summary)
    return "logged a todo (no email or Discord got through)"


def main(path):
    with open(path) as f:
        summary = f.read()
    print(deliver(summary, os.environ, send_email, post_discord, add_todo))


if __name__ == "__main__":
    main(sys.argv[1])
