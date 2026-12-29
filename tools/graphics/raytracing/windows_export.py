"""C.1. Submit the private Windows RT export to an enrolled desktop."""
from __future__ import annotations

import argparse
import os
from pathlib import Path
import re
import shutil
import sys
from unittest.mock import patch
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.graphics.raytracing import package_windows as rt
from tools.release.manifest import file_info, read_json, require
from tools.testqueue import common, integration

PART = "rt-package"
STAGE = ROOT / "research/performance/raytracing/.rt-package"
PAIR = "engine-pair.json"
BINARIES = ("godot/bin/godot.windows.editor.x86_64.exe", "godot/bin/godot.windows.template_release.x86_64.exe")
MUTANT = "lib/openrc_native_kernel_mutant.dll"
DRIVES = {"D:", "F:", "U:"}


def evidence_files(receipt):
    # Only copy the flat oracle reports cited by the qualified installation.
    files = [gate["results"] for gate in receipt["platforms"]["windows"]["verification"].values()]
    require(files and all(re.fullmatch(r"[a-zA-Z0-9_.-]+\.json", name) for name in files)
            and len(set(name.lower() for name in files)) == len(files), "invalid NK-4 report names")
    return [MUTANT, *sorted(files)]


def freeze(pair, tools):
    rt.check_kernel_license(ROOT / "app")
    source = rt.release.source_identity(ROOT, rt.build_env())
    rt.checked_pair(pair)
    nk = rt.load_builder(ROOT / "research/native-kernel/package.py")
    reports = evidence_files(nk.verified_windows_install(tools))
    ground = ROOT / "app/native/ground_vehicle"
    rt.ground_identity(read_json(ground / "build-receipt.json"), file_info(ground / rt.GROUND_DLL)["sha256"])
    # The queue captures app/native separately. Keep staged executables out of the file inventory.
    with ZipFile(STAGE / "inputs.zip", "x") as archive:
        archive.write(pair, PAIR)
        for name in BINARIES:
            archive.write(pair.parent / name, name)
        for name in rt.NOTICES:
            archive.writestr("godot/" + name, rt.engine_notice(pair, name))
        for name in reports:
            archive.write(tools / name, "nk/" + name)
    common.write_json(STAGE / "source.json", source)


def submit(pair, tools, validation_zip=None):
    require(sys.platform == "win32" and common.enabled(), "expected an enrolled Windows desktop")
    require(all(p.resolve().drive.upper() in DRIVES for p in (ROOT, pair, tools, common.bulk_root())),
            "keep the checkout, pair, tools and queue bulk on a data drive")
    STAGE.mkdir()
    try:
        freeze(pair, tools)
        if validation_zip is not None:
            from tools.graphics.raytracing.windows_package_check import check_layer
            check_layer(validation_zip)
            shutil.copyfile(validation_zip, STAGE / "validation.zip")
        with patch.dict(os.environ, OPENRC_TEST_PART=PART):
            return integration.run("suite", [], ROOT, timeout=5400)
    finally:
        shutil.rmtree(STAGE)


def require_attempt(attempt, output, pair, tools):
    require(sys.platform == "win32" and common.enabled() and common.inherited("headless")
            and common.inherited("performance"), "expected an exclusive Windows attempt")
    require(attempt == Path(os.environ["OPENRC_TESTQUEUE_ATTEMPT_DIR"]).resolve()
            and attempt.drive.upper() in DRIVES and ROOT == attempt / "source", "wrong export attempt")
    request = read_json(attempt / "request.json")
    require(request["preset"] == "suite" and request["environment"] == {"OPENRC_TEST_PART": PART}
            and not request["options"]["argv"], "expected the fixed RT package partition")
    inputs = attempt / "temp/rt-inputs"
    require(output == attempt / PART and pair == inputs / PAIR and tools == inputs / "nk"
            and all(p.resolve() == p for p in (output, pair, tools)), "redirected export path")


def unpack(inputs):
    receipt = read_json(ROOT / "app/native/kernel/build-receipt-windows.json")
    expected = [PAIR, *BINARIES, *("godot/" + n for n in rt.NOTICES), *("nk/" + n for n in evidence_files(receipt))]
    inputs.mkdir()
    with ZipFile(STAGE / "inputs.zip") as archive:
        require(archive.namelist() == expected, "unexpected RT export files")
        for name in expected:
            path = inputs / name
            path.parent.mkdir(parents=True, exist_ok=True)
            with archive.open(name) as source, path.open("xb") as output:
                shutil.copyfileobj(source, output)


def run_partition(attempt):
    output = attempt / PART
    inputs = attempt / "temp/rt-inputs"
    pair, tools = inputs / PAIR, inputs / "nk"
    require_attempt(attempt, output, pair, tools)
    source = read_json(STAGE / "source.json")
    require(source == rt.release.source_identity(ROOT, rt.build_env()), "export checkout changed after submission")
    unpack(inputs)
    rt.export(output, pair, tools)
    pending = output / "copy-in-progress"
    shutil.copytree(output / "portable", pending)
    rt.verify(pending, pair)
    copy = pending.rename(output / "verified-copy")
    result = {"commit": source["commit"], "engine_pair": file_info(pair)["sha256"],
              "package": str(copy), "manifest": file_info(copy / rt.RECEIPT)["sha256"]}
    layer = STAGE / "validation.zip"
    if layer.exists():
        from tools.graphics.raytracing.windows_package_check import qualify
        require(common.inherited("rendered"), "package checks require the owned desktop")
        result["runtime"] = qualify(pair, copy, layer, output / "runtime")
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pair", type=Path, required=True)
    parser.add_argument("--tool-root", type=Path, required=True)
    parser.add_argument("--validation-zip", type=Path,
                        help="Run F2 with the pinned Khronos layer and check High and Standard on the copy")
    args = parser.parse_args()
    raise SystemExit(submit(args.pair.resolve(strict=True), args.tool_root.resolve(strict=True), args.validation_zip))
