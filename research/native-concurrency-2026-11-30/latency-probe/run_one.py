"""Measure one checked component process, including descendants, without timing its startup as query work."""
import argparse
import json
from pathlib import Path
import resource
import subprocess
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        parser.error("command is required")
    start = time.monotonic_ns()
    result = subprocess.run(command, check=False)
    elapsed = (time.monotonic_ns() - start) / 1e9
    usage = resource.getrusage(resource.RUSAGE_CHILDREN)
    receipt = {
        "command": command,
        "exit_code": result.returncode,
        "elapsed_seconds": elapsed,
        "user_cpu_seconds": usage.ru_utime,
        "system_cpu_seconds": usage.ru_stime,
        "max_rss_kib": usage.ru_maxrss,
        "voluntary_context_switches": usage.ru_nvcsw,
        "involuntary_context_switches": usage.ru_nivcsw,
        "scope": "Linux RUSAGE_CHILDREN: checked runner and descendants, including fixture generation and correctness checks; not query-only memory or CPU",
    }
    args.out.write_text(json.dumps(receipt, indent=2) + "\n")
    raise SystemExit(result.returncode)


if __name__ == "__main__":
    main()
