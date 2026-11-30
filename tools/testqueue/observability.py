"""Best-effort MCP diagnostics, deliberately separate from authoritative receipts.

Producers only enqueue bounded, redacted records. One daemon per process writes
a shared, bounded rotating JSONL stream; a slow or full disk cannot block admission or deadlines.
These records explain activity. They never prove execution, cleanup or success.
"""
from __future__ import annotations

import atexit
from contextlib import contextmanager
from contextvars import ContextVar
from datetime import datetime, timezone
import json
import hashlib
import math
import os
from pathlib import Path
import queue
import re
import sys
import threading
import time
import uuid

SCHEMA_VERSION = 1
MAX_EVENT_BYTES = 16 * 1024
MAX_TEXT = 512
_SECRET = re.compile(r"(?i)(password|passwd|secret|token|authorization|cookie|credential|(?:private|api|access)[_-]?key|handle)")
_BEARER = re.compile(r"(?i)\bBearer\s+[^\s,;\"']+")
_ASSIGNMENT = re.compile(r"(?i)\b(password|passwd|secret|token|api[_-]?key|authorization|cookie|credential)=([^\s&;,]+)")
_USERINFO = re.compile(r"(\w+://)[^\s/@]+:[^\s/@]+@")
_TOKEN = re.compile(r"\b(?:sk-[A-Za-z0-9_-]+|gh[pousr]_[A-Za-z0-9_]+|AKIA[A-Z0-9]{16})\b")
_CONTEXT = ContextVar("openrc_observation", default={})
_WRITERS = {}
_WRITERS_LOCK = threading.Lock()


def default_log_dir(config=None):
    override = os.environ.get("OPENRC_MCP_LOG_DIR")
    if override:
        return Path(override)
    config = config or os.environ.get("OPENRC_TESTPOOL_CONFIG")
    parent = Path(config).parent if config else (
        Path(os.environ.get("PROGRAMDATA", "/var/tmp")) / "OpenRC" / "testpool")
    return parent / "logs" / "mcp"


def redact(value, *, depth=0):
    """Bound diagnostic content and scrub credential-shaped fields and strings."""
    if depth > 5:
        return "[depth limited]"
    if isinstance(value, dict):
        result = {}
        for key, item in list(value.items())[:40]:
            key = str(key)[:80]
            result[key] = "[redacted]" if _SECRET.search(key) else redact(item, depth=depth + 1)
        if len(value) > 40:
            result["_truncated_fields"] = len(value) - 40
        return result
    if isinstance(value, (list, tuple)):
        return [redact(item, depth=depth + 1) for item in value[:64]]
    if value is None or type(value) in (bool, int):
        return value
    if isinstance(value, float):
        return value if math.isfinite(value) else None
    text = str(value)
    text = _BEARER.sub("Bearer [redacted]", text)
    text = _ASSIGNMENT.sub(lambda match: match[1] + "=[redacted]", text)
    text = _USERINFO.sub(r"\1[redacted]@", text)
    text = _TOKEN.sub("[redacted]", text)
    text = "".join(char if ord(char) >= 32 else " " for char in text)
    return text[:MAX_TEXT] + ("…" if len(text) > MAX_TEXT else "")


def argument_summary(arguments):
    """Allowlist operational fields; never record arbitrary UI text or commands."""
    try:
        return _argument_summary(arguments)
    except Exception:
        return {"metadata_unavailable": True}


def _argument_summary(arguments):
    if not isinstance(arguments, dict):
        return {}
    allowed = {"request_id", "script", "platform", "host", "rendering_driver", "timeout",
               "wait_s", "detail", "refresh", "limit", "headless", "resolution"}
    def safe(key, value):
        if key == "script":
            return value if isinstance(value, str) and re.fullmatch(r"res://[A-Za-z0-9_./-]+\.gd", value) else "[invalid script]"
        if key == "platform":
            platforms = {"windows", "linux", "darwin", "any"}
            return value if (isinstance(value, str) and value in platforms or isinstance(value, list)
                             and all(isinstance(item, str) and item in platforms for item in value)) else "[invalid platform]"
        if key in {"timeout", "wait_s", "limit"}:
            return value if (type(value) is int and abs(value) <= 10**12
                             or type(value) is float and math.isfinite(value)) else "[invalid number]"
        if key in {"headless", "refresh"}:
            return value if type(value) is bool else "[invalid boolean]"
        return value if isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_.:/-]{1,100}", value) else "[invalid value]"
    result = {key: safe(key, value) for key, value in arguments.items() if key in allowed}
    result["argument_names"] = [key if key in allowed | {"jobs", "source", "args", "command", "text", "value"}
                                else "[other field]" for key in list(arguments)[:40]]
    jobs = arguments.get("jobs")
    if isinstance(jobs, list):
        result["job_count"] = len(jobs)
        result["jobs"] = [{key: safe(key, value) for key, value in job.items() if key in allowed}
                          for job in jobs[:64] if isinstance(job, dict)]
    return redact(result)


def rpc_identity(value):
    """String JSON-RPC IDs are opaque client data, not safe text to persist."""
    if type(value) is int or value is None:
        return value
    return "sha256:" + hashlib.sha256(str(value).encode("utf-8", "surrogatepass")).hexdigest()[:20]


def request_identity(value):
    if value is None:
        return None
    if isinstance(value, str) and re.fullmatch(r"[A-Za-z0-9_-]{1,80}", value):
        return redact(value)
    return rpc_identity(value)


@contextmanager
def context(**fields):
    token = _CONTEXT.set({**_CONTEXT.get(), **fields})
    try:
        yield
    finally:
        _CONTEXT.reset(token)


class EventWriter:
    """One bounded spool per process; append/rotation lock runs only in its daemon."""

    def __init__(self, directory, *, max_bytes=4 * 1024 * 1024, backups=3, capacity=512):
        self.directory = Path(directory)
        self.max_bytes = max(1024, int(max_bytes))
        self.backups = max(1, int(backups))
        self.queue = queue.Queue(maxsize=capacity)
        self.instance = uuid.uuid4().hex[:12]
        self.path = self.directory / "mcp-events.jsonl"
        self.dropped = 0
        self.write_errors = 0
        self.written = 0
        self.sequence = 0
        self._lock = threading.Lock()
        self._pending = 0
        self._drained = threading.Condition(self._lock)
        self._last_warning = -math.inf
        self._thread = threading.Thread(target=self._run, name="mcp-event-writer", daemon=True)
        self._thread.start()

    def emit(self, event, *, directory=None, **fields):
        if "rpc_id" in fields:
            fields["rpc_id"] = rpc_identity(fields["rpc_id"])
        if "request_id" in fields:
            fields["request_id"] = request_identity(fields["request_id"])
        with self._lock:
            self.sequence += 1
            sequence = self.sequence
        record = {**redact(fields), "schema_version": SCHEMA_VERSION,
                  "event_id": f"{self.instance}-{sequence}", "sequence": sequence,
                  "ts": datetime.now(timezone.utc).isoformat(timespec="milliseconds"),
                  "monotonic_ns": time.monotonic_ns(), "pid": os.getpid(),
                  "event": str(event)[:80]}
        encoded = (json.dumps(record, ensure_ascii=True, allow_nan=False, separators=(",", ":")) + "\n").encode("utf-8")
        if len(encoded) > MAX_EVENT_BYTES:
            original_bytes = len(encoded)
            envelope = {"schema_version", "event_id", "sequence", "ts", "monotonic_ns", "pid", "event",
                        "component", "level", "correlation_id", "request_id", "job_id", "tool", "status"}
            record = {key: value[:160] if isinstance(value, str) else value
                      for key, value in record.items() if key in envelope and type(value) in (str, int, float, bool, type(None))}
            record["detail"] = {"truncated": True, "original_bytes": original_bytes}
            encoded = (json.dumps(record, ensure_ascii=True, allow_nan=False) + "\n").encode("utf-8")
        try:
            with self._lock:
                self._pending += 1
            self.queue.put_nowait((encoded, Path(directory) if directory is not None else self.directory))
        except queue.Full:
            with self._drained:
                self.dropped += 1
                self._pending -= 1
                self._drained.notify_all()
            return False
        return True

    def _write(self, data, directory=None):
        from tools.testqueue.common import Singleton
        directory = (self.directory if directory is None else Path(directory)).expanduser().absolute()
        directory.mkdir(parents=True, exist_ok=True, mode=0o700)
        path = directory / "mcp-events.jsonl"
        deadline = time.monotonic() + 0.25
        while True:
            try:
                guard = Singleton(directory / ".mcp-events.lock")
                break
            except OSError:
                if time.monotonic() >= deadline:
                    raise
                time.sleep(0.01)
        try:
            if path.exists() and path.stat().st_size + len(data) > self.max_bytes:
                for index in range(self.backups, 0, -1):
                    source = path if index == 1 else Path(str(path) + f".{index - 1}")
                    target = Path(str(path) + f".{index}")
                    if source.exists():
                        source.replace(target)
            # os.write must append the encoded bytes unchanged on Windows too;
            # text-mode LF expansion breaks byte limits and partial-line recovery.
            flags = (os.O_RDWR | os.O_CREAT | os.O_APPEND | getattr(os, "O_NOFOLLOW", 0)
                     | getattr(os, "O_BINARY", 0))
            descriptor = os.open(path, flags, 0o600)
            try:
                size = os.fstat(descriptor).st_size
                if size:
                    os.lseek(descriptor, -1, os.SEEK_END)
                    if os.read(descriptor, 1) != b"\n":
                        data = b"\n" + data  # resync after an interrupted/ENOSPC partial record
                remaining = memoryview(data)
                while remaining:
                    count = os.write(descriptor, remaining)
                    if count <= 0:
                        raise OSError("event file write made no progress")
                    remaining = remaining[count:]
            finally:
                os.close(descriptor)
        finally:
            guard.close()

    def _run(self):
        reported_loss = (0, 0)
        while True:
            data, directory = self.queue.get()
            try:
                loss = (self.dropped, self.write_errors)
                if loss != reported_loss:
                    marker = {"schema_version": SCHEMA_VERSION, "event": "observability.loss",
                              "event_id": f"{self.instance}-loss-{sum(loss)}", "component": "logging",
                              "ts": datetime.now(timezone.utc).isoformat(timespec="milliseconds"),
                              "level": "warning", "detail": {"dropped_events": loss[0], "write_errors": loss[1]}}
                    self._write((json.dumps(marker) + "\n").encode("utf-8"), directory)
                    reported_loss = loss
                self._write(data, directory)
                self.written += 1
            except Exception:
                self.write_errors += 1
                # stderr belongs to diagnostics, stdout remains JSON-RPC only.
                if time.monotonic() - self._last_warning >= 60:
                    self._last_warning = time.monotonic()
                    try:
                        if sys.__stderr__:
                            sys.__stderr__.write("OpenRC MCP: diagnostic log write failed; execution is unaffected.\n")
                    except (OSError, ValueError):
                        pass
            finally:
                self.queue.task_done()
                with self._drained:
                    self._pending -= 1
                    self._drained.notify_all()

    def flush(self, timeout=1.0):
        """Drain accepted records within a budget; false if any record was lost.

        This closes each append but does not fsync or certify power-loss durability.
        """
        deadline = time.monotonic() + timeout
        with self._drained:
            while self._pending and time.monotonic() < deadline:
                self._drained.wait(max(0, deadline - time.monotonic()))
            return not self._pending and not self.dropped and not self.write_errors


def emit(event, *, directory=None, config=None, **fields):
    """Never let optional diagnostics alter a tool or queue result."""
    if os.environ.get("OPENRC_MCP_LOGGING", "1").lower() in {"0", "false", "off"}:
        return False
    try:
        directory = Path(directory) if directory is not None else default_log_dir(config)
        key = os.getpid()
        with _WRITERS_LOCK:
            writer = _WRITERS.get(key)
            if writer is None:
                writer = _WRITERS[key] = EventWriter(directory)
        return writer.emit(event, directory=directory, **{**_CONTEXT.get(), **fields})
    except Exception:
        return False


def flush(timeout=1.0):
    deadline = time.monotonic() + timeout
    with _WRITERS_LOCK:
        writers = list(_WRITERS.values())
    return all([writer.flush(max(0, deadline - time.monotonic())) for writer in writers])


atexit.register(flush, 0.5)
