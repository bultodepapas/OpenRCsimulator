"""Exclusive Windows D.1–D.5 research run with a frozen editor and fixed fixtures."""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import sys
from unittest.mock import patch
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.godot.run_checked import run_checked
from tools.graphics.raytracing.package_windows import HERE, PIN, code_hash, file_info, require
from tools.testqueue import common, integration

PART = "rt-wing"
RESEARCH = ROOT / "research/performance/raytracing"
REALISM = RESEARCH / "realism"
STAGE = RESEARCH / ".wing-editor"
ENGINE = "godot.windows.editor.x86_64.exe"
DISPLAY = ["--rendering-method", "forward_plus", "--rendering-driver", "vulkan", "--resolution",
           "1920x1080", "--single-window", "--max-fps", "60"]
FLIGHT = ["--capture", "--aircraft=jensen-das-ugly-stik-60", "--engine_shadows",
          "--time-of-day=12:00", "--rt=full", "--rt_quality=high"]


def identity(engine: Path, log: str) -> dict:
    names = (REALISM / "series").read_text(encoding="ascii").splitlines()
    require(names and all(re.fullmatch(r"[a-z0-9-]+\.patch", n) for n in names), "invalid research series")
    files = sorted((HERE / "patches").glob("*.patch")) + [REALISM / n for n in names]
    hashes = [p.name + ":" + file_info(p)["sha256"] for p in files]
    lines = log.splitlines()
    require(len(lines) >= 4 and f" pin={PIN} target=editor " in lines[0]
            and lines[1] == "patches: " + " ".join(hashes)
            and {"platform=windows", "arch=x86_64", "vulkan=yes", "module_openrc_fireflies_enabled=no"}
            <= set(lines[2].split()) and any(line.startswith("exit=0 end ") for line in lines[3:]),
            "expected a successful research editor build matching the snapshot")
    return {"pin": PIN, "patches": hashes, "sha256": file_info(engine)["sha256"], "code": code_hash(engine)}


def submit(build: Path) -> int:
    require(sys.platform == "win32" and common.enabled(), "requires an enrolled Windows host")
    require(all(p.resolve().drive.upper() in {"F:", "U:", "D:"} for p in (ROOT, build, common.bulk_root())),
            "use a private source checkout, build and queue bulk on an approved data drive")
    log = (build / "build-editor.log").read_text(encoding="ascii")
    editor = build / "godot/bin" / ENGINE
    receipt = identity(editor, log)
    STAGE.mkdir()
    try:
        # Keep executable metadata out of the source inventory. Older Windows
        # workers disagree on execute bits between stat(path) and fstat(handle).
        with ZipFile(STAGE / "editor.zip", "x") as archive:
            archive.write(editor, ENGINE)
        common.write_json(STAGE / "receipt.json", {"identity": receipt, "log": log})
        with patch.dict(os.environ, OPENRC_TEST_PART=PART):
            return integration.run("suite", [], ROOT, timeout=3600)
    finally:
        shutil.rmtree(STAGE)


def unpack_editor(editor: Path) -> dict:
    receipt = json.loads((STAGE / "receipt.json").read_text(encoding="utf-8"))
    with ZipFile(STAGE / "editor.zip") as archive:
        require(archive.namelist() == [ENGINE], "unexpected editor archive contents")
        with archive.open(ENGINE) as source, editor.open("xb") as target:
            shutil.copyfileobj(source, target)
    build = identity(editor, receipt["log"])
    require(build == receipt["identity"], "research editor or patches changed")
    return build


def run_partition(attempt: Path) -> dict:
    require(sys.platform == "win32" and attempt.resolve().drive.upper() in {"F:", "U:", "D:"}
            and ROOT == attempt.resolve() / "source"
            and Path(os.environ["OPENRC_TESTQUEUE_ATTEMPT_DIR"]).resolve() == attempt.resolve()
            and common.inherited("rendered") and common.inherited("performance"), "expected owned exclusive desktop")
    out = attempt / "rt-wing"
    out.mkdir()
    editor = attempt / "temp" / ENGINE
    build = unpack_editor(editor)
    common.write_json(out / "engine.json", build)
    app = ROOT / "app"
    with (app / "override.cfg").open("x", encoding="ascii") as config:
        config.write("[rendering]\nopenrc/ray_tracing/surface_table_probe=true\n")
    env = {k: v for k, v in os.environ.items() if not k.startswith(("OPENRC_RT_", "OPENRC_GRAPHICS_"))}
    env.update(OPENRC_TELEMETRY_DISABLE="1", OPENRC_GRAPHICS_PROFILE="high", OPENRC_CLUB_PITS_SEED="VQ-RTL",
               LOCALAPPDATA=str(attempt / "profile"), OPENRC_NATURAL_LIGHT="on")
    results = {}

    def run(name, script, args=(), *, project=app, extra=None, output="result.json", required=None):
        folder = out / name
        folder.mkdir()
        command = [str(editor), "--path", str(project), "--audio-driver", "Dummy"]
        if script:
            command += DISPLAY + ["--script", script.as_posix() if isinstance(script, Path) else script,
                                  "--", "--out=" + (folder / output).as_posix(), *args]
        else:
            command += ["--headless", "--import"]
        with patch.dict(os.environ, {**env, **(extra or {})}, clear=True):
            check = run_checked(command, folder, timeout=600 if script else 1200, label=name, required=required)
        passed = check["ok"] and check["complete"] and (not script or (folder / output).is_file())
        results[name] = {"passed": bool(passed), "reason": check["reason"], "log": check["log"]}
        common.write_json(out / "checks.json", results)
        print("RT wing", name, results[name], flush=True)
        return passed

    f2 = RESEARCH / "f2_known_answer"
    require(run("f2", f2 / "f2_fixture.gd", ["--surface-validation"], project=f2,
                required=["F2-RESULT", ", 0 failed"]), "F2 failed")
    device = json.loads((out / "f2/result.json").read_text(encoding="utf-8"))
    require(device["failed"] == 0 and device["passed"] >= 91 and device["profile"] == "surface_validation"
            and device["rendering_method"] == "forward_plus" and device["rendering_driver"] == "vulkan"
            and "NVIDIA" in device["adapter"].upper(), "expected the NVIDIA Vulkan surface checks")
    require(run("import", None), "application import failed")
    run("cards", "res://tests/capture_rt_sky_experiment.gd", ["--wing"], extra={"OPENRC_RT_DIRECTIONAL_FILL": "1"})
    for name, script, flags in (("blocker", "l1_reflection_probe.gd", {}),
                                ("layers", "h3_layer_probe.gd", {"OPENRC_RT_BAKED": "1"}),
                                ("cutout", "h5_cutout_probe.gd", {}),
                                ("population", "h5_person_probe.gd", {})):
        run(name, REALISM / script, output="probe.json", extra=flags, required=["R0B-RESULT ok"])
    for name in ("n1_aperture", "n3_strip"):
        run(name, REALISM / (name + "_probe.gd"), output="probe.json", required=["L2-RESULT true"])
    run("pan", REALISM / "s2_motion_probe.gd", ["--capture", "--scripted", "--t=1.5",
        "--aircraft=jensen-das-ugly-stik-60", "--look_az=0", "--look_el=-14", "--look_alt=1.65",
        "--engine_shadows", "--time-of-day=09:00", "--rt=full", "--rt_quality=high", "--rt_realism=combined"],
        required=["S2 pan 25 draws"])
    for lamps in ("off", "on"):
        run("helicopter-" + lamps, REALISM / "heli_lamps_probe.gd",
            ["--capture", "--t=0", "--physics-backend=gdscript_reference", "--alt=1.5", "--view=chase",
             "--time-of-day=21:00", "--heli-lights=all", "--rt=full", "--rt_quality=high", "--rt_lights=" + lamps],
            required=["HX-700 lamp selection confirmed"])

    run("strike", REALISM / "prop_strike_probe.gd", FLIGHT + ["--scripted", "--t=1.5", "--visual_pose=level",
        "--visual_distance=4", "--visual_elevation=20", "--autozoom=0"], required=["E.4 prop strike true"])
    for name, livery in (("factory", []), ("silver", ["--livery=silver_ace"])):
        run(name, REALISM / "live_paint_probe.gd", ["--capture", "--scripted", "--t=1.5", "--visual_pose=level",
            "--visual_distance=20", "--visual_elevation=20", "--autozoom=0", "--aircraft=jensen-das-ugly-stik-60",
            "--engine_shadows", "--time-of-day=12:00", "--rt=settings", *livery],
            extra={"OPENRC_RT_MAXIMUM": "1", "OPENRC_RT_BAKED": "1", "OPENRC_RT_HIT_DATA": "1",
                   "OPENRC_RT_HIT_NORMALS": "1"}, required=["D.3 saved paint"])
    for name, moving, edges in (("control", "1", "0"), ("edges", "1", "1"), ("teleport", "0", "1")):
        run(name, REALISM / "h4b_horizon_probe.gd", FLIGHT + ["--scripted", "--t=1.5", "--visual_pose=level",
            "--visual_distance=5", "--visual_elevation=20", "--autozoom=0", "--rt_realism=combined"],
            extra={"OPENRC_RT_TERRAIN": "clipmap", "OPENRC_RT_HORIZON": "on",
                   "OPENRC_RT_FLY_SEAM": moving, "OPENRC_RT_TERRAIN_EDGES": edges})
    options = {"lit": ["--rt_realism=lit"], "raw": ["--rt_debug_flags=712", "--rt_field=on"],
               "filtered": ["--rt_realism=diffuse"]}
    options["three"] = options["rotated"] = options["filtered"] + ["--rt_samples=4", "--rt_ambient=3"]
    for ao in ("on", "off"):
        for arm, flags in options.items():
            setting = {"OPENRC_RT_ARM": arm, "OPENRC_RT_SSAO": ao, "OPENRC_RT_QUAD_AZIMUTH": str(int(arm == "rotated"))}
            if arm != "lit":
                setting["OPENRC_RT_TAPE"] = (out / ("lit-" + ao) / "flight.orfl").as_posix()
            ok = run(arm + "-" + ao, REALISM / "wing_light_probe.gd",
                     FLIGHT + ["--t=0", "--physics-backend=gdscript_reference", "--weather=calm", "--view=chase"] + flags,
                     extra=setting, required=["V1 flight 841 frames"])
            if not ok and arm == "lit":
                break
    failed = [name for name, row in results.items() if not row["passed"]]
    return {"editor": build["sha256"], "device": device["adapter"], "checks": list(results), "failed": failed}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path, help="work directory of a completed RT_REALISM=1 editor build")
    raise SystemExit(submit(parser.parse_args().build.resolve(strict=True)))
