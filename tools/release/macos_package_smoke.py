#!/usr/bin/env python3
"""Run the shipped Mac release's headless Stik and Club checks on the same-run ZIP.

The Club check opens the installed lobby and returns to Home. Live networking,
rendering, physical controllers and Gatekeeper require separate tests.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import math
import os
from pathlib import Path
import platform
import stat
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.godot.run_checked import run_checked  # noqa: E402
from tools.release import macos_reference_receipt as receipt, manifest  # noqa: E402
from tools.testqueue.common import enabled as queue_enabled  # noqa: E402

AIRCRAFT = "jensen-das-ugly-stik-60"
TICKS = 12


def require(value, message):
    if not value:
        raise ValueError(message)


def validate_distribution(directory: Path, commit: str, run_id: str, repository: str):
    """Bind the Mac ZIP and its receipt to the same-run release manifest and sums."""
    data = manifest.read_json(directory / manifest.MANIFEST)
    manifest.validate_metadata(data)
    require(data["format"] in (manifest.FORMAT, manifest.SETUP_FORMAT), "Mac smoke needs a Mac receipt")
    source, ci = data["source"], data["build"]["ci"]
    require(not source["dirty"] and source["commit"] == commit and ci["GITHUB_SHA"] == commit,
            "manifest source is dirty or identifies another commit")
    require(ci["GITHUB_RUN_ID"] == run_id and ci["GITHUB_REPOSITORY"] == repository,
            "manifest identifies another Actions run or repository")
    row = data["artifacts"][2]
    archive = directory / row["filename"]
    require(manifest.file_info(archive) == {key: row[key] for key in ("sha256", "bytes")},
            "Mac ZIP differs from the release manifest")
    records = manifest.checksum_records(directory, data)
    expected_sums = "".join(f'{entry["sha256"]}  {entry["filename"]}\n' for entry in records).encode("ascii")
    sums = directory / manifest.CHECKSUMS
    require(sums.is_file() and not sums.is_symlink(), "missing regular SHA256SUMS")
    with sums.open("rb") as stream:
        actual_sums = stream.read(len(expected_sums) + 1)
    require(actual_sums == expected_sums, "release checksum inventory differs from the manifest")
    identity = receipt.verify_zip(archive, source=source)
    require(all(identity[key] == value for key, value in data["macos_reference"].items()),
            "Mac ZIP receipt differs from the release manifest")
    return archive, row, identity


def extract_verified(archive: Path, destination: Path, zip_identity: dict):
    """Extract a previously inspected regular-file-only ZIP, then revalidate all bundle bytes."""
    destination.mkdir()
    with zipfile.ZipFile(archive) as bundle:
        # Also defend extraction itself if the archive changes after inspection.
        # Only fresh regular files/directories with relative names are allowed.
        names, total = set(), 0
        for member in bundle.infolist():
            require(member.orig_filename == member.filename, "invalid extraction member name")
            name = member.filename[:-1] if member.is_dir() else member.filename
            kind = stat.S_IFMT(member.external_attr >> 16)
            require(receipt._relative(name) and name not in names,
                    "unsafe or duplicate extraction member")
            require(kind in ((0, stat.S_IFDIR) if member.is_dir() else (0, stat.S_IFREG)),
                    "link or special extraction member")
            require(not member.flag_bits & 1 and member.compress_type in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED)
                    and member.file_size <= receipt.MAX_MEMBER and not (member.is_dir() and member.file_size),
                    "unsafe or oversized extraction member")
            total += member.file_size
            require(total <= receipt.MAX_EXPANDED and len(names) < receipt.MAX_FILES,
                    "extraction inventory exceeds limits")
            names.add(name)
        bundle.extractall(destination)
        for member in bundle.infolist():
            if not member.is_dir():
                (destination / member.filename).chmod(((member.external_attr >> 16) & 0o777) or 0o644)
    apps = list(destination.glob("*.app"))
    require(len(apps) == 1, "expected exactly one extracted app bundle")
    executables = list((apps[0] / "Contents/MacOS").iterdir())
    require(len(executables) == 1 and executables[0].is_file(), "expected one extracted executable")
    executable = executables[0]
    identity = receipt.verify(executable, "arm64")
    for field in ("kind", "receipt_sha256", "executable_sha256", "pack_sha256", "probe_sha256",
                  "source_commit", "source_tree", "source_worktree_sha256", "source_receipt_sha256"):
        require(identity[field] == zip_identity[field], f"extracted bundle differs from ZIP: {field}")
    expected_arm = hashlib.sha256((identity["receipt_sha256"] + "\narm64").encode("utf-8")).hexdigest()
    require(identity["sha256"] == expected_arm, "extracted arm64 identity mismatch")
    club = destination / receipt.CLUB
    if "club_sha256" in zip_identity:
        require(receipt._club_identity(receipt.club_files(club)) ==
                (identity["source_commit"], zip_identity["club_sha256"]), "extracted Club differs from ZIP")
    else:
        require(not club.exists(), "unexpected Club directory after extraction")
    return executable, identity


def parse_backend(log: str) -> dict:
    prefix = "physics backend: "
    lines = [line[len(prefix):] for line in log.splitlines() if line.startswith(prefix)]
    require(len(lines) == 1, "flight must report exactly one backend")
    status = json.loads(lines[0], object_pairs_hook=manifest.unique_object)
    require(isinstance(status, dict) and status.get("requested") == "native"
            and isinstance(status.get("identity"), dict)
            and status["identity"].get("backend") == "gdscript_reference"
            and isinstance(status.get("reason"), str), "unexpected default Mac flight backend")
    return status


def validate_trace(path: Path):
    require(path.is_file() and not path.is_symlink(), "flight trace missing")
    metadata, rows = {}, []
    with path.open(encoding="utf-8", newline="") as stream:
        for line in stream:
            if line.startswith("# "):
                key, separator, value = line[2:].rstrip("\n\r").partition(": ")
                if separator:
                    require(key not in metadata, f"duplicate trace metadata: {key}")
                    metadata[key] = value
            elif line.strip():
                rows.append(line)
    table = list(csv.reader(rows))
    require(metadata.get("aircraft", "").startswith(AIRCRAFT + " ("), "trace is not the Ugly Stik")
    require(metadata.get("aircraft_input_format") == "openrc-aircraft v2", "trace lacks v2 aircraft data")
    require(bool(manifest.HEX.fullmatch(metadata.get("aircraft_input_sha256", ""))), "trace lacks aircraft identity")
    require(len(table) == TICKS + 2 and len(table[0]) > 2
            and table[0][:2] == ["tick", "t_s"], "flight trace is incomplete")
    for tick, row in enumerate(table[1:]):
        require(len(row) == len(table[0]), "trace row has incorrect width")
        try:
            values = [float(value) for value in row]
        except ValueError as error:
            raise ValueError("trace row contains nonnumeric data") from error
        require(all(math.isfinite(value) for value in values) and values[0] == tick
                and math.isclose(values[1], tick / 240.0, rel_tol=0, abs_tol=5.1e-10),
                "trace ticks or values are invalid")
    return {"aircraft_sha256": metadata["aircraft_input_sha256"], "ticks": TICKS}


def validate_probe(data: dict, identity: dict):
    require(isinstance(data, dict) and data.get("format") == "openrc-session-cost v2"
            and data.get("complete") is True and data.get("failure") == ""
            and data.get("template_release") is True and data.get("aircraft_id") == AIRCRAFT
            and data.get("case_id") == "runway", "package diagnostic did not complete the Stik runway case")
    require(data.get("requested") == {"warmup_ticks": 0, "sample_ticks": TICKS}
            and data.get("completed") == data["requested"] and data.get("final_tick") == TICKS,
            "package diagnostic did not complete all requested ticks")
    backend = data.get("backend")
    require(isinstance(backend, dict) and backend.get("requested") == "gdscript_reference"
            and isinstance(backend.get("actual"), dict)
            and backend["actual"].get("backend") == "gdscript_reference", "package diagnostic backend differs")
    require(data.get("solver_identity_kind") == identity["kind"]
            and data.get("solver_sha256") == identity["sha256"]
            and data.get("probe_sha256") == identity["probe_sha256"], "diagnostic bundle identity differs")
    machine = data.get("machine")
    require(isinstance(machine, dict) and machine.get("os") == "macOS" and machine.get("architecture") == "arm64",
            "diagnostic did not execute on macOS arm64")
    return backend


def checked(command, checks, label, required=()):
    result = run_checked(command, checks, timeout=300, label=label, required=list(required))
    require(result.get("ok") is True and result.get("complete") is True,
            f"{label} failed: {result.get('reason')}; see {result.get('log')}")
    return Path(result["log"]).read_text(encoding="utf-8", errors="replace")


def verify_club_signatures(folder: Path):
    # The application's deep signature check cannot cover its sibling libraries.
    for name in receipt.CLUB_LIBRARIES:
        receipt._codesign("--verify", "--strict", str(folder / receipt.CLUB / name))


def check_club(executable: Path, checks: Path):
    verify_club_signatures(executable.parents[3])
    os.environ["OPENRC_CLUB_PACKAGE_CHECK"] = "installed"
    try:
        checked([str(executable), "--headless", "--audio-driver", "Dummy"], checks, "club-home",
                ["MP-PUB package installed=true home_return=true"])
    finally:
        del os.environ["OPENRC_CLUB_PACKAGE_CHECK"]


def run(directory: Path, out: Path, commit: str, run_id: str, repository: str):
    require(sys.platform == "darwin" and platform.machine() == "arm64", "macOS arm64 host required")
    # Do not erase a configured authority or its inherited handle. This private
    # hosted-runner route is not a shared-host queue workload.
    require(not queue_enabled() and not os.environ.get("OPENRC_TESTPOOL_CONFIG"),
            "shared or pool-enrolled hosts require their managed launch route")
    archive, row, zip_identity = validate_distribution(directory, commit, run_id, repository)
    executable, identity = extract_verified(archive, out / "extracted", zip_identity)
    evidence = out / "evidence"
    profile = out / "private-home"
    profile.mkdir()
    # Technical routes ignore player settings; isolate their incidental user files.
    for key in list(os.environ):
        if key.startswith("OPENRC_"):
            del os.environ[key]
    os.environ["HOME"] = str(profile)
    os.environ["OPENRC_TELEMETRY_DISABLE"] = "1"
    require("club_sha256" in zip_identity, "expected experimental Club in the Mac release")
    check_club(executable, evidence / "checks")
    trace = evidence / "flight.csv"
    command = [str(executable), "--headless", "--audio-driver", "Dummy", "--", "--quick-flight",
               f"--aircraft={AIRCRAFT}", "--weather=calm", "--t=0.05", f"--trace={trace}"]
    log = checked(command, evidence / "checks", "default-stik-flight")
    backend = parse_backend(log)
    flight = validate_trace(trace)
    probe = evidence / "session.json"
    command = [str(executable), "--headless", "--audio-driver", "Dummy", "--", "--quick-flight",
               "--native-qualification=session", "--physics-backend=gdscript_reference",
               f"--output={probe}", f"--aircraft={AIRCRAFT}", "--case=runway", "--warmup-ticks=0",
               f"--sample-ticks={TICKS}"]
    checked(command, evidence / "checks", "reference-package-diagnostic",
            ["NATIVE_QUALIFICATION preloaded=false", "NATIVE_QUALIFICATION mode=session verdict=pass"])
    diagnostic = validate_probe(manifest.read_json(probe), identity)
    require(receipt.verify(executable, "arm64") == identity, "extracted bundle changed during checks")
    require(manifest.file_info(archive) == {key: row[key] for key in ("sha256", "bytes")},
            "source ZIP changed during checks")
    result = {"format": "openrc-macos-package-smoke-v1", "result": "pass", "source_commit": commit,
              "run_id": run_id, "repository": repository, "zip": row, "bundle_identity": identity,
              "flight": flight, "default_backend": backend, "diagnostic_backend": diagnostic,
              "scope": "headless technical Stik trace, packaged session diagnostic and Club lobby round trip",
              "club_sha256": zip_identity["club_sha256"],
              "not_covered": ["live multiplayer", "player settings", "pause and resume", "rendering", "radio",
                              "Gatekeeper and notarization", "target-hardware acceptance"]}
    manifest.write_new(evidence / "summary.json", manifest.json_text(result))
    print(json.dumps(result, indent=2, sort_keys=True))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--distribution", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path, help="new private output directory")
    parser.add_argument("--expected-commit", required=True)
    parser.add_argument("--expected-run-id", required=True)
    parser.add_argument("--expected-repository", required=True)
    args = parser.parse_args()
    out = args.out.absolute()
    created = False
    try:
        out.mkdir(parents=True, exist_ok=False)
        created = True
        (out / "evidence").mkdir()
        run(args.distribution.absolute(), out, args.expected_commit, args.expected_run_id, args.expected_repository)
    except (OSError, ValueError, KeyError, TypeError, zipfile.BadZipFile) as error:
        if created and (out / "evidence").is_dir():
            manifest.write_new(out / "evidence/failure.json", manifest.json_text({"result": "fail", "error": str(error)}))
        parser.exit(1, f"Mac package smoke failed: {error}\n")


if __name__ == "__main__":
    main()
