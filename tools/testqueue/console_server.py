#!/usr/bin/env python3
"""Read-only, loopback-only OpenRC MCP console. No host probes or job actions.

Run ``python3 tools/testqueue/console_server.py`` and open the printed URL.
Use --config to select the same pool configuration used by the MCP server.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import math
import os
from pathlib import Path
import re
import stat
import sys
import threading
import time
from urllib.parse import urlsplit

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO))
from tools.testqueue.observability import default_log_dir, redact
from tools.testqueue.pool import Pool, default_config
from tools.testqueue.pool_batch import _finished_success
from tools.testqueue.collection import FORMAT as COLLECTION_FORMAT

STATIC = Path(__file__).with_name("console")
MAX_EVENTS = 1000
MAX_REQUESTS = 100
READ_BUDGET = 8 * 1024 * 1024
LOG_BUDGET = 2 * 1024 * 1024
JSON_LIMIT = 512 * 1024
SCAN_LIMIT = 2000
SAFE_ID = re.compile(r"[A-Za-z0-9_-]{1,80}")
LOG_NAME = re.compile(r"mcp-events\.jsonl(?:\.[1-3])?")
ACTIVE = {"SUBMITTING", "TRACKING", "COLLECTING"}


def _object(value):
    return value if isinstance(value, dict) else {}


def _list(value):
    return value if isinstance(value, list) else []


def _number(value):
    return value if type(value) in (int, float) and -1e15 < value < 1e15 and math.isfinite(value) else None


def _iso(value=None):
    return datetime.fromtimestamp(time.time() if value is None else value, timezone.utc).isoformat(timespec="seconds")


class Reader:
    """A bounded local read budget; missing, corrupt and truncated data stay visible."""

    def __init__(self, root, budget=READ_BUDGET):
        self.root = Path(root).resolve()
        self.remaining = budget
        self.errors = 0
        self.truncated = False

    def read(self, path, limit=JSON_LIMIT, *, tail=False):
        try:
            path = Path(path)
            # Refuse symlinked receipts and directories before resolving them.
            relative = path.absolute().relative_to(self.root)
            current = self.root
            for part in relative.parts:
                current = current / part
                if current.is_symlink():
                    raise ValueError("linked observation path")
            if self.remaining <= 0:
                self.truncated = True
                return None
            descriptor = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0) | getattr(os, "O_NONBLOCK", 0))
            with os.fdopen(descriptor, "rb") as stream:
                info = os.fstat(stream.fileno())
                if not stat.S_ISREG(info.st_mode):
                    raise ValueError("observation is not a regular file")
                take = min(limit, self.remaining)
                if info.st_size > take:
                    self.truncated = True
                    if not tail:
                        return None  # a partial JSON receipt cannot certify anything
                    stream.seek(-take, os.SEEK_END)
                    stream.readline(take)  # discard a potentially partial first record
                data = stream.read(take)
                self.remaining -= len(data)
                return data
        except (OSError, ValueError, RuntimeError):
            self.errors += 1
            return None

    def json(self, path, limit=JSON_LIMIT):
        data = self.read(path, limit)
        if data is None:
            return {}
        try:
            value = json.loads(data)
            if not isinstance(value, dict):
                raise ValueError("expected object")
            return value
        except (ValueError, RecursionError, UnicodeError):
            self.errors += 1
            return {}

    def entries(self, directory, *, directories=False):
        entries = []
        try:
            if Path(directory).is_symlink():
                raise ValueError("linked observation directory")
            with os.scandir(directory) as iterator:
                for index, entry in enumerate(iterator):
                    if index >= SCAN_LIMIT:
                        self.truncated = True
                        break
                    try:
                        valid = entry.is_dir(follow_symlinks=False) if directories else entry.is_file(follow_symlinks=False)
                        if valid:
                            entries.append((entry.stat(follow_symlinks=False).st_mtime, Path(entry.path)))
                    except OSError:
                        self.errors += 1
        except FileNotFoundError:
            return []
        except (OSError, ValueError):
            self.errors += 1
        return sorted(entries, key=lambda entry: entry[0], reverse=True)


def read_events(directory):
    directory = Path(directory).resolve()
    reader = Reader(directory, LOG_BUDGET)
    entries = [(stamp, path) for stamp, path in reader.entries(directory) if LOG_NAME.fullmatch(path.name)]
    records = []
    malformed = 0
    for _, path in entries[:4]:
        raw = reader.read(path, min(512 * 1024, reader.remaining), tail=True)
        if raw is None:
            continue
        for line in raw.splitlines():
            if not line.strip():
                continue
            try:
                record = json.loads(line)
                if not isinstance(record, dict) or record.get("schema_version") != 1 or not isinstance(record.get("event"), str):
                    raise ValueError("unknown event record")
                # Redact again when serving files created by older writers.
                records.append(redact(record))
            except (ValueError, RecursionError, UnicodeError):
                malformed += 1
    records.sort(key=lambda row: (str(row.get("ts", "")), str(row.get("event_id", ""))), reverse=True)
    info = {"available": bool(entries), "files": len(entries), "malformed_lines": malformed,
            "truncated": reader.truncated or len(records) > MAX_EVENTS,
            "error": f"{reader.errors} log file(s) unreadable" if reader.errors else None}
    return records[:MAX_EVENTS], info


def _needs_reobservation(receipt, status):
    """Same conservative cached-receipt distinction as Pool.needs_reobservation."""
    if not receipt:
        return True
    return (Pool._unproved_nonexecution(receipt)
            or bool(receipt.get("invalidated_nonexecution")) and status.get("pool_recovery_version") != 1)


def read_pool(config):
    config = Path(config).expanduser().resolve()
    config_reader = Reader(config.parent)
    settings = config_reader.json(config, 256 * 1024)
    if not isinstance(settings.get("state_root"), str):
        return [], [], {"available": False, "error": "Pool configuration is absent or invalid."}
    root = Path(settings["state_root"]).expanduser().resolve()
    reader = Reader(root)
    cache = reader.json(root / "fleet-cache.json") if (root / "fleet-cache.json").exists() else {}
    observed = _number(cache.get("observed_at"))
    age = max(0, time.time() - observed) if observed is not None else None
    cached_hosts = {item.get("id"): item for item in _list(cache.get("hosts")) if isinstance(item, dict)
                    and isinstance(item.get("id"), str)}
    fleet = []
    for host in _list(settings.get("hosts"))[:64]:
        if not isinstance(host, dict):
            continue
        cached = cached_hosts.get(host.get("id"), {})
        state = ("UNKNOWN" if not cached else "STALE" if age is None or age > 30 else
                 "OFFLINE" if not cached.get("online") else "BUSY" if cached.get("busy") else "IDLE")
        fleet.append(redact({"id": host.get("id"), "platform": cached.get("platform") or host.get("platform"),
                             "transport": "local-rpc" if host.get("local") else "ssh",
                             "address": "localhost" if host.get("local") else host.get("ssh"),
                             "state": state, "running": _number(cached.get("pool_jobs_active")),
                             "reason": cached.get("busy_code") or cached.get("offline_reason"),
                             "age_seconds": round(age, 1) if age is not None else None,
                             "evidence_observation": "CACHED_METADATA"}))
    requests = []
    entries = reader.entries(root / "mcp", directories=True)
    for _, directory in entries[:MAX_REQUESTS]:
        if not SAFE_ID.fullmatch(directory.name):
            continue
        request = reader.json(directory / "request.json")
        if not request:
            continue
        supervisor = reader.json(directory / "supervisor.json")
        batch_path = directory / "batch.json"
        batch = reader.json(batch_path) if batch_path.exists() else {}
        jobs = []
        recovery = False
        rows = _list(batch.get("jobs"))
        if len(rows) > 64 or len(_list(request.get("jobs"))) > 64:
            recovery = True
            reader.truncated = True
        for row in rows[:64]:
            if not isinstance(row, dict):
                recovery = True
                continue
            status = _object(row.get("status"))
            inputs = _object(row.get("input"))
            identifier = row.get("request_id")
            phase, outcome = row.get("phase"), status.get("outcome")
            receipt = (reader.json(root / "jobs" / (identifier + ".json"))
                       if phase not in {"WAITING", "REJECTED"} and isinstance(identifier, str)
                       and identifier.isalnum() and len(identifier) <= 64 else {})
            terminal = phase in {"DONE", "COLLECTING", "COLLECTION_BLOCKED"}
            unverified = terminal and (_needs_reobservation(receipt, status)
                                       or phase == "DONE" and _object(row.get("collection")).get("collection_format") != COLLECTION_FORMAT)
            qualified = (phase == "DONE" and isinstance(row.get("status"), dict) and isinstance(row.get("collection"), dict)
                         and isinstance(identifier, str) and not unverified and _finished_success(row))
            original = _object(receipt.get("last_status"))
            terminal = _object(receipt.get("terminal_observation"))
            confirmed = (all(original.get(key) == expected for key, expected in
                             {"state": "FINISHED", "outcome": "PASSED", "evidence": "COMPLETE", "cleanup": "CONFIRMED"}.items())
                         or terminal.get("outcome") == "PASSED" and terminal.get("cleanup") == "CONFIRMED"
                         and original.get("state") in {None, "UNKNOWN", "NOT_FOUND", "SUBMISSION_UNCONFIRMED"})
            if phase == "DONE" and outcome == "PASSED" and (receipt.get("request_id", identifier) != identifier or not confirmed):
                qualified = False
                unverified = True
            if unverified or phase == "DONE" and outcome == "PASSED" and not qualified:
                recovery = True
                phase, outcome = "BLOCKED", "UNVERIFIED"
            elif outcome == "PASSED" and phase != "DONE":
                outcome = "PENDING_EVIDENCE"
            jobs.append(redact({"request_id": identifier, "script": inputs.get("script"),
                                "phase": phase, "host": receipt.get("host") or status.get("pool_host")
                                or _object(status.get("decision")).get("selected"),
                                "platform": inputs.get("platform"), "outcome": outcome,
                                "reason": "REOBSERVATION_REQUIRED" if unverified else status.get("reason_code"),
                                "cleanup": status.get("cleanup"), "evidence": status.get("evidence")}))
        if not rows:
            jobs = [redact({"script": job.get("script"), "platform": job.get("platform"),
                            "phase": "ACCEPTED", "host": job.get("host")})
                    for job in _list(request.get("jobs"))[:64] if isinstance(job, dict)]
        result = batch.get("result") or supervisor.get("result") or "INCOMPLETE"
        if recovery or result == "PASSED" and (not jobs or any(job.get("outcome") != "PASSED" for job in jobs)):
            result = "INCOMPLETE"
        requests.append({"request_id": directory.name, "state": result,
                         "supervisor_state": redact(supervisor.get("state", "UNKNOWN")),
                         "source_frozen": (directory / "manifest.json").is_file(),
                         "updated_at": _iso(_number(supervisor.get("updated_at")) or directory.stat().st_mtime),
                         "evidence_observation": "CACHED_METADATA", "recovery_required": recovery, "jobs": jobs})
    info = {"available": root.is_dir(), "evidence_observation": "CACHED_METADATA", "age_seconds": age,
            "truncated": reader.truncated or len(entries) > MAX_REQUESTS,
            "error": f"{reader.errors} receipt(s) absent, unreadable or invalid" if reader.errors else None}
    return fleet, requests, info


def snapshot(config, log_dir):
    events, logs = read_events(log_dir)
    try:
        fleet, requests, pool = read_pool(config)
    except (OSError, ValueError, TypeError, RuntimeError, OverflowError):
        fleet, requests, pool = [], [], {"available": False, "error": "Pool metadata cannot be read safely."}
    durations = sorted(number for event in events if event.get("event") == "mcp.call.finished"
                       and (number := _number(event.get("duration_ms"))) is not None and number >= 0)
    warnings = [source["error"] for source in (logs, pool) if source.get("error")]
    if logs.get("truncated") or pool.get("truncated"):
        warnings.append("A bounded recent window is shown; older records are omitted.")
    if logs["malformed_lines"]:
        warnings.append(f"Skipped {logs['malformed_lines']} partial or malformed log line(s).")
    if any(event.get("event") == "observability.loss" for event in events):
        warnings.append("Logging loss was reported. Events cannot certify complete execution history.")
    if not logs["available"]:
        warnings.append("No MCP event files yet. Start an instrumented MCP client with the same log directory.")
    return {"schema_version": 1, "mode": "live", "observed_at": _iso(),
            "summary": {"events": len(events), "requests": len(requests),
                        "errors": sum(event.get("level") == "error" for event in events),
                        "active": sum(job.get("phase") in ACTIVE for request in requests for job in request["jobs"]),
                        "p95_duration_ms": durations[max(0, math.ceil(len(durations) * .95) - 1)] if durations else None},
            "sources": {"logs": logs, "pool": pool}, "fleet": fleet, "requests": requests,
            "events": events, "warnings": warnings}


class ConsoleServer(ThreadingHTTPServer):
    daemon_threads = True
    request_queue_size = 8

    def __init__(self, port, config, log_dir):
        self.config_path, self.log_dir = Path(config), Path(log_dir)
        self._slots = threading.BoundedSemaphore(8)
        self._snapshot_lock = threading.Lock()
        self._cached = None
        self._cached_at = 0.0
        self._refreshing = False
        super().__init__(("127.0.0.1", port), ConsoleHandler)

    def process_request(self, request, client_address):
        if not self._slots.acquire(blocking=False):
            self.shutdown_request(request)
            return
        try:
            super().process_request(request, client_address)
        except BaseException:
            self._slots.release()
            raise

    def process_request_thread(self, request, client_address):
        try:
            super().process_request_thread(request, client_address)
        finally:
            self._slots.release()

    def observation(self):
        launch = False
        with self._snapshot_lock:
            age = time.monotonic() - self._cached_at
            if not self._refreshing and (self._cached is None or age >= 1):
                self._refreshing = launch = True
            cached = self._cached
            refreshing = self._refreshing
        if launch:
            threading.Thread(target=self._refresh, name="mcp-console-reader", daemon=True).start()
        if cached is None:
            return {"schema_version": 1, "mode": "live", "observed_at": None, "stale": True,
                    "refreshing": True, "summary": {}, "sources": {"logs": {"available": False},
                    "pool": {"available": False}}, "fleet": [], "requests": [], "events": [],
                    "warnings": ["Reading the first bounded snapshot. No execution state is inferred."]}
        stale = age > 6
        warnings = list(cached["warnings"])
        if stale:
            warnings.append("Snapshot refresh is delayed. Displaying the last readable observation.")
        return {**cached, "stale": stale, "refreshing": refreshing, "warnings": warnings}

    def _refresh(self):
        try:
            observed = snapshot(self.config_path, self.log_dir)
            with self._snapshot_lock:
                self._cached = observed
                self._cached_at = time.monotonic()
        except Exception:
            # Preserve a previously readable snapshot and its original timestamp.
            pass
        finally:
            with self._snapshot_lock:
                self._refreshing = False


class ConsoleHandler(BaseHTTPRequestHandler):
    server_version = "OpenRCConsole/1"

    def setup(self):
        self.request.settimeout(5)
        super().setup()

    def log_message(self, *_):
        pass  # URLs and query strings are not log payloads.

    def _allowed(self):
        port = self.server.server_port
        allowed_hosts = {f"127.0.0.1:{port}", f"localhost:{port}"}
        if self.headers.get("Host", "").lower() not in allowed_hosts:
            return False
        origin = self.headers.get("Origin")
        if origin and origin not in {f"http://{host}" for host in allowed_hosts}:
            return False
        return self.headers.get("Sec-Fetch-Site", "") not in {"cross-site", "same-site"}

    def _send(self, status, data, content_type="application/json; charset=utf-8", *, download=False):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("Content-Security-Policy", "default-src 'self'; script-src 'self'; style-src 'self'; "
                         "img-src 'self' data:; connect-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'")
        if download:
            self.send_header("Content-Disposition", 'attachment; filename="openrc-mcp-events.jsonl"')
        self.end_headers()
        if self.command != "HEAD":
            try:
                self.wfile.write(data)
            except (OSError, TimeoutError):
                pass

    def do_GET(self):
        if not self._allowed():
            self._send(403, b'{"error":"local same-origin access required"}')
            return
        path = urlsplit(self.path).path
        if path in {"/api/snapshot", "/api/events.jsonl"}:
            value = self.server.observation()
            if path.endswith(".jsonl"):
                data = "".join(json.dumps(event, ensure_ascii=True, allow_nan=False) + "\n" for event in value["events"])
                self._send(200, data.encode(), "application/x-ndjson; charset=utf-8", download=True)
            else:
                self._send(200, json.dumps(value, ensure_ascii=True, allow_nan=False).encode())
            return
        assets = {"/": ("index.html", "text/html; charset=utf-8"),
                  "/index.html": ("index.html", "text/html; charset=utf-8"),
                  "/app.js": ("app.js", "text/javascript; charset=utf-8"),
                  "/style.css": ("style.css", "text/css; charset=utf-8")}
        if path not in assets:
            self._send(404, b'{"error":"not found"}')
            return
        filename, kind = assets[path]
        self._send(200, (STATIC / filename).read_bytes(), kind)

    def do_HEAD(self):
        self.do_GET()

    def do_POST(self):
        self._send(405, b'{"error":"read-only console"}')

    do_PUT = do_POST
    do_PATCH = do_POST
    do_DELETE = do_POST
    do_OPTIONS = do_POST


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--config", type=Path, default=Path(default_config()))
    parser.add_argument("--log-dir", type=Path, help="Override OPENRC_MCP_LOG_DIR for observation only")
    args = parser.parse_args(argv)
    if not 0 <= args.port <= 65535:
        parser.error("--port must be 0-65535")
    server = ConsoleServer(args.port, args.config, args.log_dir or default_log_dir(args.config))
    print(f"OpenRC MCP console: http://127.0.0.1:{server.server_port}/", flush=True)
    print("Read-only cached metadata. Add ?demo=1 for an explicitly labelled UI demonstration.", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
