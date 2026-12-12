"""Deliver current receiver incidents to the operator's local inbox and configured private device."""
from datetime import datetime, timezone
from hashlib import sha256
from ipaddress import ip_address
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import NamedTemporaryFile


def device_address(status, node):
    owner = status["Self"]["UserID"]
    if status.get("BackendState") != "Running" or not owner or status["Self"].get("Tags"):
        raise ValueError("operator tailnet identity unavailable")
    matches = [p for p in status["Peer"].values() if p.get("ID") == node and p.get("UserID") == owner
               and not p.get("Tags") and p.get("Online")]
    if len(matches) != 1:
        raise ValueError("configured operator device unavailable")
    # Node IDs survive address and hostname changes. Taildrop enforces its own recipient policy.
    return str(ip_address(matches[0]["TailscaleIPs"][0]))


def transfer(node, event, detail):
    status = subprocess.check_output(["tailscale", "status", "--json"], timeout=5)
    address = device_address(json.loads(status), node)
    stamp = datetime.fromisoformat(event["utc"]).strftime("%Y%m%dT%H%M%SZ")
    key = sha256(event["title"].encode()).hexdigest()[:12]
    name = f"OpenRC-telemetry-{stamp}-{key}.txt"
    body = f"OpenRC Simulator receiver alert\n\n{event['utc']}\n{event['title']}\n{detail}\n"
    subprocess.run(["tailscale", "file", "cp", "--update-interval=0s", "--name", name, "-", address + ":"],
                   input=body.encode(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20, check=True)


def save(path, report):
    with NamedTemporaryFile(dir=path.parent, mode="w", delete=False) as f:
        tmp = Path(f.name)
        try:
            json.dump(report, f, indent=2)
            f.write("\n")
            f.flush()
            os.fsync(f.fileno())
            os.replace(tmp, path)
        finally:
            tmp.unlink(missing_ok=True)


def deliver(report, destination, node, now, send=transfer):
    age = (now - datetime.fromisoformat(report["checked_utc"])).total_seconds()
    if not (-60 <= age <= 900 and isinstance(report["events"], list) and isinstance(report["active"], dict)):
        raise ValueError("receiver monitoring stale or invalid")
    previous = json.loads(destination.read_text()) if destination.exists() else {}
    events = report["events"]
    for field in ("desktop_delivered", "device_delivered"):
        report[field] = [e for e in previous.get(field, []) if e in events]
    save(destination, report)  # File delivery remains independent of optional transports.
    pending = {}
    for event in events:
        if event["state"] == "open":
            pending[event["title"]] = event
        elif event["state"] == "resolved":
            pending.pop(event["title"], None)
    failed = False
    for title, event in pending.items():
        if title not in report["active"]:
            continue
        detail = report["active"][title]
        if node and event not in report["device_delivered"]:
            try:
                send(node, event, detail)
            except (OSError, KeyError, IndexError, ValueError, subprocess.SubprocessError):
                failed = True
            else:
                report["device_delivered"].append(event)
                save(destination, report)
        if shutil.which("notify-send") and event not in report["desktop_delivered"]:
            try:
                subprocess.run(["notify-send", "--urgency=critical", "OpenRC telemetry", f"{title}. {detail}"],
                               check=True, timeout=4, stderr=subprocess.DEVNULL)
            except (OSError, subprocess.SubprocessError):
                pass  # A later graphical login can receive an incident while it remains active.
            else:
                report["desktop_delivered"].append(event)
                save(destination, report)
    if failed:
        raise ValueError("operator device delivery pending; the inbox will retry")


if __name__ == "__main__":
    try:
        deliver(json.loads(Path(sys.argv[1]).read_text()), Path(sys.argv[2]),
                os.environ.get("OPENRC_STATS_ALERT_DEVICE_ID"), datetime.now(timezone.utc))
    except (OSError, KeyError, TypeError, ValueError) as error:
        raise SystemExit(str(error)) from None
