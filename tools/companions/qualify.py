#!/usr/bin/env python3
"""Check companion compatibility and publish only the exact, tested source binding."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.ci import source_guards as guard
from tools.companions import rebind

RECORD = "tools/companions/qualification.json"
CHECKS = {
    "behavior_manifest": ["companion behavior manifest:", "checks, 0 failed"],
    "profiles": ["AFC-02 companion profile validation:", "checks, 0 failed"],
    "shell": ["ok   Home flight receives the saved companion config before startup",
              "ok   Restart rebuilds the companion without reusing its capture directory", "Companions shell: 0 failed"],
    "manager": ["companions manager:", "checks, 0 failed"],
    "restore": ["companion restore lifecycle:", "checks, 0 failed"],
}


def require(ok: bool, reason: str) -> None:
    if not ok:
        raise ValueError(reason)


def plan(root: Path) -> tuple[dict, list[str]]:
    """Always start from tracked qualifications, even if a local binding exists."""
    findings, notes = guard.inspect_afc(root, use_binding=False)
    blocked = [item.path for item in findings if not item.proven
               or item.path not in (*guard.SHELL, guard.SOLVER_PIN)
               or not guard.HEX.fullmatch(item.expected) or not guard.HEX.fullmatch(item.actual)]
    require(not notes and not blocked, "manual AFC review required for " + ", ".join(notes + blocked))
    profile = guard.load_json(root / guard.PROFILE)
    record = guard.load_json(root / RECORD)
    solver = profile["solver"]
    require(isinstance(solver, dict) and solver.get("normalization") == "utf8-lf"
            and isinstance(solver.get("sha256"), str) and guard.HEX.fullmatch(solver["sha256"])
            and solver["sha256"] == record["accepted"]["solver_sha256"]
            and record["profile"] == guard.PROFILE, "inconsistent accepted solver record")
    if not findings:
        return {}, []
    manifest = guard.load_json(root / guard.MANIFEST)
    pins = {"profile_sha256": rebind.sha256_file(root / guard.PROFILE),
            "solver_sha256": solver["sha256"], **{key: manifest["sources"][key] for key in guard.SHELL}}
    for item in findings:
        pins["solver_sha256" if item.path == guard.SOLVER_PIN else item.path] = item.actual
    return pins, [item.path for item in findings]


def shell_contract(text: str) -> list[str]:
    """Extra veto for direct integration edits. Never used to grant admission."""
    lines = []
    method = ""
    for line in text.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if not line[0].isspace():
            method = line if re.match(r"(static )?func ", line) else ""
        if "companion" in method.lower() or "companion" in line.lower():
            lines.extend((method, line))
    return lines


def check_shell(root: Path, record: dict, changed: list[str]) -> None:
    sources = guard.load_json(root / guard.MANIFEST)["sources"]
    for resource in guard.SHELL:
        if resource not in changed:
            continue
        path = guard.safe_resource(resource)

        def read_revision(rev: str) -> str:
            require(bool(re.fullmatch("[0-9a-f]{40}", rev)), f"missing {resource} baseline in Git history")
            raw = subprocess.check_output(["git", "show", f"{rev}:{path}"], cwd=root)
            return raw.decode().replace("\r\n", "\n")

        base = read_revision(record["accepted"]["rev"])
        if hashlib.sha256(base.encode()).hexdigest() != sources[resource]:
            # A reviewed shell change may have landed separately from the solver.
            rev = subprocess.check_output(["git", "log", "-1", "--format=%H", "-S" + sources[resource],
                                           "--", guard.MANIFEST], cwd=root).decode().strip()
            base = read_revision(rev)
            require(hashlib.sha256(base.encode()).hexdigest() == sources[resource],
                    f"{resource} baseline does not reproduce the manifest")
        current = (root / path).read_text(encoding="utf-8")
        require(shell_contract(base) == shell_contract(current),
                f"{resource} changed companion integration. Review and qualify the behavior manifest.")


def check_solver(root: Path, record: dict, pins: dict, godot: str, out: Path) -> None:
    require(record["solver_directories"] == ["app/physics", "app/sim", "app/failures"]
            and record["candidate_aircraft"] == "app/data/aircraft/jensen_ugly_stik_60.json"
            and record["format"] == "openrc-ai-solver-qualification v1", "unexpected solver inventory or aircraft")
    tapes = rebind.qualified_tapes(record)
    identities = record.get("tape_identities", {})
    expected = {name: identities[name]["orfl_sha256"].lower() if name in identities else rebind.sha256_file(tape)
                for name, tape in zip(record["tapes"], tapes)}
    report = out / "replay.json"
    command = [sys.executable, str(root / "tools/companions/rebind.py"), "--godot", godot,
               "--report", str(report), "--jobs", "2" if os.environ.get("GITHUB_ACTIONS") == "true" else "1"]
    # An older solver API can fail to compile against the current app. In
    # that case compare with the complete tracked revision. Never retry a
    # changed flight or a candidate failure as a different comparison.
    sharing = ["--copy-mode", "shared-assets"] if os.name == "posix" else []
    replay = subprocess.run([*command, *sharing], cwd=root, stderr=subprocess.PIPE, text=True)
    if replay.returncode:
        print(replay.stderr, file=sys.stderr)
        if replay.returncode == 2 and "in base failed:" in replay.stderr and "Compilation failed" in replay.stderr:
            print("Retrying incompatible solver API with the accepted app and replay tools", flush=True)
            subprocess.run([*command, "--baseline", "full"], cwd=root, check=True)
        else:
            replay.check_returncode()
    result = json.loads(report.read_bytes(), object_pairs_hook=guard.unique_object)
    rows = result["tapes"]
    require(result["format"] == rebind.RECEIPT_FORMAT and result["candidate_aircraft"] == record["candidate_aircraft"]
            and result["accepted_before"] == record["accepted"] and result["current_solver_sha256"] == pins["solver_sha256"]
            and result["identical"] is True and [row["tape"] for row in rows] == record["tapes"]
            and all(row["identical"] is True and type(row["rows"]) is int and row["rows"] > 0
                    and guard.HEX.fullmatch(row["base_csv_sha256"])
                    and row["base_csv_sha256"] == row["head_csv_sha256"]
                    and row["orfl_sha256"] == expected[row["tape"]]
                    for row in rows), "missing, mismatched or changed paired replay evidence")


def checked(root: Path, project: Path, godot: str, out: Path, test: str, *, refusal=False) -> None:
    markers = CHECKS[test]
    env = dict(os.environ, OPENRC_TELEMETRY_DISABLE="1", OPENRC_CLUB_PITS_SEED="1",
               OPENRC_BEHAVIOR_EXPECT_REFUSAL="1" if refusal else "0",
               XDG_DATA_HOME=str(out / "data"), XDG_CONFIG_HOME=str(out / "config"), XDG_CACHE_HOME=str(out / "cache"))
    label = "refusal" if refusal else test
    command = [sys.executable, str(root / "tools/godot/run_checked.py"), "--timeout", "240",
               "--out-dir", str(out), "--label", label]
    for marker in markers:
        command.extend(["--require-text", marker])
    command.extend(["--", godot, "--headless", "--audio-driver", "Dummy", "--path", str(project / "app"),
                    "--script", f"res://tests/test_companions_{test}.gd"])
    subprocess.run(command, env=env, check=True, cwd=root)


def check_candidate(root: Path, pins: dict, godot: str, out: Path) -> None:
    # Never expose provisional pins to the running editor or an export. The
    # checked scripts only read assets and imports. Share those large folders
    # on Unix and copy the rest, including both mutable shell scripts.
    with tempfile.TemporaryDirectory(dir=out) as scratch:
        project = Path(scratch)
        rebind.copy_check_app(root / "app", project / "app")
        # Aircraft admission checks authored geometry outside res:// in the editor.
        if os.name == "posix":
            (project / "assets").symlink_to(root / "assets", target_is_directory=True)
        else:
            shutil.copytree(root / "assets/aircraft", project / "assets/aircraft")
        (project / guard.BINDING).write_bytes(encode(pins))
        for test in CHECKS:
            checked(root, project, godot, out, test)
        with (project / "app/main.gd").open("a", encoding="utf-8") as stream:
            stream.write("\n# AFC negative control\n")
        checked(root, project, godot, out, "behavior_manifest", refusal=True)


def encode(pins: dict) -> bytes:
    return (json.dumps(pins, sort_keys=True, separators=(",", ":")) + "\n").encode()


def publish(root: Path, pins: dict) -> None:
    path = root / guard.BINDING
    require(not path.is_symlink(), "refusing linked companion binding")
    if not pins:
        path.unlink(missing_ok=True)
        return
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(encode(pins))
    try:
        os.replace(tmp.name, path)
    finally:
        Path(tmp.name).unlink(missing_ok=True)


def qualify(root: Path, pins: dict, changed: list[str], godot: str, out: Path) -> None:
    record = guard.load_json(root / RECORD)
    check_shell(root, record, changed)
    rebind.validate_engine(godot, root / guard.PROFILE)
    if guard.SOLVER_PIN in changed:
        check_solver(root, record, pins, godot, out)
    check_candidate(root, pins, godot, out)
    require(plan(root) == (pins, changed) and guard.load_json(root / RECORD) == record,
            "qualification inputs changed during checks")
    publish(root, pins)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--plan", action="store_true", help="report required checks without launching Godot")
    mode.add_argument("--receive", action="store_true", help="verify and install this run's scope output")
    parser.add_argument("--godot")
    parser.add_argument("--output", type=Path, help="new directory for logs and evidence")
    args = parser.parse_args()
    os.environ["OPENRC_TELEMETRY_DISABLE"] = "1"
    try:
        pins, changed = plan(ROOT)
        print("AFC-02 changes:", ", ".join(changed) or "none", flush=True)
        if args.receive:
            expected = encode(pins).decode().strip() if pins else "current"
            require(os.environ.get("OPENRC_COMPANION_BINDING") == expected,
                    "missing or mismatched companion qualification from CI selection")
            publish(ROOT, pins)
            return 0
        if args.plan:
            if pins:
                check_shell(ROOT, guard.load_json(ROOT / RECORD), changed)
        elif pins:
            require((ROOT / "app/.godot/imported").is_dir(), "import the app with the pinned engine first")
            parent = ROOT / "tmp"
            parent.mkdir(exist_ok=True)
            if args.output:
                out = args.output.resolve()
                require(not out.is_relative_to(ROOT / "app"), "evidence must be outside the Godot project")
                out.mkdir(parents=True)
            else:
                out = Path(tempfile.mkdtemp(prefix="afc-check-", dir=parent))
            print(f"AFC-02 evidence in {out}", flush=True)
            qualify(ROOT, pins, changed, args.godot or rebind.default_godot(), out)
            (out / "source-binding.json").write_bytes(encode(pins))
            print("AFC-02 verified admission, shell, synchronized flight, restore and source mutation refusal")
        else:
            publish(ROOT, {})
        if pins and not args.plan and os.environ.get("GITHUB_STEP_SUMMARY"):
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
                print("### AI companion compatibility", file=summary)
                print("Verified " + ", ".join(f"`{item}`" for item in changed) + ".", file=summary)
                if guard.SOLVER_PIN in changed:
                    print("All retained flight CSVs matched byte for byte.", file=summary)
                print("Admission, launch, restart, synchronized flight, restore and mutation refusal passed.", file=summary)
        if os.environ.get("GITHUB_OUTPUT"):
            with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as output:
                if args.plan:
                    print(f"needed={str(bool(pins)).lower()}", file=output)
                else:
                    print("binding=" + (encode(pins).decode().strip() if pins else "current"), file=output)
        return 0
    except (OSError, ValueError, KeyError, TypeError, rebind.SetupError, subprocess.SubprocessError) as exc:
        print(f"Companion qualification refused: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
