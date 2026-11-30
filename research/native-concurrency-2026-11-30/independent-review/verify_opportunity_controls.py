"""Verify the existing glass and offset observations and the containing artifact bytes.

Usage: python verify_opportunity_controls.py EXTRACTED ARCHIVE EXPERIMENT_SOURCE OFFSET_FIXTURE REPORT
EXPERIMENT_SOURCE contains blender-evidence and tree-offset-fixture. OFFSET_FIXTURE is a
clean checkout of the measured app or a reconstructed fixture containing its 54 original files.
This is a read-only evidence check. No import, engine or renderer is started.
"""

import argparse
import hashlib
import json
import math
from pathlib import Path
import zipfile


RUN = 46465818450
JOB = 142014070183
ARTIFACT = 15400543371
COMMIT = "07dd54ff30661c23be2143609eeb2b51409053ee"
MAIN = "d2203ae6201db9bfaed8649d77181bb6d54869f0"
ENGINE = "cafc17a192acf67903910a68aeb3c076c0907a4b"
ARCHIVE_SHA = "1b2ebd1543f4c430e98bdc3b3351501a0ca5be6678349b856ae29fdc1b7a3857"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(blob):
    return hashlib.sha256(blob).hexdigest()


def verify_reports(directory, expected):
    reports = {}
    for path in (directory / "checks").glob("*/report.json"):
        report = json.loads(path.read_bytes())
        label = report["label"]
        log = (path.parent / Path(report["log"]).name).read_bytes()
        require(report["complete"] and report["ok"] and report["exit_code"] ==
                report["process_exit"] == 0 and not report["missing_required_text"] and
                report["counts"]["error"] == 0 and len(log) == report["log_bytes"] and
                digest(log) == report["log_sha256"], label)
        require(label not in reports and b"v4.8.beta2.official.cafc17a19" in log, label)
        reports[label] = {"sha256": digest(log), "warnings": report["counts"]["warning"],
                          "lines": log.decode().splitlines()}
    require(set(reports) == set(expected), "Checked command roster")
    return reports


def glass(root, source):
    receipt = json.loads((root / "glass/result.json").read_bytes())
    reports = verify_reports(root / "glass", ["glass-import", "glass-state"])
    materials = receipt["materials"]
    fixture_bytes = (source / "blender-evidence/glass-probe/materials.gltf.json").read_bytes()
    exterior_bytes = (source / "blender-evidence/exterior.json").read_bytes()
    require(digest(fixture_bytes) == receipt["fixture_sha256"] ==
            "36b46d18b7cd5d1479018d4a773cd70ae6ed2a720b93ce881efc568444939ac2" and
            digest(exterior_bytes) == "b876a108292bdc73dc226cb718a2c2a2059b4f981c42b4ba5648f73970adfa13",
            "Source GLB JSON/fixture identity")
    fixture = json.loads(fixture_bytes)
    original = {m["name"]: m for m in json.loads(exterior_bytes)["materials"]}
    require(receipt["append_error"] == 0 and receipt["controls_valid"] and not receipt["errors"] and
            receipt["engine"]["hash"] == ENGINE and receipt["mesh_instances"] == 1 and
            receipt["surfaces"] == len(materials) == 4, "Incomplete glass observation")
    require(set(fixture["extensionsUsed"]) == {"KHR_materials_transmission", "KHR_materials_ior"} and
            not fixture.get("extensionsRequired") and
            not set(fixture["extensionsUsed"]).intersection(receipt["supported_extensions"]),
            "Optional extension route differs")
    require("Extra EP material import verified: " + receipt["outcome"] in reports["glass-state"]["lines"],
            "Material completion report and log differ")
    for index, material in enumerate(fixture["materials"]):
        name = material["name"]
        emitted = materials[name]
        pbr = material["pbrMetallicRoughness"]
        if index < 2:
            require(material == original[name] and
                    material["extensions"]["KHR_materials_transmission"]["transmissionFactor"] == 1,
                    "Source material changed")
        expected_alpha = 0.25 if index == 3 else 1.0
        expected_mode = 4 if index == 3 else 0
        require(emitted["source_material"] == emitted["surface"] == index and
                emitted["node"] == "ProbeSurfaces" and emitted["class"] == "StandardMaterial3D" and
                emitted["transparency"] == expected_mode and not emitted["refraction_enabled"] and
                emitted["albedo_rgba"][3] == expected_alpha and
                math.isclose(emitted["roughness"], pbr["roughnessFactor"], abs_tol=1e-6), name)
        for actual, linear in zip(emitted["albedo_rgba"][:3], pbr["baseColorFactor"][:3]):
            expected = 12.92 * linear if linear <= .0031308 else 1.055 * linear ** (1 / 2.4) - .055
            require(math.isclose(actual, expected, abs_tol=1e-5), "Fallback RGB mismatch")
    return {"result_sha256": digest((root / "glass/result.json").read_bytes()),
            "display": receipt["display"], "platform": receipt["os"], "materials": materials,
            "advertised_extensions": receipt["supported_extensions"],
            "checked_logs": {k: v["sha256"] for k, v in reports.items()},
            "scope": "Runtime GLTFDocument emitted material resources only; no pixels or full-aircraft import."}


def offset(root, source, fixture):
    directory = root / "tree-offset"
    reports = verify_reports(directory, ["tree-offset-import", "tree-offset-observation"])
    manifest = json.loads((directory / "inputs.json").read_bytes())
    require(manifest["source_commit"] == MAIN, "Wrong offset source")
    for path, row in manifest["files"].items():
        original = fixture / path
        if not original.is_file():
            original = fixture / path.removeprefix("app/")
        raw = original.read_bytes()
        blob = f"blob {len(raw)}\0".encode() + raw
        require(hashlib.sha1(blob).hexdigest() == row["git_blob"] and digest(raw) == row["sha256"] and
                len(raw) == row["bytes"], path)
    for path, expected in manifest["fixture_files"].items():
        require(digest((source / "tree-offset-fixture" / path).read_bytes()) == expected, path)
    lines = reports["tree-offset-observation"]["lines"]
    require("tree-offset fixture failures=0" in lines, "Offset completion missing")
    records = [json.loads(line) for line in lines if line.startswith("{")]
    matrix = [(10, 310, True), (10, 300, False), (0, 300, False), (0, 310, True)]
    require(len(records) == len(matrix), "Missing offset control")
    for record, (pilot, bale, accepted) in zip(records, matrix):
        require(record["field_ok"] and record["tree_n_raw"] == 300 and
                (record["pilot_n"], record["bale_n"], record["scenery_ok"]) == (pilot, bale, accepted),
                "Offset result differs")
        if accepted:
            require(record["world_centers_ne"] == {"tree:trees:0000:trunk": [pilot + 300, 400],
                    "equipment:bales:00:bale": [bale, 400]} and not record["scenery_errors"],
                    "Production collision centers differ")
        else:
            require(record["scenery_errors"] == [
                "groups[0][0] round_bale at (300.0, 400.0): within 3.0 m of a treeline tree"],
                "Refusal cause differs")
    return {"source_files": len(manifest["files"]), "fixture_source_hashes": manifest["fixture_files"],
            "observations": records, "checked_logs": {k: v["sha256"] for k, v in reports.items()},
            "scope": "Original FieldLoader, SceneryLoader and produced collision proxies on a synthetic field."}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("extracted", "archive", "source", "offset_fixture", "report"):
        parser.add_argument(arg, type=Path)
    args = parser.parse_args()
    root = args.extracted
    require(digest(args.archive.read_bytes()) == ARCHIVE_SHA and args.archive.stat().st_size == 2360837,
            "Original Actions artifact SHA or size differs")
    with zipfile.ZipFile(args.archive) as archive:
        names = archive.namelist()
        require(len(names) == len(set(names)) == 101, "Artifact member roster")
        for name in names:
            member = Path(name)
            require(not member.is_absolute() and ".." not in member.parts, "Unexpected member path")
            require((root / name).read_bytes() == archive.read(name), name)
    require((root / "experiment-commit.txt").read_text().strip() == COMMIT, "Wrong experiment commit")
    result = {"format": "openrc-independent-opportunity-control-review-v1",
              "artifact_id": ARTIFACT, "job_id": JOB, "run_id": RUN, "artifact_sha256": ARCHIVE_SHA,
              "artifact_members_matched_to_extraction": len(names), "experiment": COMMIT, "source": MAIN,
              "glass": glass(root, args.source), "tree_offset": offset(root, args.source, args.offset_fixture)}
    args.report.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print("Verified original artifact, four material bindings and four field controls")


if __name__ == "__main__":
    main()
