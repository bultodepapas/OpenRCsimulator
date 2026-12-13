"""Qualify a private Linux source project for the frozen VQ-RTL editor only.

The ordinary installation and export checks stay pinned to the official editor.
Require its verified installation plus a second complete, matching oracle roster.
"""
import argparse
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import tempfile


def sibling(name):
    spec = importlib.util.spec_from_file_location("rt_" + name, Path(__file__).with_name(name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


api = sibling("macos_engine_identity")
package = sibling("package")

build = package.builder
ROOT = build.ROOT
PROOF = ROOT / "docs/research/ray-tracing/VQ-RTL-H3/hit-data-build.json"
VERSION = "4.8-beta (custom_build)"
EDITOR = "e33b29e24bba6625a292003879c3b893f5ea6ef2ff9077b99a8a3eb279bfe542"
OFFICIAL = "34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564"
sha = build.sha256_file


def require(ok, message):
    if not ok:
        raise ValueError(message)


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def validate_engine(editor, reference):
    proof = read(PROOF)
    digest = proof["build"]["editor_sha256"]
    require(sha(editor) == digest == EDITOR and proof["godot"] == api.SOURCE_COMMIT
            and "module_openrc_fireflies_enabled=no" in proof["build"]["options"].split(),
            "Expected the frozen editor with the duplicate firefly module disabled")
    lane = ROOT / "tools/graphics/raytracing/patches"
    trials = ROOT / "research/performance/raytracing/realism"
    files = sorted(lane.glob("*.patch")) + [trials / name for name in (trials / "series").read_text().splitlines()]
    require([(file.name, sha(file)) for file in files] == list(proof["patches"].items()), "Renderer series changed")
    require(sha(reference) == OFFICIAL, "Wrong official reference editor")
    with tempfile.TemporaryDirectory(prefix="openrc-rt-api-") as directory:
        def invoke(binary, *args, control=False):
            run = subprocess.run([binary, "--headless", *args], cwd=directory, stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT, timeout=90, text=True)
            if control:
                api._require_control_diagnostic(run.stdout)
                require(run.returncode == 1, "Missing-class control did not fail")
            else:
                run.check_returncode()
                api._reject_api_diagnostics(run.stdout)

        fresh = Path(directory) / "extension_api.json"
        bad = Path(directory) / "incompatible.json"
        invoke(reference, "--dump-extension-api")
        identity = api._reference_api_dump(fresh)
        negative = api._make_control_api(fresh, bad)
        for binary in (reference, editor):
            invoke(binary, "--validate-extension-api", bad, control=True)
            require(api._reference_api_dump(bad) == negative, "Control changed")
        invoke(editor, "--validate-extension-api", fresh)
        require(api._reference_api_dump(fresh) == identity, "Official API changed")
    require(sha(editor) == digest and sha(reference) == OFFICIAL, "Editor changed during validation")
    return digest, identity


def compare(key, data, official, digest):
    # The official member already passed package.verified_install and find_verification.
    # Requiring the same complete evidence binds the second run to those source,
    # harness, FP, library, mutant and coverage checks without relaxing any pin.
    for name in ("format", "harness_sources", "sources", "sources_after", "reference_sources_before",
                 "reference_sources_after", "binary_sha256_before", "binary_sha256_after", "build_receipt",
                 "total", "run_valid", "verdict"):
        require(data[name] == official[name], f"{key}: different {name}")
    require(data["engine"] == VERSION and all(data[name] == digest for name in (
        "engine_sha256_before", "engine_sha256_after", "engine_executable_sha256_before",
        "engine_executable_sha256_after")), f"{key}: editor mismatch")
    error = build.verification_error(key, data)
    require(not error, f"{key}: {error}")


def verify_trial(key, record, path, editor, project, digest):
    source = build.TOOL_ROOT / record["results"]
    require(sha(source) == record["results_sha256"], f"{key}: official report changed")
    checked_report_hash = sha(path)
    official, data = read(source), read(path)
    compare(key, data, official, digest)
    directory = path.parent
    variant = "_mutant" if key == "negative_control" else ""
    name = build.NAME + variant
    descriptor = directory / (name + ".gdextension")
    binary = directory / "lib" / ("lib" + name + ".so")
    require(sha(binary) == data["binary_sha256_after"]
            and sha(descriptor) == sha(build.TOOL_ROOT / descriptor.name), f"{key}: temporary library or descriptor changed")
    checked = data["checked_run"]
    report = Path(checked["report"]).resolve()
    log = Path(checked["log"]).resolve()
    require(path == path.resolve() and sha(path) == checked_report_hash, f"{key}: trial report changed")
    require(report.is_relative_to(directory / "checks") and report.parent == log.parent
            and read(report) == checked and sha(log) == checked["log_sha256"], f"{key}: missing checked evidence")
    harness = project.parent / "research/native-kernel" / build.ORACLE_SCRIPTS[key]
    command = [str(editor), "--headless", "--path", str(project), "--audio-driver", "Dummy", "--script",
               str(harness), "--", f"--extension={descriptor}", f"--output={path}"]
    require(data["project"] == str(project) and checked["command"] == command + official["checked_run"]["command"][11:],
            f"{key}: unexpected oracle command")
    for relative, expected in data["harness_sources"].items():
        require(sha(project.parent / relative) == expected, f"{key}: changed harness {relative}")
    for resource, expected in data["sources"].items():
        require(sha(project / resource.removeprefix("res://")) == expected, f"{key}: changed source {resource}")
    return dict(results=path.name, results_sha256=checked_report_hash, verdict=data["verdict"], compared=data["total"]["compared"])


def check_destination(project):
    require(project.name == "app" and project.is_relative_to(ROOT / "tmp")
            and project.absolute() == project.resolve() and all(
                not (project / name).exists() and not (project / name).is_symlink()
                for name in ("native", ".godot/extension_list.cfg", "override.cfg", "project.binary")),
            "Expected an isolated app under tmp with no installed kernel or registered extensions")
    for name in ("project.godot", "i18n/fonts.gd", "render/pipeline_cache_gate.gd"):
        require(sha(project / name) == sha(ROOT / "app" / name), f"Project settings or autoload differ: {name}")


def stage(editor, project, reports):
    project = project.absolute()
    editor = editor.resolve(strict=True)
    reports = reports.resolve(strict=True)
    check_destination(project)
    require(reports != build.TOOL_ROOT.resolve(), "Keep trial reports separate from the production tool root")
    official = package.verified_install()["platforms"]["linux"]
    require(official["engine_sha256"] == OFFICIAL, "Unrecognized official editor")
    require(official["shared_builder_sha256"] == sha(build.SHARED_BUILDER)
            and official["builder_sha256"] == sha(Path(build.__file__)), "Native builder changed")
    build.check_effective_flags(official["effective_flags"], "linux", build.locked.load_lock(), "VQ-RTL")
    digest, identity = validate_engine(editor, ROOT / ".tools/Godot_v4.8-beta2_linux.x86_64")
    verification = {}
    for key, pattern in build.VERIFICATIONS.items():
        candidates = sorted(reports.glob(pattern))
        require(candidates, f"Missing {key} trial")
        verification[key] = verify_trial(key, official["verification"][key], candidates[-1], editor, project, digest)
    for relative, expected in official["mirrored_sources"].items():
        require(sha(project.parent / relative) == expected, f"Changed reference source {relative}")
    # Issue a separate source-only receipt. Never rewrite the verified install
    # or claim that the trial reports were produced by the official editor.
    row = {k: v for k, v in official.items() if k not in ("engine_version", "engine_sha256", "verification")}
    row.update(engine_version=VERSION, engine_sha256=digest, verification=verification,
               qualification_scope="VQ-RTL Linux isolated source research", official_api=identity,
               renderer_proof_sha256=sha(PROOF), official_receipt_sha256=sha(build.APP_DESTINATION / "build-receipt.json"))
    receipt = dict(format=build.RECEIPT_FORMAT, backend="native", backend_version=build.BACKEND_VERSION,
                   abi_version=build.ABI_VERSION, platforms={"linux": row})
    check_destination(project)
    with tempfile.TemporaryDirectory(dir=project.parent, prefix="rt-verified-") as tmp:
        native = Path(tmp) / "native"
        dest = native / "kernel"
        dest.mkdir(parents=True)
        (dest / ".gdignore").touch()
        library = "lib" + build.NAME + ".so"
        for name in (library, "LICENSE.godot-cpp.md"):
            shutil.copy2(build.APP_DESTINATION / name, dest / name)
        require(sha(dest / library) == row["binary_sha256"] and sha(editor) == digest, "Binary changed")
        (dest / (build.NAME + ".gdextension")).write_text(build.APP_DESCRIPTOR, encoding="utf-8")
        (dest / "build-receipt.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        native.rename(project / "native")
    return receipt


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("editor", "project", "reports"):
        parser.add_argument("--" + arg, type=Path, required=True)
    try:
        row = stage(**vars(parser.parse_args()))["platforms"]["linux"]
        print(row["qualification_scope"], row["engine_sha256"], len(row["verification"]), "checks")
    except (KeyError, TypeError, ValueError, OSError, subprocess.SubprocessError) as error:
        parser.error(str(error))
