"""Run Godot with bounded diagnostics, retained logs and a machine-readable verdict.

Default operation uses Python's standard library. Optional OS resource sampling
uses pinned psutil; arguments after -- are passed without a shell.
"""
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import math
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile
import threading
import time
import uuid


ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
# API validation prints failures through print_error(), with this own prefix,
# and the pinned editor can still exit zero. Treat those records as errors too.
DIAGNOSTIC = re.compile(r"^\s*((?:(?:SCRIPT|SHADER)\s+)?ERROR|WARNING|Validate extension JSON):\s*(.*)")
DEFAULT_OUT = Path(__file__).resolve().parents[2] / "tmp" / "godot-checks"


def inspect_log(path: Path, required: list[str], *, max_chars: int | None = None) -> dict:
    """Scan bounded line fragments; retain counts and at most 20 diagnostic samples."""
    counts = {"error": 0, "warning": 0}
    samples = []
    found = [False] * len(required)
    continuation = False
    line_number = 0
    overlap = ""
    overlap_size = max((len(s) for s in required), default=1)
    context_sample = None
    read_chars = 0
    with path.open("r", encoding="utf-8", errors="replace") as stream:
        while fragment := stream.readline(65536):
            read_chars += len(fragment)
            if max_chars is not None and read_chars > max_chars:
                raise ValueError("log grew beyond the bounded scan size")
            if not continuation:
                line_number += 1
            clean = ANSI.sub("", fragment).rstrip("\r\n")
            # Literal completion markers can cross read boundaries, including long lines.
            combined = overlap + clean
            for i, marker in enumerate(required):
                found[i] = found[i] or marker in combined
            overlap = combined[-overlap_size:]
            match = None if continuation else DIAGNOSTIC.match(clean)
            if match:
                context_sample = None
                severity = "warning" if match[1] == "WARNING" else "error"
                counts[severity] += 1
                if len(samples) < 20:
                    samples.append({"severity": severity, "kind": match[1],
                                    "line": line_number, "message": match[2][:1000], "context": []})
                    context_sample = samples[-1]
            elif (not continuation and context_sample is not None
                  and line_number <= context_sample["line"] + 3 and clean.strip()):
                context_sample["context"].append(clean[:1000])
            continuation = not fragment.endswith("\n")
            if not continuation:
                overlap = ""
    return {"counts": counts, "diagnostics": samples,
            "missing_required_text": [s for s, seen in zip(required, found) if not seen]}


def stop_process(process: subprocess.Popen) -> str:
    """Terminate this invocation's process tree, never other Godot instances."""
    cleanup_error = ""
    if os.name == "nt":
        # Windows console Godot launches a companion executable. Kill both while
        # the parent is alive; taskkill also handles ordinary test subprocesses.
        if process.poll() is None:
            try:
                result = subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"],
                                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                        timeout=10, check=False, creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0)
                if result.returncode and process.poll() is None:
                    cleanup_error = "taskkill failed; only the direct process could be terminated"
            except (OSError, subprocess.SubprocessError) as error:
                cleanup_error = f"process-tree cleanup failed: {error}"
    else:
        try:
            os.killpg(process.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        except OSError as error:
            cleanup_error = f"process-group cleanup failed: {error}"
    try:
        if process.poll() is None:
            process.kill()
        process.wait(timeout=10)
    except (OSError, subprocess.SubprocessError) as error:
        cleanup_error = f"process cleanup failed: {error}"
    return cleanup_error


def run_checked(command: list[str], out_dir: Path = DEFAULT_OUT, *, timeout: float = 60,
                max_log_bytes: int = 8 * 1024 * 1024, warnings_as_errors: bool = False,
                required: list[str] | None = None, label: str = "godot",
                resources: bool = False, resource_interval: float = 1.0,
                resource_max_samples: int = 2100, resource_disk_paths=(),
                resource_threads: bool = False, host_state_helper: Path | None = None) -> dict:
    required = required or []
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
    from tools.testqueue.common import enabled, inherited
    if (os.environ.get("OPENRC_TESTPOOL_CONFIG") and not os.environ.get("OPENRC_TESTQUEUE_CONTEXT")
            and "--script" in command and "--headless" in command
            and not resources and host_state_helper is None):
        from tools.testqueue.presets import scheduling
        from tools.testqueue.common import rpc
        approved_engine = rpc("hosts")["engine"]["path"]
        script_index = command.index("--script") + 1
        if (Path(command[0]).resolve() == Path(approved_engine).resolve() and script_index < len(command)
                and scheduling("checked", {"script": command[script_index], "headless": True})["workload"] != "performance"):
            from tools.testqueue.pool_checked import checked as pool_checked
            return pool_checked(command, out_dir=out_dir, timeout=timeout, required=required, max_log_bytes=max_log_bytes,
                                warnings_as_errors=warnings_as_errors, label=label)
    engine_argv = command[:command.index("--")] if "--" in command else command
    engine_headless = bool(command) and Path(command[0]).name.lower().startswith("godot") and "--headless" in engine_argv
    if enabled() and not inherited("headless" if engine_headless else "rendered"):
        if resources or host_state_helper is not None:
            raise ValueError("resource/performance checks require a separately qualified inherited attempt")
        from tools.testqueue.integration import checked
        return checked(command, timeout=timeout, required=required, max_log_bytes=max_log_bytes,
                       warnings_as_errors=warnings_as_errors, label=label)
    if enabled() and (resources or host_state_helper is not None):
        if not inherited("performance"):
            raise ValueError("resource/performance checks require an exclusive inherited attempt")
    if type(resources) is not bool:
        raise ValueError("resources must be a boolean")
    if (not command or type(timeout) not in (int, float) or not math.isfinite(timeout)
            or timeout <= 0 or type(max_log_bytes) is not int or max_log_bytes <= 0):
        raise ValueError("command, finite positive timeout and positive integer log limit required")
    if any(not s or len(s) > 4096 or "\n" in s or "\r" in s for s in required):
        raise ValueError("required text must be a nonempty single-line literal of at most 4096 characters")
    if host_state_helper is not None and not resources:
        raise ValueError("host-state capture requires --resources to measure helper and runner overhead")
    resource_backend = None
    resource_source_hashes = {}
    if resources:
        # Validate configuration/dependency before launching anything. Import only
        # on demand, leaving ordinary test runs free of polling/dependencies.
        if __package__:
            from .resource_samples import ResourceSampler, load_backend, validate_options
        else:
            from resource_samples import ResourceSampler, load_backend, validate_options
        validate_options(interval=resource_interval, max_samples=resource_max_samples,
                         disk_paths=resource_disk_paths, include_threads=resource_threads)
        if Path(command[0]).name.lower().endswith("_console.exe"):
            raise ValueError("resource sampling needs the direct Godot .exe, not its _console.exe launcher")
        resource_backend = load_backend()
        resource_source_hashes = {
            name: hashlib.sha256(Path(__file__).with_name(name).read_bytes()).hexdigest()
            for name in ("run_checked.py", "resource_samples.py")}
    elif resource_interval != 1.0 or resource_max_samples != 2100 or resource_disk_paths or resource_threads:
        raise ValueError("resource options require --resources")
    out_dir = Path(out_dir).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)
    prefix = re.sub(r"[^a-zA-Z0-9_.-]", "_", label)[:60].strip(".") or "godot"
    directory = Path(tempfile.mkdtemp(prefix=prefix + "-", dir=out_dir))
    log = directory / "engine.log"
    report_path = directory / "report.json"
    started = time.monotonic()
    capture_id = str(uuid.uuid4())
    report = {"format": "openrc-godot-check v1", "capture_id": capture_id,
              "command": command, "cwd": os.getcwd(),
              "started_utc": datetime.now(timezone.utc).isoformat(), "label": label,
              "log": str(log), "report": str(report_path), "timeout_seconds": timeout,
              "max_log_bytes": max_log_bytes, "warnings_as_errors": warnings_as_errors,
              "required_text": required, "process_exit": None, "complete": False}
    reason = ""
    detail = ""
    overflow = threading.Event()
    read_errors = []
    process = None
    reader = None
    sampler = None
    resource_failure = ""
    host = None
    host_failure = ""
    helper_sampler = None
    runner_sampler = None
    host_overhead_failure = ""
    # Also protects checks of already published binaries launched with ordinary player arguments.
    child_env = {**os.environ, "OPENRC_DIAGNOSTIC_CAPTURE_ID": capture_id, "OPENRC_CHECK_PYTHON": sys.executable,
                 "OPENRC_TELEMETRY_DISABLE": "1"}
    raw_helper_identity = None
    raw_helper_error = ""
    if host_state_helper is not None:
        # A caller's stale environment must not impersonate this run's helper.
        child_env.pop("OPENRC_RAW_CLOCK_HELPER", None)
        child_env.pop("OPENRC_RAW_CLOCK_HELPER_SHA256", None)
        if sys.platform == "darwin":
            try:
                if __package__:
                    from .macos_host_state import _file_identity
                else:
                    from macos_host_state import _file_identity
                helper_path = Path(host_state_helper).absolute()
                raw_helper_identity = _file_identity(helper_path)
                if not os.access(helper_path, os.X_OK):
                    raise ValueError("helper is not executable")
                child_env["OPENRC_RAW_CLOCK_HELPER"] = os.fspath(helper_path)
                child_env["OPENRC_RAW_CLOCK_HELPER_SHA256"] = raw_helper_identity[0]
            except (OSError, ValueError) as error:
                raw_helper_identity = None
                raw_helper_error = f"raw helper identity unavailable: {error}"[:500]

    def collect(source, destination):
        remaining = max_log_bytes
        total = 0
        try:
            while block := source.read1(65536):
                destination.write(block[:remaining])
                remaining -= min(len(block), remaining)
                total += len(block)
                if total > max_log_bytes:
                    overflow.set()
                    break
            destination.flush()
        except Exception as error:
            # Exceptions in a worker thread never propagate to the supervisor.
            # Any collector failure must explicitly invalidate the capture.
            read_errors.append(f"{type(error).__name__}: {error}")
        finally:
            try:
                source.close()
            except (OSError, ValueError) as error:
                read_errors.append(f"output pipe close failed: {error}")

    try:
        with log.open("wb") as destination:
            try:
                process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                           stdin=subprocess.DEVNULL, start_new_session=os.name != "nt",
                                           env=child_env, creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0)
            except OSError as error:
                reason, detail = "launch_error", str(error)
            if process is not None:
                reader = threading.Thread(target=collect, args=(process.stdout, destination), daemon=True)
                reader.start()
                if resources:
                    try:
                        sampler = ResourceSampler(process.pid, interval=resource_interval,
                                                  max_samples=resource_max_samples,
                                                  disk_paths=resource_disk_paths, backend=resource_backend,
                                                  include_threads=resource_threads,
                                                  raw_uptime=raw_helper_identity is not None,
                                                  owned_process=process)
                    except Exception as error:
                        resource_failure = f"{type(error).__name__}: {error}"[:1000]
                if host_state_helper is not None:
                    try:
                        if __package__:
                            from .macos_host_state import HostStateCapture
                        else:
                            from macos_host_state import HostStateCapture
                        host = HostStateCapture(Path(host_state_helper), capture_id, process.pid,
                                                min(3600, max(1, math.ceil(timeout))),
                                                directory / "host-state.jsonl")
                        if raw_helper_identity is not None and host.helper_identity != raw_helper_identity:
                            host.identity_errors.append("helper_identity_changed_between_game_and_host_launch")
                        if raw_helper_error:
                            host_failure = raw_helper_error
                        helper_sampler = ResourceSampler(host.process.pid, interval=resource_interval,
                                                         max_samples=resource_max_samples,
                                                         backend=resource_backend,
                                                         raw_uptime=raw_helper_identity is not None,
                                                         owned_process=host.process)
                        runner_sampler = ResourceSampler(os.getpid(), interval=resource_interval,
                                                         max_samples=resource_max_samples,
                                                         backend=resource_backend,
                                                         raw_uptime=raw_helper_identity is not None)
                    except Exception as error:
                        host_failure = f"{type(error).__name__}: {error}"[:1000]
                while process.poll() is None or reader.is_alive():
                    if overflow.is_set():
                        reason = "log_limit"
                        break
                    if read_errors:
                        reason, detail = "runner_error", read_errors[0]
                        break
                    if time.monotonic() - started >= timeout:
                        reason = "timeout"
                        break
                    if sampler is not None and not resource_failure and process.poll() is None:
                        try:
                            sampler.poll()
                        except Exception as error:
                            # A telemetry failure does not terminate a healthy game.
                            resource_failure = f"{type(error).__name__}: {error}"[:1000]
                    if host is not None and not host_overhead_failure and process.poll() is None:
                        try:
                            if helper_sampler is not None:
                                helper_sampler.poll()
                            if runner_sampler is not None:
                                runner_sampler.poll()
                        except Exception as error:
                            host_overhead_failure = f"{type(error).__name__}: {error}"[:1000]
                    time.sleep(0.02)
                if reason:
                    detail = stop_process(process) or detail
                reader.join(timeout=2)
                if reader.is_alive():
                    reason, detail = "runner_error", "output pipe remained open after process termination"
                report["process_exit"] = process.poll()
                # The last read may finish between the poll and loop condition.
                if overflow.is_set():
                    reason = "log_limit"
                if read_errors:
                    reason, detail = "runner_error", read_errors[0]
                report["complete"] = not reason
    except KeyboardInterrupt:
        reason = "interrupted"
        if process is not None:
            detail = stop_process(process)
        if reader is not None:
            reader.join(timeout=2)
    except OSError as error:
        reason, detail = "runner_error", str(error)
        if process is not None:
            detail = stop_process(process) or detail

    if process is not None:
        report["process_exit"] = process.poll()
    report.update(inspect_log(log, required))
    if not reason:
        if report["process_exit"] != 0:
            reason = "process_exit"
        elif report["counts"]["error"]:
            reason = "engine_error"
        elif warnings_as_errors and report["counts"]["warning"]:
            reason = "warning"
        elif report["missing_required_text"]:
            reason = "missing_required_text"
        else:
            reason = "passed"
    codes = {"passed": 0, "timeout": 124, "log_limit": 125, "runner_error": 125,
             "launch_error": 127, "interrupted": 130}
    code = codes.get(reason, 1)
    if reason == "process_exit" and 0 < report["process_exit"] < 124:
        code = report["process_exit"]
    report.update(reason=reason, detail=detail, exit_code=code, ok=code == 0,
                  elapsed_seconds=round(time.monotonic() - started, 6), log_bytes=log.stat().st_size)
    digest = hashlib.sha256()
    with log.open("rb") as stream:
        while block := stream.read(65536):
            digest.update(block)
    report["log_sha256"] = digest.hexdigest()
    if resources:
        resource_path = directory / "resources.json"
        try:
            if sampler is None:
                raise RuntimeError(resource_failure or "resource sampler was not started; no resource artifact is available")
            resource_report = sampler.finish()
            if resource_failure:
                resource_report["coverage"] = "partial"
                resource_report["required_coverage"] = "partial"
                resource_report["runner_sampler_error"] = resource_failure
            resource_report["capture_id"] = capture_id
            resource_report["invocation"] = {
                "capture_id": capture_id,
                "command": command, "cwd": report["cwd"], "started_utc": report["started_utc"],
                "process_exit": report["process_exit"], "reason": reason,
                "log_sha256": report["log_sha256"], "elapsed_seconds": report["elapsed_seconds"]}
            resource_report["tool_source_sha256"] = resource_source_hashes
            resource_bytes = (json.dumps(resource_report, indent=2, allow_nan=False) + "\n").encode("utf-8")
            with resource_path.open("xb") as stream:
                stream.write(resource_bytes)
            report["resources"] = {"file": "resources.json", "published": True,
                                   "coverage": resource_report["coverage"],
                                   "required_coverage": resource_report.get("required_coverage", "unknown"),
                                   "bytes": len(resource_bytes),
                                   "sha256": hashlib.sha256(resource_bytes).hexdigest(),
                                   "sample_count": resource_report.get("sample_count", 0),
                                   "measurement_status": resource_report.get("measurement_status", "unavailable"),
                                   "summary": resource_report.get("summary", {})}
            if resource_failure:
                report["resources"]["error"] = resource_failure
        except Exception as error:
            report["resources"] = {"file": None, "published": False, "attempted_file": "resources.json",
                                   "coverage": "unavailable",
                                   "error": f"{type(error).__name__}: {error}"[:1000]}
    if host_state_helper is not None:
        # Finish resource samplers while the helper is still alive. A missing
        # sampler never converts the game result to a failure.
        overhead_path = directory / "host-overhead.json"
        try:
            if helper_sampler is None or runner_sampler is None or host_failure:
                raise RuntimeError(host_overhead_failure or host_failure or "overhead samplers unavailable")
            overhead = {"format": "openrc-host-overhead-v1", "capture_id": capture_id,
                        "helper": helper_sampler.finish(), "runner": runner_sampler.finish(),
                        "error": host_overhead_failure or None}
            raw_overhead = (json.dumps(overhead, indent=2, allow_nan=False) + "\n").encode("utf-8")
            with overhead_path.open("xb") as stream:
                stream.write(raw_overhead)
            overhead_status = {"file": overhead_path.name, "bytes": len(raw_overhead),
                               "sha256": hashlib.sha256(raw_overhead).hexdigest(),
                               "error": host_overhead_failure or None}
        except Exception as error:
            overhead_status = {"file": None, "error": f"{type(error).__name__}: {error}"[:1000]}
        if host is not None:
            try:
                host_status = host.finish()
                if host_failure:
                    host_status["coverage"] = "partial"
                    host_status["error"] = host_failure
            except Exception as error:
                host_status = {"coverage": "partial", "error": f"{type(error).__name__}: {error}"[:1000]}
        else:
            host_status = {"coverage": "unavailable", "error": host_failure or "helper not started"}
        host_status["capture_id"] = capture_id
        host_status["overhead"] = overhead_status
        report["host_state"] = host_status
    report_path.write_text(json.dumps(report, indent=2, ensure_ascii=True) + "\n", encoding="utf-8")
    return report


def main() -> int:
    # Windows terminals may not represent every character; the raw log remains
    # byte-exact even when the terminal needs replacement characters.
    sys.stdout.reconfigure(errors="replace")
    sys.stderr.reconfigure(errors="replace")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out-dir", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--label", default="godot", help="label for the unique run directory and report")
    parser.add_argument("--timeout", type=float, default=60, help="wall-clock deadline in seconds (default: 60)")
    parser.add_argument("--max-log-bytes", type=int, default=8 * 1024 * 1024,
                        help="stop after this many output bytes (default: 8388608)")
    parser.add_argument("--warnings-as-errors", action="store_true", help="also fail on engine WARNING records")
    parser.add_argument("--require-text", action="append", default=[],
                        help="require this literal completion text; repeat for multiple markers")
    parser.add_argument("--resources", action="store_true", help="sample direct-process RAM/CPU/I/O with optional psutil")
    parser.add_argument("--resource-interval", type=float, default=1.0, help="sample interval, 0.1–60 seconds")
    parser.add_argument("--resource-max-samples", type=int, default=2100, help="bounded sample count, 1–10000")
    parser.add_argument("--resource-disk-path", action="append", default=[], type=Path,
                        help="sample volume capacity for this existing directory; repeat up to eight times")
    parser.add_argument("--resource-threads", action="store_true",
                        help="also count threads; this can be expensive on Windows")
    parser.add_argument("--host-state-helper", type=Path,
                        help="opt in to a prebuilt macOS host-state companion; requires --resources")
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    try:
        result = run_checked(command, args.out_dir, timeout=args.timeout,
                             max_log_bytes=args.max_log_bytes, warnings_as_errors=args.warnings_as_errors,
                             required=args.require_text, label=args.label, resources=args.resources,
                             resource_interval=args.resource_interval,
                             resource_max_samples=args.resource_max_samples,
                             resource_disk_paths=args.resource_disk_path,
                             resource_threads=args.resource_threads, host_state_helper=args.host_state_helper)
    except (OSError, ValueError) as error:
        print(f"Godot check configuration/output error: {error}", file=sys.stderr)
        return 2
    # Replay output after completion, preserving stdout consumers and avoiding a
    # slow terminal in the capture loop. Memory and retained output remain bounded.
    with Path(result["log"]).open("r", encoding="utf-8", errors="replace") as stream:
        while block := stream.read(65536):
            sys.stdout.write(block)
    if not result["ok"]:
        print(f"Godot check failed: {result['reason']} (process exit {result['process_exit']}); "
              f"report: {result['report']}", file=sys.stderr)
        if result["detail"]:
            print(result["detail"], file=sys.stderr)
        for item in result["diagnostics"][:3]:
            print(f"  log:{item['line']} {item['kind']}: {item['message']}", file=sys.stderr)
            for context in item["context"]:
                print(context, file=sys.stderr)
        if result["missing_required_text"]:
            print(f"Missing completion text: {result['missing_required_text']}", file=sys.stderr)
    if "resources" in result:
        status = result["resources"]
        location = f"; {Path(result['report']).parent / status['file']}" if status["published"] else "; no usable artifact published"
        print(f"Resource capture: {status['coverage']}; required channels: {status.get('required_coverage', 'unknown')}{location}", file=sys.stderr)
        if "error" in status:
            print(status["error"], file=sys.stderr)
        summary = status.get("summary", {})
        peak_rss = summary.get("peaks", {}).get("rss_bytes")
        available = summary.get("minima", {}).get("virtual_memory_available_bytes")
        if peak_rss is not None:
            print(f"  Peak sampled process RAM: {peak_rss / 1048576:.1f} MiB RSS "
                  f"({status['sample_count']} samples); measurement status: {status['measurement_status']}", file=sys.stderr)
        if available is not None:
            print(f"  Lowest sampled system available RAM: {available / 1048576:.1f} MiB", file=sys.stderr)
        for path, volume in summary.get("volume_free_capacity_minima", {}).items():
            if volume.get("free_bytes") is not None:
                print(f"  Lowest sampled volume free space ({path}): {volume['free_bytes'] / 1073741824:.2f} GiB", file=sys.stderr)
    if "host_state" in result:
        status = result["host_state"]
        print(f"Host-state capture: {status['coverage']}; pressure initially unknown; "
              f"report: {result['report']}", file=sys.stderr)
        if status.get("error"):
            print(status["error"], file=sys.stderr)
    return result["exit_code"]


if __name__ == "__main__":
    sys.exit(main())
