"""Audit retained publication captures using the existing pinned Variant decoder.

Inputs are source files at the inspected main, two new hosted ZIPs named by artifact
ID, and two older ZIPs available in that checkout. All four ZIPs may alternatively
reside in the archive directory. This utility launches no engine or subprocess.
"""

import argparse
from collections import Counter
from contextlib import ExitStack
from hashlib import sha256
import importlib.util
import json
from pathlib import Path
import struct
import zipfile


MAIN = "966793df6077df97f228bcbe0820676eb6773c37"
CANDIDATE = "b302b701b5b0597b746f3da15b473978402135be"
BASELINE = "9b6f00d0a3f425a933d96b8423a724c33ec2311f"
PT = "docs/research/release-readiness/PT1-CI-00"
RECORDED = {
    "fixture": ("app/tests/fixtures/publication_fixture_bridge.json",
                "f9cd2c8793e0661cfa7b6b5c2c3ff2ad353d80432e62d7baef388bffc4c3359a"),
    "wheel": ("app/physics/wheel_profiles.gd",
              "d46e2f0d7138e210050dfccb16dcbbc7dbc1f575b37875bc0e6b4898244e6e32"),
    "receipt": (f"{PT}/publication-rebind-2026-11-30-extra300.json",
                "ede95f38ca310911e81e99597c2044304c618851274d229ec3f5eaf7911a7f19"),
    "index": (f"{PT}/publication-rebind-2026-11-30-extra300-evidence.json",
              "4af8fd19d0b29f6bbf8c9bea0ec3557f5f5a6090156247333e04ce155ab9cd95"),
    "afc": ("docs/research/ai-companions/AFC-02/rebinds/2026-11-30-7a45bfc7-to-402067d2.json",
            "0d2d3f66a9ae046b6d1019e545bcbe2d940ec6fa01d3608f244d34706677cc1a"),
}
NEW_LINUX, NEW_WINDOWS = "15400866082", "15401561128"
PRIOR_ACCEPTED, PRIOR_REJECTED = "15303125934", "15300146244"
ARCHIVES = {
    NEW_LINUX: (3967114, "eb227f0dbce4bdbb18f5eccfbf8e952dd455674fafaf6d19b98caaba8244d023"),
    NEW_WINDOWS: (3967385, "f2e9f397032cf6a5949b459889f64ceb76129605e5430b60beb0d81d9d0a4cc2"),
    PRIOR_ACCEPTED: (3869085, "4b2e1ded3dfeb48e3cf272e851f9ef4a20a7d60339241f06ade472a3733f9cb3"),
    PRIOR_REJECTED: (3869090, "b01f08bff7af0185515ba49ebdc1599b2221c4b2b9c825682d0d43c58ca55e72"),
}
DECODER_SHA = "0b8d1f5ffc732c2e702264a9741e0a1c93ae2deb54a90166caa83e116084d997"
FAMILIES = {"shaft": {"coupled-rk4", "split"}, "weather": {"calm", "cool-dense", "gusty", "turbulent"}}


def require(condition, description):
    if not condition:
        raise ValueError(description)


def digest(data):
    return sha256(data).hexdigest()


def load_public_sources(checkout):
    rows = {}
    for label, (location, expected) in RECORDED.items():
        data = (checkout / location).read_bytes()
        require(digest(data) == expected, f"Unexpected source bytes at {location}")
        if label != "wheel":
            rows[label] = json.loads(data)
    receipt, index, afc = rows["receipt"], rows["index"], rows["afc"]
    require(receipt["baseline_commit"] == BASELINE and receipt["candidate_commit"] == CANDIDATE, "Source pins")
    require(rows["fixture"]["candidate_commit"] == CANDIDATE and
            receipt["candidate_fixture_sha256"] == index["accepted_fixture_sha256"] == RECORDED["fixture"][1],
            "Current committed fixture digest")
    require(index["receipt_sha256"] == RECORDED["receipt"][1] and
            set(receipt["source_pin_changes"]) == {"physics/wheel_profiles.gd"} and
            receipt["source_pin_changes"]["physics/wheel_profiles.gd"]["after"] == RECORDED["wheel"][1],
            "Qualification receipt or wheel pin")
    require(len(receipt["captures"]) == 8 and afc["head"] == CANDIDATE and len(afc["tapes"]) == 9 and
            all(tape["rows"] == 2881 and tape["identical"] and tape["base_csv_sha256"] == tape["head_csv_sha256"]
                for tape in afc["tapes"]), "Publication capture or AFC tape roster")
    for entry in index["artifacts"][:2]:
        identifier = str(entry["artifact_id"])
        require((entry["bytes"], entry["zip_sha256"]) == ARCHIVES[identifier], identifier)
    require(index["artifacts"][2]["artifact_id"] is None and
            not index["artifacts"][2]["external_sha256_verified"], "Local Windows provenance")
    return rows


def open_archives(checkout, directory, stack):
    archives = {}
    for identifier, (size, expected) in ARCHIVES.items():
        path = directory / (identifier + ".zip")
        if not path.exists() and identifier in (PRIOR_ACCEPTED, PRIOR_REJECTED):
            path = checkout / PT / "publication-rebind-2026-11-29-evidence" / (identifier + ".zip")
        require(path.stat().st_size == size and digest(path.read_bytes()) == expected, identifier)
        archive = stack.enter_context(zipfile.ZipFile(path))
        names = archive.namelist()
        require(len(names) == len(set(names)) == 25 and archive.testzip() is None, identifier)
        archives[identifier] = archive
    return archives


def match_receipt(archive, platform, receipt):
    results = {}
    for stem in ("baseline-shaft", "candidate-shaft", "baseline-weather", "candidate-weather"):
        expected = receipt["captures"][f"{platform}-{stem}"]
        report, log = [next(n for n in archive.namelist() if n.startswith(stem + "-checked/") and
                            n.endswith("/" + filename)) for filename in ("report.json", "engine.log")]
        found = {"capture": digest(archive.read(stem + ".json")) == expected["capture_sha256"],
                 "log": digest(archive.read(log)) == expected["engine_log_sha256"],
                 "checked_report": digest(archive.read(report)) == expected["checked_report_sha256"]}
        require(found["capture"] and found["log"] and (platform != "linux" or found["checked_report"]), stem)
        results[stem] = found
    return results


def changed_leaves(left, right, path=()):
    require(type(left) is type(right), f"Different types at {path}")
    if isinstance(left, dict):
        require(left.keys() == right.keys(), f"Different keys at {path}")
        for key in left:
            yield from changed_leaves(left[key], right[key], path + (str(key),))
    elif isinstance(left, (list, tuple)):
        require(len(left) == len(right), f"Different lengths at {path}")
        for idx, (a, b) in enumerate(zip(left, right)):
            yield from changed_leaves(a, b, path + (str(idx),))
    elif isinstance(left, float):
        if struct.pack("<d", left) != struct.pack("<d", right):
            yield path
    else:
        require(left == right, f"Unexpected changed non-float at {path}")


def compare_windows(archives, reader):
    results = {}
    for family, cases in FAMILIES.items():
        stem = f"baseline-{family}.json"
        other = f"candidate-{family}.json"
        for identifier, archive in archives.items():
            require(archive.read(stem) == archive.read(other), f"Unequal arms for {identifier}/{family}")
        bad = archives[NEW_WINDOWS].read(stem)
        require(bad == archives[PRIOR_REJECTED].read(stem), f"Changed previously rejected {family} capture")
        accepted = json.loads(archives[PRIOR_ACCEPTED].read(stem))["cases"]
        current = json.loads(bad)["cases"]
        require(set(current) == set(accepted) == cases, family)
        for name in sorted(cases):
            a, b = accepted[name], current[name]
            require(a["configuration"] == b["configuration"] and a["events"] == b["events"], name)
            require(len(a["events"]) == len(a["frames"]) == len(b["frames"]) == 25, name)
            ticks, paths = [], Counter()
            for i, (before, after) in enumerate(zip(a["frames"], b["frames"])):
                if before != after:
                    ticks.append(i)
                    x = reader(bytes.fromhex(before)).whole()
                    y = reader(bytes.fromhex(after)).whole()
                    paths.update(".".join(path[:3]) for path in changed_leaves(x, y))
            require(ticks == (list(range(9, 25)) if name == "turbulent" else []), f"Tick mismatch at {name}")
            require(sum(paths.values()) == (52 if name == "turbulent" else 0), f"Changed leaves at {name}")
            results[f"{family}/{name}"] = {"events_equal": True, "frames": 25, "changed_ticks": ticks,
                                           "different_typed_float_leaves": sum(paths.values()),
                                           "leaf_counts_by_path_prefix": dict(sorted(paths.items()))}
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("checkout", type=Path)
    parser.add_argument("archives", type=Path)
    parser.add_argument("--variant-reader", type=Path, required=True)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()
    require(digest(args.variant_reader.read_bytes()) == DECODER_SHA, "Wrong independent Variant decoder")
    spec = importlib.util.spec_from_file_location("scenery_reader", args.variant_reader)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    rows = load_public_sources(args.checkout)
    with ExitStack() as stack:
        archives = open_archives(args.checkout, args.archives, stack)
        capture_checks = {
            "linux_current_extracted_vs_accepted_receipt": match_receipt(archives[NEW_LINUX], "linux", rows["receipt"]),
            "windows_prior_public_extracted_vs_new_local_receipt": match_receipt(archives[PRIOR_ACCEPTED], "windows", rows["receipt"]),
        }
        comparison = compare_windows(archives, module.VariantReader)
    result = {
        "format": "openrc-independent-publication-source-refresh-v1",
        "inspected_source": MAIN, "qualification_baseline": BASELINE, "qualification_candidate": CANDIDATE,
        "source_sha256": {path: sha for path, sha in RECORDED.values()}, "variant_reader_sha256": DECODER_SHA,
        "verifier_sha256": digest(Path(__file__).read_bytes()),
        "archives": {k: {"bytes": size, "zip_sha256": sha, "crc_checked_members": 25}
                     for k, (size, sha) in ARCHIVES.items()},
        "within_archive_baseline_candidate_raw_equality": True, "new_and_prior_rejected_windows_raw_equality": True,
        "capture_receipt_checks": capture_checks, "new_hosted_vs_prior_accepted_windows": comparison,
        "afc_receipt": {"aircraft": rows["afc"]["candidate_aircraft"], "tapes": 9, "rows_each": 2881,
                        "csv_pairs_identical_as_recorded": True, "scope": rows["afc"]["limits"]},
        "scope": "Recomputed from four public hosted archives and five pinned source files. The new local Windows archive, its checked reports and the physical-host capture were not independently obtained.",
    }
    args.report.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print("Verified four hosted archives, six cases and 52 differing typed floats")


if __name__ == "__main__":
    main()
