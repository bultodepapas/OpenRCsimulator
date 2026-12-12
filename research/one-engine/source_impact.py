"""ONE source impact review. Static evidence only, never a production admission decision."""
from __future__ import annotations

import argparse
import ast
from collections import deque
import hashlib
import json
import re

from inventory import SESSIONS, TOKENS, git, script_blobs

LOG = "app/sim/flight_log.gd"
COMPANION = "app/ai/companions/profile_loader.gd"
COURSE = "app/physics/ground_vehicle/airfield_course.gd"
NATIVE_BUILD = "research/native-kernel/build.py"
DEFAULT = (
    "app/physics/generalized_coordinates.gd", "app/physics/control_actuators.gd",
    "app/physics/ground_terrain.gd", "app/physics/integrator.gd",
    "app/physics/ground_vehicle/vehicle_dynamics.gd", "app/sim/ground_vehicle/session.gd",
    "app/input/commands.gd", "app/scenery/collision_world.gd",
)
FAMILIES = ("airplane", "helicopter", "airship", "quad", "truck")
GLOW = ("app/physics/glow/two_stroke.gd", "app/physics/glow/four_stroke.gd")
AUDIT_PAIRS = (
    (SESSIONS[2], SESSIONS[3], ("_install_lake", "_clearance")),
    (*GLOW, ("_read_number", "_read_table", "_sample", "_finite_outputs", "_empty_result")),
    ("app/sim/airship/flight_log.gd", "app/sim/multirotor/flight_log.gd", ("_write_packet",)),
)


def preloads(source: str) -> list[str]:
    """Literal res:// script preloads only. Ignore comments, string contents and dynamic loads."""
    if "\x00" in source:
        raise ValueError("unexpected NUL in script")
    literals = []

    def mask(token: re.Match) -> str:
        if token[0].startswith("#"):
            return " "
        literals.append(token[1] or token[2] or "")
        return f"\x00{len(literals) - 1}\x00"

    masked = TOKENS.sub(mask, source)
    result = set()
    for index in re.findall(r"\bpreload\s*\(\s*\x00([0-9]+)\x00\s*\)", masked):
        value = literals[int(index)]
        if value.startswith("res://") and value.endswith(".gd"):
            result.add("app/" + value[6:])
    return sorted(result)


def routes(graph: dict[str, list[str]], root: str) -> dict[str, list[str]]:
    """One shortest literal import chain per reachable file. Cycles are harmless."""
    paths = {root: [root]}
    queue = deque([root])
    while queue:
        current = queue.popleft()
        for target in sorted(graph.get(current, ())):
            if target not in paths:
                paths[target] = paths[current] + [target]
                queue.append(target)
    return paths


def proposed_imports(graph: dict[str, list[str]]) -> dict[str, list[str]]:
    """Model exactly two changes in memory. Count one new leaf, no free deletions."""
    result = {p: list(edges) for p, edges in graph.items()}
    env = "app/sim/environment.gd"
    ground = "app/physics/ground_surfaces.gd"
    aircraft = "app/physics/aircraft_data.gd"
    courses = [COURSE, "app/physics/ground_vehicle/course.gd"]
    # Move the road factory to the truck owner, which already imports both course providers.
    if any(p not in result[env] or p not in result[SESSIONS[4]] for p in courses):
        raise ValueError("review changed road ownership before modeling the cut")
    result[env] = [p for p in result[env] if p not in courses]
    # A pure quantity reader with no other script dependencies, shared by both loaders.
    result[ground].remove(aircraft)
    leaf = "<proposed quantity reader>"
    result[ground].append(leaf)
    result[aircraft].append(leaf)
    result[leaf] = []
    return result


def function(source: str, name: str) -> str:
    """Pinned top-level declarations. Preserve signatures, indentation and internal comments."""
    matches = list(re.finditer(r"(?m)^(?:static +)?func +" + re.escape(name) + r"\(", source))
    if len(matches) != 1:
        raise ValueError(f"review expected function {name}")
    text = source[matches[0].start():]
    return re.split(r"\n(?=[^\s])", text, maxsplit=1)[0].rstrip("\r\n")


def manifest_values(source: str, pattern: str) -> tuple[str, ...]:
    groups = re.findall(pattern, source, re.S)
    if len(groups) != 1:
        raise ValueError("review source list syntax")
    paths = ast.literal_eval(groups[0])
    if not isinstance(paths, list) or not paths or len(paths) != len(set(paths)):
        raise ValueError("empty or repeated entry in source list")
    if not all(isinstance(p, str) and p.startswith("res://") for p in paths):
        raise ValueError("expected literal resource paths")
    return tuple("app/" + p[6:] for p in paths)


def digest(blobs: dict[str, bytes], paths: set[str], normalize: bool) -> str:
    """Model sorted res:// path + bytes hashing on a Git checkout, independent of the host."""
    if normalize and not paths:
        raise ValueError("empty companion source list")
    h = hashlib.sha256()
    for p in sorted(paths):
        raw = blobs[p]
        if normalize:
            if not raw or raw.decode("utf-8-sig").encode() != raw:
                raise ValueError(f"empty or non-round-tripping UTF-8 source: {p}")
            raw = raw.replace(b"\r\n", b"\n").replace(b"\r", b"\n")
        h.update(("res://" + p.removeprefix("app/")).encode())
        h.update(raw)
    return h.hexdigest()


def mirrored(build: str) -> set[str]:
    found = [ast.literal_eval(node.value) for node in ast.parse(build).body
             if isinstance(node, ast.Assign)
             and any(isinstance(n, ast.Name) and n.id == "REFERENCE_SOURCES" for n in node.targets)]
    if len(found) != 1 or not isinstance(found[0], list) or not all(isinstance(s, str) for s in found[0]):
        raise ValueError("review native reference manifest")
    return set(found[0])


def audit(revision: str, requested: list[str], graph_only: bool = False) -> dict:
    commit, blobs = script_blobs(revision, ("app/tools/", "app/tests/"))
    source = {p: raw.decode("utf-8-sig") for p, raw in blobs.items()}
    if absent := sorted(set(SESSIONS).difference(source)):
        raise ValueError(f"missing session roots: {absent}")
    if unknown := sorted(set(requested).difference(source)):
        raise ValueError(f"unknown or excluded scripts: {unknown}")
    graph = {p: preloads(s) for p, s in source.items()}
    paths = {name: routes(graph, root) for name, root in zip(FAMILIES, SESSIONS, strict=True)}
    missing = sorted({node for family in paths.values() for node in family if node not in source})
    # Still useful after the original declarations and their duplicates have been retired.
    if graph_only:
        return dict(commit=commit, unresolved_from_sessions=missing,
                    reachable={name: sorted(family) for name, family in paths.items()},
                    chains={p: {name: family[p] for name, family in paths.items() if p in family}
                            for p in requested})
    revised = proposed_imports(graph)
    experiment = {}
    for family, root in zip(FAMILIES, SESSIONS, strict=True):
        old, new = set(paths[family]), set(routes(revised, root))
        experiment[family] = dict(before=len(old), modeled=len(new), removed=sorted(old - new),
                                  added=sorted(new - old))

    log = function(source[LOG], "_solver_identity_uncached")
    raw_dirs = manifest_values(log, r"for directory in (\[.*?\]):")
    extra = manifest_values(log, r"for source in (\[.*?\]):")
    normalized_dirs = manifest_values(source[COMPANION], r"const SOLVER_SOURCE_DIRECTORIES := (\[.*?\])")
    producer = manifest_values(function(source[COURSE], "_script_artifacts"), r"for path in (\[.*?\]):")
    checker = manifest_values(function(source[COURSE], "_script_artifacts_are_valid"), r"for path in (\[.*?\]):")
    if producer != checker:
        raise ValueError("review divergent airfield artifact lists")
    native = mirrored(git("show", f"{commit}:{NATIVE_BUILD}").decode())
    groups = {
        "flight_log_source": {p for p in blobs if p.startswith(tuple(d + "/" for d in raw_dirs))} | set(extra),
        "companion_normalized": {p for p in blobs if p.startswith(tuple(d + "/" for d in normalized_dirs))},
    }
    baseline = {k: digest(blobs, files, k == "companion_normalized") for k, files in groups.items()}
    checks = {}
    for path in requested:
        # A comment changes source identity without changing an executable statement.
        changed = {**blobs, path: blobs[path] + b"\n# ONE in-memory identity witness\n"}
        checks[path] = {
            "preload_chains": {name: family[path] for name, family in paths.items() if path in family},
            "digest_changed": {k: digest(changed, files, k == "companion_normalized") != baseline[k]
                               for k, files in groups.items()},
            "in_airfield_script_list": path in producer,
            "in_native_reference_list": path in native,
        }
    pairs = []
    for a, b, names in AUDIT_PAIRS:
        for name in names:
            left, right = function(source[a], name), function(source[b], name)
            pairs.append(dict(files=[a, b], function=name, equal=left == right,
                              lines=[len(left.splitlines()), len(right.splitlines())]))
    return dict(commit=commit, scope="literal preload paths, modeled Git source digests, selected lists and functions",
                source_count=len(blobs), roots=dict(zip(FAMILIES, SESSIONS, strict=True)),
                unresolved_from_sessions=missing, source_digests=baseline,
                group_sizes={k: len(v) for k, v in groups.items()}, airfield_script_count=len(producer),
                checks=checks, function_pairs=pairs, proposed_imports=experiment)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--rev", default="HEAD")
    parser.add_argument("--graph-only", action="store_true", help="omit the baseline-specific experiments")
    parser.add_argument("paths", nargs="*", help="app-relative repository paths, e.g. app/physics/math3d.gd")
    args = parser.parse_args()
    targets = args.paths if args.graph_only or args.paths else list(DEFAULT)
    print(json.dumps(audit(args.rev, targets, args.graph_only), indent=2))
