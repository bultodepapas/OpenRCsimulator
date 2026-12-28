"""Exclusive Windows RT comparisons with a frozen editor and fixed fixtures."""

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
VEHICLES = "rt-vehicles"
CLUB = "rt-club"
CLUB_TIMING = "rt-club-timing"
CLUB_SHADOWS = "rt-club-shadows"
CLUB_LIGHT = "rt-club-light"
CLUB_LIGHT_COST = "rt-club-light-cost"
CLUB_AMBIENT = "rt-club-ambient"
CLUB_BANK = "rt-club-bank"
REGULAR = (CLUB, CLUB_TIMING, CLUB_SHADOWS, CLUB_LIGHT, CLUB_LIGHT_COST, CLUB_AMBIENT, CLUB_BANK)
RESEARCH = ROOT / "research/performance/raytracing"
REALISM = RESEARCH / "realism"
STAGE = RESEARCH / ".wing-editor"
ENGINE = "godot.windows.editor.x86_64.exe"
DISPLAY = ["--rendering-method", "forward_plus", "--rendering-driver", "vulkan", "--resolution",
           "1920x1080", "--single-window", "--max-fps", "60"]
FLIGHT = ["--capture", "--aircraft=jensen-das-ugly-stik-60", "--engine_shadows",
          "--time-of-day=12:00", "--rt=full", "--rt_quality=high"]


def identity(engine: Path, log: str, part: str = PART) -> dict:
    files = sorted((HERE / "patches").glob("*.patch"))
    lock = (HERE / "patches.sha256").read_text(encoding="ascii").splitlines()
    require(lock == [file_info(p)["sha256"] + "  " + p.name for p in files], "regular patches changed")
    if part not in REGULAR:
        names = (REALISM / "series").read_text(encoding="ascii").splitlines()
        require(names and all(re.fullmatch(r"[a-z0-9-]+\.patch", n) for n in names), "invalid research series")
        files += [REALISM / n for n in names]
    hashes = [p.name + ":" + file_info(p)["sha256"] for p in files]
    lines = log.splitlines()
    require(len(lines) >= 4 and f" pin={PIN} target=editor " in lines[0]
            and lines[1] == "patches: " + " ".join(hashes)
            and {"platform=windows", "arch=x86_64", "vulkan=yes", "module_openrc_fireflies_enabled=no"}
            <= set(lines[2].split()) and any(line.startswith("exit=0 end ") for line in lines[3:]),
            "expected a successful editor build matching the selected partition and snapshot")
    digest = file_info(engine)["sha256"]
    require(lines[-1] == "editor_sha256=" + digest, "missing build digest or editor changed since build")
    return {"pin": PIN, "patches": hashes, "sha256": digest, "code": code_hash(engine)}


def submit(build: Path, part: str = PART) -> int:
    require(part in (PART, VEHICLES, *REGULAR), "unknown RT partition")
    require(sys.platform == "win32" and common.enabled(), "requires an enrolled Windows host")
    require(all(p.resolve().drive.upper() in {"F:", "U:", "D:"} for p in (ROOT, build, common.bulk_root())),
            "use a private source checkout, build and queue bulk on an approved data drive")
    log = (build / "build-editor.log").read_text(encoding="ascii")
    editor = build / "godot/bin" / ENGINE
    receipt = identity(editor, log, part)
    STAGE.mkdir()
    try:
        # Keep executable metadata out of the source inventory. Older Windows
        # workers disagree on execute bits between stat(path) and fstat(handle).
        with ZipFile(STAGE / "editor.zip", "x") as archive:
            archive.write(editor, ENGINE)
        common.write_json(STAGE / "receipt.json", {"identity": receipt, "log": log})
        with patch.dict(os.environ, OPENRC_TEST_PART=part):
            # The full matrix includes ten 841-draw flights with readbacks.
            return integration.run("suite", [], ROOT, timeout=3600 if part == VEHICLES else 7200)
    finally:
        shutil.rmtree(STAGE)


def unpack_editor(editor: Path, part: str = PART) -> dict:
    receipt = json.loads((STAGE / "receipt.json").read_text(encoding="utf-8"))
    with ZipFile(STAGE / "editor.zip") as archive:
        require(archive.namelist() == [ENGINE], "unexpected editor archive contents")
        with archive.open(ENGINE) as source, editor.open("xb") as target:
            shutil.copyfileobj(source, target)
    build = identity(editor, receipt["log"], part)
    require(build == receipt["identity"], "editor or patches changed")
    return build


def matched_helicopter_views(out: Path) -> bool:
    pair = []
    for enabled, arm in ((False, "helicopter-off"), (True, "helicopter-on")):
        folder = out / arm
        report = json.loads((folder / "result.json").read_text(encoding="utf-8"))
        engine = report["engine"]
        matches = engine["lights_matched"]
        if not (report["ok"] and report["rt_lights"] is enabled and report["pose"]
                and report["scene_live"] and engine["enabled"] and engine["active"] and engine["engine_scene"]
                and engine["debug_flags"] == 1 and engine["tlas_instances"] > 0
                and matches == report["lights"]["count"] and (matches >= 3 if enabled else matches == 0)
                and report["image_sha256"] == file_info(folder / "helicopter.png")["sha256"]):
            return False
        pair.append((report["aircraft"], report["lighting"], report["pose"], engine["tlas_instances"]))
    return pair[0] == pair[1]


def run_partition(attempt: Path, part: str = PART) -> dict:
    require(part in (PART, VEHICLES, *REGULAR), "unknown RT partition")
    require(sys.platform == "win32" and attempt.resolve().drive.upper() in {"F:", "U:", "D:"}
            and ROOT == attempt.resolve() / "source"
            and Path(os.environ["OPENRC_TESTQUEUE_ATTEMPT_DIR"]).resolve() == attempt.resolve()
            and common.inherited("rendered") and common.inherited("performance"), "expected owned exclusive desktop")
    out = attempt / (CLUB if part in REGULAR else PART)
    out.mkdir()
    editor = attempt / "temp" / ENGINE
    build = unpack_editor(editor, part)
    common.write_json(out / "engine.json", build)
    app = ROOT / "app"
    if part not in REGULAR:
        with (app / "override.cfg").open("x", encoding="ascii") as config:
            config.write("[rendering]\nopenrc/ray_tracing/surface_table_probe=true\n")
    else:
        require(not (app / "override.cfg").exists(), "Club requires the regular project settings")
    env = {k: v for k, v in os.environ.items() if not k.startswith(("OPENRC_RT_", "OPENRC_GRAPHICS_"))}
    env.update(OPENRC_TELEMETRY_DISABLE="1", OPENRC_GRAPHICS_PROFILE="high", OPENRC_CLUB_PITS_SEED="VQ-RTL",
               LOCALAPPDATA=str(attempt / "profile"), OPENRC_NATURAL_LIGHT="on")
    results = {}

    def run(name, script, args=(), *, project=app, extra=None, output="result.json", required=None,
            binary=editor, display=DISPLAY):
        folder = out / name
        folder.mkdir(parents=True)
        command = [str(binary), "--path", str(project), "--audio-driver", "Dummy"]
        if script:
            command += display + ["--script", script.as_posix() if isinstance(script, Path) else script,
                                  "--", "--out=" + (folder / output).as_posix(), *args]
        else:
            command += ["--headless", "--import"]
        with patch.dict(os.environ, {**env, **(extra or {})}, clear=True):
            timeout = 1200 if not script or (part == CLUB_SHADOWS and name.startswith("pilot/")) else 600
            check = run_checked(command, folder, timeout=timeout, label=name, required=required)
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

    def summary():
        failed = [name for name, row in results.items() if not row["passed"]]
        return {"partition": part, "editor": build["sha256"], "device": device["adapter"],
                "checks": list(results), "failed": failed}

    if part in REGULAR:
        from tools.graphics.raytracing.windows_club import run_club
        run_club(out, run, editor, REALISM, DISPLAY, timing_only=part == CLUB_TIMING,
                 shadows=part == CLUB_SHADOWS, bank=part == CLUB_BANK,
                 light=part in (CLUB_LIGHT, CLUB_LIGHT_COST), ambient=part in (CLUB_AMBIENT, CLUB_LIGHT_COST))
        return summary()
    for lamps in ("off", "on"):
        run("helicopter-" + lamps, REALISM / "heli_lamps_probe.gd",
            ["--capture", "--t=0", "--physics-backend=gdscript_reference", "--alt=1.5", "--view=chase",
             "--time-of-day=21:00", "--heli-lights=all", "--rt=full", "--rt_quality=high",
             "--rt_debug_flags=1", "--rt_lights=" + lamps], extra={"OPENRC_RT_LIGHT_REPORT": "1"},
            required=["HX-700 lamp selection confirmed"])
    if results["helicopter-off"]["passed"] and results["helicopter-on"]["passed"] and not matched_helicopter_views(out):
        results["helicopter-on"].update(passed=False, reason="unmatched helicopter views")
        common.write_json(out / "checks.json", results)

    run("strike", REALISM / "prop_strike_probe.gd", FLIGHT + ["--scripted", "--t=1.5", "--visual_pose=level",
        "--visual_distance=5", "--visual_elevation=20", "--autozoom=0"], required=["E.4 prop strike true"])

    if part == VEHICLES:
        return summary()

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
    return summary()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path, help="completed Windows editor work directory")
    group = parser.add_mutually_exclusive_group()
    parser.set_defaults(part=PART)
    group.add_argument("--vehicles", dest="part", action="store_const", const=VEHICLES, help="HX-700 lights and Stik strike")
    group.add_argument("--club", dest="part", action="store_const", const=CLUB, help="regular and official comparisons")
    group.add_argument("--club-light", dest="part", action="store_const", const=CLUB_LIGHT,
                       help="regular editor Off, High and half ambient under flat and directional fill")
    group.add_argument("--club-light-cost", dest="part", action="store_const", const=CLUB_LIGHT_COST,
                       help="run --club-light then --club-ambient in separate processes with one import")
    group.add_argument("--club-bank", dest="part", action="store_const", const=CLUB_BANK,
                       help="Green low-sun bank and held underside lighting isolation on the regular editor")
    group.add_argument("--club-ambient", dest="part", action="store_const", const=CLUB_AMBIENT,
                       help="time regular Off, High and half ambient on one pilot tape without screenshots")
    group.add_argument("--club-shadows", dest="part", action="store_const", const=CLUB_SHADOWS,
                       help="matched chase lighting diagnostics and short blind pilot sequences")
    group.add_argument("--club-timing", dest="part", action="store_const", const=CLUB_TIMING,
                       help="only the matched pilot controls and moving GPU pair after setup")
    args = parser.parse_args()
    raise SystemExit(submit(args.build.resolve(strict=True), args.part))
