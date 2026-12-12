"""ONE-0 source inventory. Read an immutable Git tree. No Godot or worktree inputs."""
from __future__ import annotations

import argparse
from collections import Counter
import json
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
CATALOG = "app/app_state/aircraft_catalog.gd"
ROSTER = "app/app_state/vehicle_roster.gd"
SESSIONS = ("app/sim/flight_session.gd", "app/sim/helicopter_flight_session.gd",
            "app/sim/airship/session.gd", "app/sim/multirotor/session.gd",
            "app/sim/ground_vehicle/session.gd")
ACTIVITIES = ("app/main.gd", "app/helicopter_main.gd", "app/vehicles/airship/airship_scene.gd",
              "app/vehicles/multirotor/multirotor_scene.gd", "app/vehicles/ground/ground_scene.gd")
EXCLUDED = ("app/tests/", "app/data/", "app/tools/")
# Skip comments and multiline strings. Match exact, unescaped one-line values.
TOKENS = re.compile(r'''\#[^\n]*|"{3}.*?"{3}|'{3}.*?'{3}|"((?:\\.|[^"\\\n])*)"|'((?:\\.|[^'\\\n])*)' ''',
                    re.S | re.X)
PACKET = re.compile(r'PackedFloat64Array\(\[d\.elevator, d\.aileron_right, d\.aileron_left, '
                    r'd\.rudder, d\.get\("flap", 0\.0\)\]\)')


def git(*args: str, data: bytes | None = None) -> bytes:
    return subprocess.run(["git", *args], cwd=ROOT, input=data, check=True, stdout=subprocess.PIPE).stdout


def script_blobs(rev: str, excluded: tuple[str, ...] = EXCLUDED) -> tuple[str, dict[str, bytes]]:
    """Read Git bytes once, preserving source identity for consumers that hash raw data."""
    commit = git("rev-parse", "--verify", "--end-of-options", rev + "^{commit}").decode().strip()
    entries = git("ls-tree", "-rz", commit, "--", "app").split(b"\0")
    files = {}
    for item in entries:
        if item.endswith(b".gd"):
            meta, name = item.split(b"\t", 1)
            path = name.decode()
            if not path.startswith(excluded):
                files[path] = meta.split()[2]
    batch = git("cat-file", "--batch", data=b"".join(oid + b"\n" for oid in files.values()))
    start, source = 0, {}
    for path, oid in files.items():
        end = batch.index(b"\n", start)
        header = batch[start:end].split()
        if len(header) != 3 or header[:2] != [oid, b"blob"]:
            raise ValueError(f"Cannot read {path} at {commit}")
        start = end + 1 + int(header[2])
        source[path] = batch[end + 1:start]
        if batch[start:start + 1] != b"\n":
            raise ValueError(f"Short Git read at {path}")
        start += 1
    return commit, source


def scripts(rev: str) -> tuple[str, dict[str, str]]:
    commit, blobs = script_blobs(rev)
    return commit, {p: raw.decode("utf-8-sig") for p, raw in blobs.items()}


def declarations(source: str, block: str) -> list[str]:
    body = re.search(r"(?ms)^const " + block + r"\s*:=\s*\[(.*?)^\]", source)
    if not body:
        raise ValueError(f"Update the inventory for the new {block} syntax")
    ids = re.findall(r'(?m)^\s*id\s*=\s*"([^"]+)"', body[1])
    if not ids or len(ids) != len(re.findall(r"(?m)^\s*\{\s*$", body[1])):
        raise ValueError(f"Check every {block} declaration before counting")
    return ids


def occurrences(source: str, ids: set[str]) -> list[tuple[int, str]]:
    hits = []
    for match in TOKENS.finditer(source):
        value = match[1] or match[2]
        if value in ids:
            hits.append((source.count("\n", 0, match.start()) + 1, value))
    return hits


def inventory(rev: str) -> dict:
    commit, files = scripts(rev)
    ids = declarations(files[CATALOG], "ENTRIES") + declarations(files[ROSTER], "ACTIVITIES")
    if len(ids) != len(set(ids)):
        raise ValueError("Repeated current ID")
    matches = {p: rows for p, source in files.items() if (rows := occurrences(source, set(ids)))}
    sites = {p: matches[p] for p in sorted(matches) if p not in (CATALOG, ROSTER)}
    packet_sites = {p: [i for i, line in enumerate(s.splitlines(), 1) if PACKET.search(line)]
                    for p, s in files.items() if p.startswith("app/sim/") and PACKET.search(s)}
    return dict(commit=commit, excluded=EXCLUDED, scripts=len(files), ids=ids,
                session_lines={p: len(files[p].splitlines()) for p in SESSIONS},
                activity_lines={p: len(files[p].splitlines()) for p in ACTIVITIES},
                literal_files_including_registries=len(matches), other_literal_files=len(sites),
                other_literals=sum(map(len, sites.values())),
                by_id=dict(sorted(Counter(v for rows in sites.values() for _, v in rows).items())),
                deflection_encodings=packet_sites, outside_registries=sites)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("revision", nargs="?", default="HEAD")
    parser.add_argument("--summary", action="store_true", help="omit per-file ID hits")
    args = parser.parse_args()
    result = inventory(args.revision)
    if args.summary:
        del result["outside_registries"]
    print(json.dumps(result, indent=2))
