"""Run a bounded, serial, fresh-process statistics data-path discriminator."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import sys
import time


SOURCE = "6461011b7dee6e0f3fa19c01600baea4a7f312db"
HERE = Path(__file__).resolve().parent


def command(arguments):
    subprocess.run([str(x) for x in arguments], check=True)


def read_if(path):
    try:
        return Path(path).read_text().strip()
    except OSError:
        return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--engine", type=Path, required=True)
    args = parser.parse_args()
    repo, out, engine = args.repo.resolve(), args.out.resolve(), args.engine.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if (out / "schedule.json").exists():
        raise RuntimeError("refusing to overwrite an existing campaign")
    checked = repo / "tools/godot/run_checked.py"
    fixture = out / "fixture"
    version = subprocess.check_output([str(engine), "--version"], text=True).strip()
    if not version.startswith("4.8.beta2.") or "cafc17a19" not in version:
        raise RuntimeError(f"unexpected engine identity: {version}")
    host = {
        "source_commit": SOURCE,
        "experiment_commit": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=repo, text=True).strip(),
        "engine_version": version,
        "engine_sha256": hashlib.sha256(engine.read_bytes()).hexdigest(),
        "platform": platform.platform(),
        "machine": platform.machine(),
        "python_version": platform.python_version(),
        "cpu_affinity": sorted(os.sched_getaffinity(0)),
        "logical_cpu_count": os.cpu_count(),
        "cpu_model": next((line.split(":", 1)[1].strip() for line in (read_if("/proc/cpuinfo") or "").splitlines() if line.startswith("model name")), None),
        "mem_total": next((line for line in (read_if("/proc/meminfo") or "").splitlines() if line.startswith("MemTotal:")), None),
        "cgroup_membership": read_if("/proc/self/cgroup"),
        "cgroup_root_cpu_max": read_if("/sys/fs/cgroup/cpu.max"),
        "cgroup_root_cpuset_cpus_effective": read_if("/sys/fs/cgroup/cpuset.cpus.effective"),
        "cgroup_scope": "observed namespace root only; nested/ancestor limits not inferred",
        "display": "headless; no frame, focus, GPU, audio, physical input or full application claim",
        "worker_experiment": False,
    }
    expected_engine = "34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564"
    if host["engine_sha256"] != expected_engine:
        raise RuntimeError("pinned Linux editor hash mismatch")
    (out / "host.json").write_text(json.dumps(host, indent=2) + "\n")
    command([sys.executable, HERE / "statistics/prepare.py", "--upstream", repo, "--out", fixture])
    command([sys.executable, checked, "--timeout", "120", "--out-dir", out / "checks", "--label", "statistics-import", "--",
             engine, "--headless", "--path", fixture, "--audio-driver", "Dummy", "--import"])
    schedule = []
    orders = [("A1", "B", "A2"), ("B", "A2", "A1"), ("A2", "A1", "B")]
    for block, order in enumerate(orders, 1):
        sizes = [0, 100, 1000, 10000]
        sizes = sizes[block-1:] + sizes[:block-1]
        for size in sizes:
            for role in order:
                schedule.append({"block": block, "size": size, "variant": role,
                                 "seed": 731, "samples": 1, "warmups": 0,
                                 "id": f"b{block}-n{size}-{role}"})
    (out / "schedule.json").write_text(json.dumps(schedule, indent=2) + "\n")
    started = time.monotonic()
    for item in schedule:
        name = item["id"]
        print(f"Starting {name}", flush=True)
        command([sys.executable, HERE / "run_one.py", "--out", out / (name + ".process.json"), "--",
                 sys.executable, checked, "--timeout", "180", "--out-dir", out / "checks", "--label", name,
                 "--require-text", "STATISTICS_LATENCY_COMPONENT_OK", "--",
                 engine, "--headless", "--path", fixture, "--audio-driver", "Dummy", "--script", "res://harness.gd", "--",
                 f"--out={out / (name + '.json')}", f"--variant={item['variant']}", f"--size={item['size']}",
                 f"--seed={item['seed']}", "--samples=1", "--warmups=0"])
    (out / "complete.json").write_text(json.dumps({"ok": True, "processes": len(schedule),
        "campaign_elapsed_seconds": time.monotonic() - started,
        "scope": "three independent paired blocks per size; descriptive component medians, no tail/physical performance qualification"}, indent=2) + "\n")
    print("STATISTICS_LATENCY_CAMPAIGN_OK", flush=True)


if __name__ == "__main__":
    main()
