"""Time-gated retention rehearsal. The CLI operates only on the dedicated guest raw mount."""
import argparse
from contextlib import ExitStack, closing, contextmanager
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import select
import socket
import stat
import subprocess
import sys
import time
import urllib.error
import urllib.request

from openrc_telemetry.config import Config, PACKAGE_DIR
from openrc_telemetry.storage import RAW_TTL, RawStore

MOUNT = Path("/var/lib/openrc-telemetry/raw")
BASE = MOUNT / "retention-drills"
DATABASES = tuple(name + suffix for name in ("raw.sqlite", "aggregates.sqlite") for suffix in ("", "-wal", "-shm"))
ALLOWED = {*DATABASES, "state.json", "receipt.json", ".pending", ".lock"}
BATCH = hashlib.sha256(b"openrc retention drill synthetic batch").hexdigest()[:32]
SESSION = hashlib.sha256(b"openrc retention drill synthetic session").hexdigest()[:32]
MARKERS = (BATCH.encode(), SESSION.encode())


class GateFailure(Exception):
    """A fixed category safe for a receipt."""


def require(ok, category):
    if not ok:
        raise GateFailure(category)


def sync_dir(directory):
    fd = os.open(directory, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def save(directory, name, value):
    temporary = directory / ".pending"
    with temporary.open("w", encoding="ascii") as stream:
        json.dump(value, stream, sort_keys=True)
        stream.write("\n")
        stream.flush()
        os.fsync(stream.fileno())
    os.replace(temporary, directory / name)
    sync_dir(directory)


def private_directory(directory):
    entry = directory.lstat()
    if not stat.S_ISDIR(entry.st_mode) or stat.S_IMODE(entry.st_mode) != 0o700 or entry.st_uid != os.geteuid():
        raise ValueError("expected a private directory owned by the drill account")


def run_directory(base, name):
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]{0,47}", name):
        raise ValueError("invalid run name")
    private_directory(base)
    return base / name


def inspect_directory(directory):
    private_directory(directory)
    for item in directory.iterdir():
        entry = item.lstat()
        if (item.name not in ALLOWED or not stat.S_ISREG(entry.st_mode) or entry.st_nlink != 1
                or entry.st_uid != os.geteuid()):
            raise ValueError("unexpected drill directory contents")


def arm(base, name, now=time.time):
    directory = run_directory(base, name)
    directory.mkdir(mode=0o700)
    sync_dir(base)
    save(directory, "state.json", {"phase": "armed", "armed_at": int(now())})


def marker_present(directory):
    for suffix in ("", "-wal", "-shm"):
        path = directory / ("raw.sqlite" + suffix)
        try:
            content = path.read_bytes()
        except FileNotFoundError:
            continue
        if any(marker in content for marker in MARKERS):
            return True
    return False


def rows(directory):
    with closing(RawStore(directory / "raw.sqlite", read_only=True)) as raw, raw.read_snapshot(), raw.connection() as conn:
        return (raw.count(), conn.execute("SELECT COUNT(*) FROM events").fetchone()[0])


def verified_absence(directory):
    wal = directory / "raw.sqlite-wal"
    return rows(directory) == (0, 0) and (not wal.exists() or wal.stat().st_size == 0) and not marker_present(directory)


@contextmanager
def receiver(directory):
    # No ambient receiver configuration, credentials, proxy or external ingress.
    env = {"PATH": os.defpath, "PYTHONPATH": str(PACKAGE_DIR.parent), "OPENRC_TELEMETRY_RELEASES": "v0.2.7",
           "OPENRC_TELEMETRY_RAW_DIR": str(directory), "OPENRC_TELEMETRY_AGGREGATES_DIR": str(directory),
           "OPENRC_TELEMETRY_SCHEMA_DIR": str(Config().schema_dir)}
    with socket.socket() as reservation:
        reservation.bind(("127.0.0.1", 0))
        port = reservation.getsockname()[1]
    process = subprocess.Popen([sys.executable, "-B", "-m", "openrc_telemetry", "serve", "--port", str(port)],
                               cwd=directory, env=env, stdin=subprocess.DEVNULL,
                               stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    try:
        yield process, port
    finally:
        if process.poll() is None:
            process.terminate()
        try:
            process.wait(timeout=5)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait()
        process.stderr.close()


def wait_health(process, port):
    deadline = time.monotonic() + 20
    client = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    while time.monotonic() < deadline:
        require(process.poll() is None, "receiver_exit")
        try:
            with client.open(f"http://127.0.0.1:{port}/healthz", timeout=1) as response:
                if response.status == 200:
                    return
        except (OSError, urllib.error.URLError):
            pass
        time.sleep(.15)
    raise GateFailure("receiver_start")


def seed(directory, now):
    from openrc_telemetry.contract import load_contracts
    config = Config()
    example = json.loads((config.schema_dir.parent / "examples/batch.json").read_text())
    example.update(batch_id=BATCH, session_id=SESSION)
    body = json.dumps(example, separators=(",", ":")).encode()
    load_contracts(config.schema_dir).validate_ingest(body, {example["build"]["release_id"]})
    with receiver(directory) as (process, port):
        wait_health(process, port)
        received = int(now())
        with closing(RawStore(directory / "raw.sqlite")) as raw:
            accepted = raw.ingest(BATCH, hashlib.sha256(body).hexdigest(), SESSION,
                                  [event["seq"] for event in example["events"]], body, received)
        require(accepted == "accepted" and marker_present(directory), "seed_failed")
    return received


def wait_busy(process):
    deadline = time.monotonic() + 25
    log = b""
    while time.monotonic() < deadline and process.poll() is None:
        if select.select([process.stderr], [], [], .25)[0]:
            chunk = os.read(process.stderr.fileno(), 4096)
            if not chunk:
                break
            log = (log + chunk)[-8192:]
            if b"purge category=checkpoint_busy" in log:
                return
    raise GateFailure("checkpoint_busy_unobserved")


def exercise(directory, now):
    # The old reader pins the pre-delete view before the restarted receiver opens its writer.
    with closing(RawStore(directory / "raw.sqlite", read_only=True)) as reader:
        with receiver_after_snapshot(directory, reader) as (process, port):
            wait_health(process, port)
            deadline = time.monotonic() + 40
            while time.monotonic() < deadline:
                require(process.poll() is None, "receiver_exit")
                if verified_absence(directory):
                    return int(now())
                time.sleep(.25)
    raise GateFailure("retry_truncation_unobserved")


@contextmanager
def receiver_after_snapshot(directory, reader):
    with ExitStack() as running:
        with reader.read_snapshot():
            require(reader.count() == 1 and marker_present(directory), "seed_missing")
            process, port = running.enter_context(receiver(directory))
            wait_busy(process)
            require(reader.count() == 1 and rows(directory) == (0, 0), "reader_isolation")
        # Close even the idle read-only connection before observing the receiver retry.
        reader.close()
        yield process, port


def cleanup(directory):
    for name in (*DATABASES, ".pending"):
        (directory / name).unlink(missing_ok=True)
    (directory / "state.json").unlink(missing_ok=True)
    sync_dir(directory)


def tick(base, name, now=time.time, start=seed, probe=exercise, absent=verified_absence):
    directory = run_directory(base, name)
    inspect_directory(directory)
    with (directory / ".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        receipt = directory / "receipt.json"
        if receipt.exists():
            cleanup(directory)
            return json.loads(receipt.read_text())["outcome"]
        state_file = directory / "state.json"
        state = json.loads(state_file.read_text()) if state_file.exists() else {"phase": "interrupted"}
        phase = state["phase"]
        at = int(now())
        try:
            if phase == "armed":
                from openrc_telemetry.cli import purge_margin_s
                require(not any((directory / file).exists() for file in DATABASES), "unexpected_store")
                state["phase"] = "seeding"
                save(directory, "state.json", state)
                state["received_at"] = start(directory, now)
                state["probe_at"] = state["received_at"] + RAW_TTL - purge_margin_s(Config())
                state["phase"] = "waiting"
                save(directory, "state.json", state)
                return "waiting"
            require(phase in ("waiting", "erased"), "interrupted")
            received = state["received_at"]
            bound = received + RAW_TTL
            require(at >= received, "clock_regression")
            if phase == "waiting":
                require(at < bound, "missed_deadline")
                if at < state["probe_at"]:
                    return "waiting"
                state["phase"] = "probing"
                save(directory, "state.json", state)
                state["erased_at"] = probe(directory, now)
                require(at <= state["erased_at"] < bound, "missed_deadline")
                state["phase"] = "erased"
                save(directory, "state.json", state)
                return "erased"
            require(at >= state["erased_at"], "clock_regression")
            if at < bound:
                return "erased"
            require(absent(directory), "residue")
            outcome, result = "pass", "complete"
        except GateFailure as error:
            outcome, result = "fail", str(error)
        except Exception:
            outcome, result = "fail", "operation_failed"
        record = {key: state[key] for key in ("armed_at", "received_at", "erased_at") if key in state}
        record.update(outcome=outcome, check=result, checked_at=int(now()))
        save(directory, "receipt.json", record)
        cleanup(directory)
        return outcome


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("arm", "tick"))
    parser.add_argument("name")
    args = parser.parse_args()
    os.umask(0o077)
    if not MOUNT.is_mount() or MOUNT.resolve() != MOUNT:
        parser.error("dedicated raw mount is required")
    if args.action == "arm":
        arm(BASE, args.name)
        return 0
    result = tick(BASE, args.name)
    print(result)
    return int(result == "fail")


if __name__ == "__main__":
    raise SystemExit(main())
