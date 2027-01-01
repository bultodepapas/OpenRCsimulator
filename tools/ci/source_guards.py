#!/usr/bin/env python3
"""Report source-qualification drift without replacing the owners' checks.

By default this is observational. --enforce returns 1 only for AFC refusals
proved against the recognized loader and JSON parser. D11g inventory drift is
not itself a refusal: a current-law derivation may also be valid.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import hashlib
import json
from pathlib import Path, PurePosixPath
import re


ROOT = Path(__file__).resolve().parents[2]
MANIFEST = "app/data/ai/companions/behavior-manifest.json"
PROFILE = "app/data/ai/companions/aircraft/jensen-das-ugly-stik-60.json"
BINDING = "app/data/ai/companions/source-binding.json"
SHELL = ("res://app_root.gd", "res://main.gd")
SOLVER_PIN = f"{PROFILE}:solver.sha256"
LOADER = "app/ai/companions/profile_loader.gd"
PARSER = "app/workshop/strict_json.gd"
GENERATOR = "research/aero/d11g/derive_rate_derivatives.gd"
UPDATER = "research/aero/d11g/apply_rate_derivatives.py"
D11G_EVIDENCE = "docs/research/aero-consistency/D11g"
# These fingerprints bind the admission logic, not the list of accepted data.
# A new owner implementation falls back to observation until reviewed here, and
# test_source_guards.py fails until the new fingerprint is recorded.
VERIFIED_LOADER = "3f352f428cc2771c8a4d4ca1e00aaa425848160e401260ad9e2e6a3548ca8074"
VERIFIED_PARSER = "494d9fa9aa920e1ee00acc96c62e70091c5489778a6d19aa31019aec2692302d"
HEX = re.compile(r"[0-9a-f]{64}\Z")
AFC_COMMAND = 'python3 tools/godot/run_checked.py --timeout 120 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script res://tests/'
AFC_REPRO = AFC_COMMAND + 'test_companions_behavior_manifest.gd'
SOLVER_REPRO = AFC_COMMAND + 'test_companions_profiles.gd'
D11G_REPRO = 'python3 tools/godot/run_checked.py --timeout 120 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script "$PWD/research/aero/d11g/derive_rate_derivatives.gd" -- --check'


@dataclass(frozen=True)
class Finding:
    owner: str
    path: str
    expected: str
    actual: str
    reproduce: str
    proven: bool = False


def text_digest(path: Path, *, reject_bare_cr: bool) -> str:
    raw = path.read_bytes()
    if not raw:
        raise ValueError("empty")
    data = raw.decode("utf-8").replace("\r\n", "\n")
    if reject_bare_cr and "\r" in data:
        raise ValueError("bare CR")
    return hashlib.sha256(data.encode("utf-8")).hexdigest()


def unique_object(pairs: list[tuple[str, object]]) -> dict:
    result: dict = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"duplicate JSON key {key!r}")
        result[key] = value
    return result


def load_json(path: Path) -> dict:
    raw = path.read_bytes()
    if not raw or len(raw) > 65536:
        raise ValueError("empty or exceeds 65536 bytes")
    text = raw.decode("utf-8").replace("\r\n", "\n")
    if "\r" in text:
        raise ValueError("bare CR")
    data = json.loads(text, object_pairs_hook=unique_object,
                      parse_constant=lambda value: (_ for _ in ()).throw(ValueError(f"invalid JSON {value}")))
    if not isinstance(data, dict):
        raise ValueError("expected JSON object")
    return data


def safe_resource(path: object) -> str | None:
    if not isinstance(path, str) or not path.startswith("res://"):
        return None
    relative = path[6:]
    parts = PurePosixPath(relative)
    if not relative or parts.is_absolute() or any(p in (".", "..") for p in relative.split("/")) or "\\" in relative:
        return None
    return "app/" + relative


def owner_paths(root: Path) -> list[str]:
    source = (root / LOADER).read_text(encoding="utf-8")
    match = re.search(r"(?ms)^const BEHAVIOR_SOURCE_PATHS\s*:=\s*\[(.*?)^\]", source)
    if not match:
        raise ValueError("cannot read BEHAVIOR_SOURCE_PATHS from loader")
    body = match.group(1)
    paths = re.findall(r'"([^"\n]+)"', body)
    remainder = re.sub(r'"[^"\n]+"|\s|,|#[^\n]*', "", body)
    if remainder or not paths or len(paths) != len(set(paths)) or any(safe_resource(p) is None for p in paths):
        raise ValueError("unsupported BEHAVIOR_SOURCE_PATHS declaration")
    return paths


def actual_digest(root: Path, path: str, *, afc: bool) -> str:
    try:
        return text_digest(root / path, reject_bare_cr=afc)
    except (OSError, UnicodeError, ValueError) as exc:
        return f"<unavailable: {type(exc).__name__}: {exc}>"


def solver_digest(root: Path) -> str:
    """Mirror current_solver_qualification_identity for ordinary source trees."""
    app = root / "app"
    paths = []
    pending = [app / folder for folder in ("physics", "sim", "failures")]
    while pending:
        folder = pending.pop()
        if folder.is_symlink():
            raise ValueError(f"linked solver directory {folder}")
        # iterdir propagates read errors. Don't guess how Godot enumerates
        # hidden files, links, or platform-specific names.
        for path in folder.iterdir():
            if path.is_symlink() or path.name.startswith(".") or not path.name.isascii() or "\\" in path.name:
                raise ValueError(f"unsupported solver entry {path}")
            if path.is_dir():
                pending.append(path)
            elif path.name.endswith(".gd"):
                paths.append(path.relative_to(app).as_posix())
    if not paths:
        raise ValueError("empty solver inventory")
    digest = hashlib.sha256()
    for name in sorted(paths):
        text = (app / name).read_text(encoding="utf-8")  # universal newlines, including bare CR
        if not text or "\0" in text or text.startswith("\ufeff"):
            raise ValueError(f"unsupported solver input {name}")
        digest.update(("res://" + name).encode("utf-8"))
        digest.update(text.encode("utf-8"))
    return digest.hexdigest()


def read_binding(root: Path) -> dict[str, str]:
    path = root / BINDING
    if path.is_symlink() or path.stat().st_size > 1024:
        raise ValueError("linked or oversized source binding")
    pins = load_json(path)
    if set(pins) != {"profile_sha256", "solver_sha256", *SHELL} or not all(
            isinstance(value, str) and HEX.fullmatch(value) for value in pins.values()):
        raise ValueError("expected exact companion binding keys and lowercase SHA-256 values")
    if pins["profile_sha256"] != hashlib.sha256((root / PROFILE).read_bytes()).hexdigest():
        raise ValueError("source binding belongs to another profile")
    return pins


def inspect_afc(root: Path, *, use_binding: bool = True) -> tuple[list[Finding], list[str]]:
    findings: list[Finding] = []
    notes: list[str] = []
    known = (actual_digest(root, LOADER, afc=True) == VERIFIED_LOADER
             and actual_digest(root, PARSER, afc=True) == VERIFIED_PARSER)
    if not known:
        notes.append("AFC-02 owner loader or parser changed; mismatches are observational")
    binding = {}
    if use_binding and ((root / BINDING).exists() or (root / BINDING).is_symlink()):
        try:
            binding = read_binding(root)
        except (OSError, ValueError) as exc:
            findings.append(Finding("AFC-02", BINDING, "<valid build binding>", str(exc), AFC_REPRO, known))
    try:
        paths = owner_paths(root)
    except (OSError, UnicodeError, ValueError) as exc:
        paths = []
        notes.append(f"AFC-02 inventory incomplete: {exc}; run the owner check")
    try:
        manifest = load_json(root / MANIFEST)
    except FileNotFoundError:
        findings.append(Finding("AFC-02", MANIFEST, "<qualified manifest>", "<missing>", AFC_REPRO, known))
        return findings, notes
    except (OSError, UnicodeError, ValueError, json.JSONDecodeError) as exc:
        notes.append(f"AFC-02 manifest unavailable or invalid: {exc}; run the owner check")
        return findings, notes
    sources = manifest.get("sources")
    if not isinstance(sources, dict):
        findings.append(Finding("AFC-02", f"{MANIFEST}:sources", "<source object>",
                                repr(sources), AFC_REPRO, known))
        return findings, notes
    for key, expected in (("format", "openrc-ai-behavior-manifest v1"), ("normalization", "utf8-lf")):
        actual = manifest.get(key, "<missing>")
        if actual != expected:
            findings.append(Finding("AFC-02", f"{MANIFEST}:{key}", expected, str(actual), AFC_REPRO, known))
    for key in sorted(set(manifest) - {"format", "normalization", "sources"}):
        findings.append(Finding("AFC-02", f"{MANIFEST}:{key}", "<absent>", repr(manifest[key]), AFC_REPRO, known))
    for resource in sorted(set(paths) | set(sources), key=str):
        expected = sources.get(resource, "<missing from manifest>")
        if resource in SHELL and isinstance(expected, str) and HEX.fullmatch(expected):
            expected = binding.get(resource, expected)
        local = safe_resource(resource)
        actual = actual_digest(root, local, afc=True) if local else "<invalid resource path>"
        if paths and resource not in paths:
            findings.append(Finding("AFC-02", str(resource), "<not in loader inventory>", str(expected), AFC_REPRO,
                                    bool(known and paths)))
        elif not isinstance(expected, str) or not HEX.fullmatch(expected) or actual != expected:
            findings.append(Finding("AFC-02", str(resource), str(expected), actual, AFC_REPRO, known))
    try:
        profile = load_json(root / PROFILE)
        solver = profile.get("solver")
        if isinstance(solver, dict) and solver.get("normalization") == "utf8-lf":
            expected = solver.get("sha256")
            if isinstance(expected, str) and HEX.fullmatch(expected):
                expected = binding.get("solver_sha256", expected)
                try:
                    actual = solver_digest(root)
                except (OSError, ValueError) as exc:
                    notes.append(f"AFC-02 solver inventory incomplete: {exc}; run the owner check")
                else:
                    if actual != expected:
                        findings.append(Finding("AFC-02", SOLVER_PIN, expected, actual,
                                                SOLVER_REPRO, known))
        reference = profile.get("behavior_manifest")
        if not isinstance(reference, dict):
            findings.append(Finding("AFC-02", f"{PROFILE}:behavior_manifest", "<manifest reference object>",
                                    repr(reference), AFC_REPRO, known))
            return findings, notes
        expected = reference.get("sha256")
        actual = actual_digest(root, MANIFEST, afc=True)
        for key, required in (("path", "res://data/ai/companions/behavior-manifest.json"),
                              ("format", "openrc-ai-behavior-manifest v1"), ("normalization", "utf8-lf")):
            value = reference.get(key, "<missing>")
            if value != required:
                findings.append(Finding("AFC-02", f"{PROFILE}:behavior_manifest.{key}",
                                        required, str(value), AFC_REPRO, known))
        for key in sorted(set(reference) - {"path", "format", "normalization", "sha256"}):
            findings.append(Finding("AFC-02", f"{PROFILE}:behavior_manifest.{key}",
                                    "<absent>", repr(reference[key]), AFC_REPRO, known))
        if not isinstance(expected, str) or not HEX.fullmatch(expected):
            findings.append(Finding("AFC-02", f"{PROFILE}:behavior_manifest.sha256", "<lowercase SHA-256>",
                                    str(expected), AFC_REPRO, known))
        elif actual != expected:
            findings.append(Finding("AFC-02", MANIFEST, expected, actual, AFC_REPRO, known))
    except FileNotFoundError:
        findings.append(Finding("AFC-02", PROFILE, "<qualified aircraft profile>", "<missing>", AFC_REPRO, known))
    except (OSError, UnicodeError, ValueError, json.JSONDecodeError) as exc:
        notes.append(f"AFC-02 profile unavailable or invalid: {exc}; run the owner check")
    return findings, notes


def guard_pin(root: Path, path: str) -> str:
    source = (root / path).read_text(encoding="utf-8")
    matches = re.findall(r'(?m)^\s*(?:const\s+)?QUALIFIED_SOLVER_SHA256\s*:?=\s*"([0-9a-f]{64})"', source)
    if len(matches) != 1:
        raise ValueError(f"cannot identify one QUALIFIED_SOLVER_SHA256 in {path}")
    return matches[0]


def inventory_digest(entries: dict[str, str]) -> str:
    rows = "".join(f"{path}\t{digest}\n" for path, digest in sorted(entries.items()) if path != GENERATOR)
    return hashlib.sha256(rows.encode("utf-8")).hexdigest()


def qualified_report(root: Path, pin: str, generator_digest: str) -> tuple[str, dict[str, str]] | None:
    evidence = root / D11G_EVIDENCE
    fallback = None
    for file in sorted(evidence.rglob("*.json"), reverse=True):
        try:
            report = json.loads(file.read_text(encoding="utf-8"), object_pairs_hook=unique_object)
            if report.get("schema") != "d11g-rate-derivatives-v2":
                continue
            rows = report["derivation_identity"]["solver_sources"]
            if not isinstance(rows, list):
                continue
            entries = {row["path"]: row["sha256"] for row in rows}
            if (len(entries) != len(rows) or GENERATOR not in entries
                    or any(not isinstance(p, str) or not isinstance(v, str) or not HEX.fullmatch(v)
                           for p, v in entries.items())):
                continue
            if inventory_digest(entries) == pin:
                match = file.relative_to(root).as_posix(), entries
                if entries[GENERATOR] == generator_digest:
                    return match
                if fallback is None:
                    fallback = match
        except (OSError, UnicodeError, ValueError, KeyError, TypeError, json.JSONDecodeError):
            continue
    return fallback


def inspect_d11g(root: Path) -> tuple[list[Finding], list[str]]:
    findings: list[Finding] = []
    notes: list[str] = []
    try:
        pin = guard_pin(root, GENERATOR)
        updater_pin = guard_pin(root, UPDATER)
        if pin != updater_pin:
            findings.append(Finding("D11g", UPDATER, pin, updater_pin, D11G_REPRO))
        physics = root / "app/physics"
        if not physics.is_dir():
            raise ValueError("cannot enumerate app/physics")
        paths = {p.relative_to(root).as_posix() for p in physics.rglob("*")
                 if p.is_file() and p.suffix.lower() == ".gd"}
        paths.update({"app/data/ground/wheel_profiles.json", "app/project.godot", GENERATOR})
        actual = {p: actual_digest(root, p, afc=False) for p in paths}
        unavailable = [p for p in sorted(actual) if not HEX.fullmatch(actual[p])]
        for p in unavailable:
            findings.append(Finding("D11g", p, "<readable source>", actual[p], D11G_REPRO))
        if unavailable:
            notes.append("D11g aggregate incomplete; run the owner check")
            return findings, notes
        digest = inventory_digest(actual)
        baseline = qualified_report(root, pin, actual[GENERATOR])
        if baseline is None:
            notes.append("D11g no retained report reconstructs the current guard pin; per-file differences unavailable")
        else:
            report_path, expected = baseline
            if expected[GENERATOR] != actual[GENERATOR]:
                findings.append(Finding("D11g", GENERATOR, expected[GENERATOR], actual[GENERATOR], D11G_REPRO))
                notes.append(f"D11g generator differs from qualified report {report_path}; run the owner check")
        if digest != pin:
            findings.append(Finding("D11g", "qualified solver inventory", pin, digest, D11G_REPRO))
            if baseline is not None:
                notes.append(f"D11g per-file comparison uses {report_path}; generator excluded from aggregate")
                for path in sorted((set(expected) | set(actual)) - {GENERATOR}):
                    old = expected.get(path, "<not in qualified inventory>")
                    new = actual.get(path, "<missing from current inventory>")
                    if old != new:
                        findings.append(Finding("D11g", path, old, new, D11G_REPRO))
            notes.append("D11g drift is observational: current-law provenance may be valid; run the owner check")
    except (OSError, UnicodeError, ValueError) as exc:
        notes.append(f"D11g inventory incomplete: {exc}; run the owner check")
    return findings, notes


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=ROOT, help="repository root")
    parser.add_argument("--enforce", action="store_true", help="fail on proven owner refusals")
    args = parser.parse_args()
    root = args.root.resolve()
    findings: list[Finding] = []
    notes: list[str] = []
    for check in (inspect_afc, inspect_d11g):
        found, messages = check(root)
        findings.extend(found)
        notes.extend(messages)
    for finding in findings:
        print(f"{finding.owner}: {'PROVEN REFUSAL' if finding.proven else 'OBSERVE'} {finding.path}")
        print(f"  expected: {finding.expected}\n  actual:   {finding.actual}\n  reproduce: {finding.reproduce}")
    for note in notes:
        print(note)
    if any(f.owner == "AFC-02" and f.path in (*SHELL, SOLVER_PIN, BINDING) for f in findings):
        print("Check automatic companion qualification with python3 tools/companions/qualify.py")
    print(f"source guards: {len(findings)} mismatch(es), {sum(f.proven for f in findings)} proven refusal(s); "
          f"{'enforce' if args.enforce else 'observation'} mode; owner checks remain required")
    return 1 if args.enforce and any(f.proven for f in findings) else 0


if __name__ == "__main__":
    raise SystemExit(main())
