#!/bin/sh
# Deliver the independent monitor's bounded incident history to the operator account.
set -eu
umask 077
dir=${XDG_DATA_HOME:-"$HOME/.local/share"}/openrc/operator-telemetry
mkdir -p "$dir"
tmp=$(mktemp "$dir/.receiver-alerts.XXXXXX")
trap 'rm -f "$tmp"' EXIT
ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o ConnectTimeout=10 -- "${OPENRC_STATS_MONITOR_HOST:?}" \
    cat /var/lib/openrc-receiver-alerts/inbox.json > "$tmp"
python3 - "$tmp" "$dir/receiver-alerts.json" <<'PYTHON'
from datetime import datetime, timezone
from pathlib import Path
import json
import shutil
import subprocess
import sys

current, previous = map(Path, sys.argv[1:])
report = json.loads(current.read_text())
age = (datetime.now(timezone.utc) - datetime.fromisoformat(report["checked_utc"])).total_seconds()
if not (-60 <= age <= 900 and isinstance(report["events"], list) and isinstance(report["active"], dict)):
    raise SystemExit("Receiver monitoring is stale or invalid")
# Keep delivery receipts separate from observations. Retry a live incident when a graphical session returns.
previous_report = json.loads(previous.read_text()) if previous.exists() else {}
presented = previous_report.get("desktop_delivered", [])
current_opens = {}
for item in report["events"]:
    if item["state"] == "open":
        current_opens[item["title"]] = item
    elif item["state"] == "resolved":
        current_opens.pop(item["title"], None)
for event in report["events"]:
    if event not in previous_report.get("events", []) and event["state"] == "open":
        message = f'{event["title"]}. {event["detail"]}'
        print(message, file=sys.stderr)
for title, event in current_opens.items():
    if title in report["active"] and event not in presented and shutil.which("notify-send"):
        delivered = subprocess.run(["notify-send", "--urgency=critical", "OpenRC telemetry",
                                    f'{title}. {report["active"][title]}'], check=False)
        if delivered.returncode == 0:
            presented.append(event)
report["desktop_delivered"] = [event for event in presented if event in report["events"]]
current.write_text(json.dumps(report, indent=2) + "\n")
PYTHON
mv -f "$tmp" "$dir/receiver-alerts.json"
