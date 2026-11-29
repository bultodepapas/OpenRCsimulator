#!/usr/bin/env python3
"""Reconcile the dated audit with Git objects; does not run a simulation or compiler.

Use a new --out path. The original execution receipts are never rewritten.
Source identity is necessary for carrying evidence, not a physical acceptance test.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
from functools import cache
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OLD = "4bf5b399e5cafcb5fd101ddcfadecfcd236337cf"
NEW = "d57e8b44cd7a8179788e84397de333a93c9ceab6"
AUDIT_PARENT = "364367dfb0d39914e62ac26e5915c283d0d91d5b"
EVIDENCE = ROOT / "research/native-physics-audit-2026-11-28/evidence"
SCOPES = ("app/physics", "app/sim", "app/data",
          "research/native-kernel/src", "app/project.godot")
TREES = SCOPES + ("research/rc-monster-truck/native/src",)


def git(*args: str) -> bytes:
    return subprocess.check_output(["git", *args], cwd=ROOT)


@cache
def blob(revision: str, path: str) -> bytes:
    return git("show", f"{revision}:{path}")


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def identity(revision: str) -> dict:
    paths = sorted(git("ls-tree", "-r", "--name-only", revision, "--", *SCOPES).decode().splitlines())
    rows = [(p, sha(blob(revision, p))) for p in paths]
    return {"file_count": len(rows), "sha256": sha(json.dumps(rows, separators=(",", ":")).encode()),
            "convention": "sorted path,SHA256(Git blob) pairs serialized as compact JSON; not the materialized-byte digest"}


def materialized_identity() -> dict:
    paths = git("ls-files", "--", *SCOPES).decode().splitlines()
    rows = [(p, sha((ROOT / p).read_bytes())) for p in paths if (ROOT / p).is_file()]
    return {"file_count": len(rows), "sha256": sha(json.dumps(rows, separators=(",", ":")).encode()),
            "convention": "run_baselines.py source_identity: git ls-files order and exact materialized bytes",
            "boundary": "Materialized CRLF bytes may differ from normalized Git objects. Historical digests remain unchanged."}


def delta(a, b, path="") -> list:
    if type(a) is not type(b):
        return [{"pointer": path, "before": a, "after": b}]
    if isinstance(a, dict):
        out = []
        for key in sorted(a.keys() | b.keys()):
            child = path + "/" + key.replace("~", "~0").replace("/", "~1")
            if key not in a or key not in b:
                out.append({"pointer": child, "before": a.get(key), "after": b.get(key)})
            else:
                out.extend(delta(a[key], b[key], child))
        return out
    if isinstance(a, list):
        # Numeric profile arrays get a bounded exact-change count, not megabytes of samples.
        if a and b and all(isinstance(x, (int, float)) for x in a + b):
            n = sum(x != y for x, y in zip(a, b)) + abs(len(a) - len(b))
            return [] if not n else [{"pointer": path, "before_length": len(a),
                                     "after_length": len(b), "changed_entries": n,
                                     "before_sha256": sha(json.dumps(a, separators=(",", ":")).encode()),
                                     "after_sha256": sha(json.dumps(b, separators=(",", ":")).encode())}]
        if len(a) != len(b):
            return [{"pointer": path, "before_length": len(a), "after_length": len(b)}]
        return [row for i, (x, y) in enumerate(zip(a, b)) for row in delta(x, y, path + "/" + str(i))]
    return [] if a == b else [{"pointer": path, "before": a, "after": b}]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--from-ref", default=OLD)
    parser.add_argument("--to-ref", default=NEW)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if args.out.exists():
        parser.error("--out must be new; preserve the earlier record")
    before = git("rev-parse", args.from_ref).decode().strip()
    after = git("rev-parse", args.to_ref).decode().strip()
    inventory = json.loads((EVIDENCE / "source-inventory.json").read_text())
    ledger = json.loads((EVIDENCE / "verification-ledger.json").read_text())
    baseline = json.loads((EVIDENCE / "baseline.json").read_text())
    inventory_changed = []
    for row in inventory["files"]:
        current = blob(after, row["path"])
        if sha(current) != row["sha256"]:
            inventory_changed.append({"path": row["path"], "historical_sha256": row["sha256"],
                                      "current_sha256": sha(current), "current_lines": len(current.splitlines())})
    cited = ledger["reviewed_identity"]["production_source_sha256_from_git_blobs"]
    cited_changed = [{"path": p, "historical_sha256": h, "current_sha256": sha(blob(after, p))}
                     for p, h in cited.items() if sha(blob(after, p)) != h]
    changed = git("diff", "--name-only", before, after, "--", *TREES).decode().splitlines()
    data_changes = []
    for path in changed:
        if path.startswith("app/data/") and path.endswith(".json"):
            a, b = blob(before, path), blob(after, path)
            data_changes.append({"path": path, "before_sha256": sha(a), "after_sha256": sha(b),
                                 "changes": delta(json.loads(a), json.loads(b))})
    suites = [{"case": c["case"], "path": c["script"], "sha256": sha(blob(after, c["script"])),
               "matches_executed_script": sha(blob(after, c["script"])) == c["script_sha256"]}
              for c in baseline["cases"]]
    frozen_names = ("baseline.json", "components.json", "components-additional.json", "helicopter-final.json",
                    "controls-actual.json", "drone-frame-energy.json", "mathematics-actual.json",
                    "source-inventory.json", "verification-ledger.json", "refresh-oracles-final.json",
                    "refresh-verification.json", "hosted-ci.json")
    frozen = [{"path": str((EVIDENCE / n).relative_to(ROOT)), "sha256": sha((EVIDENCE / n).read_bytes()),
               "same_as_audit_parent": (EVIDENCE / n).read_bytes() == blob(AUDIT_PARENT, str((EVIDENCE / n).relative_to(ROOT)))}
              for n in frozen_names]
    result = {
        "schema": "openrc-audit-source-continuation-v1", "audit_parent": AUDIT_PARENT,
        "previous_main": before, "current_main_input": after,
        "evidence_level": "Git object identity and JSON semantic differences; no new engine or physical execution",
        "script_sha256": sha(Path(__file__).read_bytes()),
        "trees": {p: {"before": git("rev-parse", f"{before}:{p}").decode().strip(),
                      "after": git("rev-parse", f"{after}:{p}").decode().strip()} for p in TREES},
        "aggregate_git_blobs": {"before": identity(before), "after": identity(after)},
        "aggregate_current_materialized": materialized_identity(),
        "changed_paths": changed,
        "historical_inventory": {"files": inventory["source_files"], "lines": inventory["source_lines"],
                                 "unchanged_entries": inventory["source_files"] - len(inventory_changed),
                                 "changed_entries": inventory_changed},
        "cited_source_hashes": {"total": len(cited), "unchanged": len(cited) - len(cited_changed),
                                "changed": cited_changed},
        "suite_scripts": suites, "data_changes": data_changes, "frozen_receipts": frozen,
        "limits": ["Review changed call graphs and data consumers before transferring a prior result.",
                   "A matching suite script is not a new passing run.",
                   "Visual-data classification and unchanged observer authority require separate source review."]}
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(result, indent=2) + "\n")
    ok = all(x["same_as_audit_parent"] for x in frozen) and all(x["matches_executed_script"] for x in suites)
    print(json.dumps({"ok": ok, "out": str(args.out), "inventory_changed": len(inventory_changed),
                      "cited_changed": len(cited_changed), "suite_scripts_unchanged": sum(x["matches_executed_script"] for x in suites),
                      "aggregate_after_materialized": result["aggregate_current_materialized"]}))
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
