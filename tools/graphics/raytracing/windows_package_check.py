"""C.1 checks on an isolated Windows queue desktop. The validation layer never ships."""
import ctypes
import json
import os
from pathlib import Path
import sys
from unittest.mock import patch
from zipfile import ZipFile

from tools.godot.run_checked import run_checked
from tools.graphics.raytracing import package_windows as rt
from tools.graphics.raytracing.windows_wing import DISPLAY, RESEARCH
from tools.release.manifest import file_info, read_json, require
from tools.testqueue.common import write_json

# KhronosGroup/Vulkan-ValidationLayers 0f428195cb9611e92f0f46905d2b005fef7089f8
LAYER_SHA = "c0ff4e9311af5d15d8d19152d2d4e5cdc1da6895a2f3684c7ca9cc352826e9d6"
LAYER = "VK_LAYER_KHRONOS_validation"
STIK = "jensen-das-ugly-stik-60"


def check_layer(path):
    require(file_info(path)["sha256"] == LAYER_SHA, "unexpected Windows validation layer archive")


def check_sync(log):
    # Require a positive report from the layer. The launch settings alone prove nothing.
    banner = log.partition("Current Validation Enabled:")[2]
    enabled = []
    for line in banner.splitlines()[1:]:
        entry = line.strip()
        if not entry.startswith("- "):
            break
        enabled.append(entry[2:])
    require("Synchronization" in enabled, "missing Vulkan synchronization validation confirmation")
    for line in log.splitlines():
        if any(code in line for code in ("SYNC-HAZARD", "Validation Error", "VUID-")):
            raise ValueError(f"Vulkan validation failed: {line[:240]}")


def checked(folder, name, command, settings):
    profile = folder / "profile"
    profile.mkdir(parents=True)
    env = rt.export_environment({})
    env = {k: v for k, v in env.items() if not k.startswith("VK_")}
    env.update(APPDATA=str(profile), LOCALAPPDATA=str(profile), OPENRC_CLUB_PITS_SEED="VQ-RTL")
    with patch.dict(os.environ, {**env, **settings}, clear=True):
        check = run_checked(command, folder, timeout=600, label=name)
    require(check["ok"] and check["complete"], f"{name} failed, see {check['log']}")
    return Path(check["log"]).read_text(encoding="utf-8", errors="replace")


def surface_check(editor, layer_zip, folder):
    check_layer(layer_zip)
    layer = folder / "layer"
    with ZipFile(layer_zip) as archive:
        for ext in ("dll", "json"):
            archive.extract("VkLayer_khronos_validation." + ext, layer)
    fixture = RESEARCH / "f2_known_answer"
    result = folder / "result.json"
    validation_log = folder / "validation.log"
    # The loader ignores VK_LAYER_PATH for elevated processes. Drop privilege for
    # this child without registering an SDK or changing the shared worker.
    launcher = []
    if sys.platform == "win32" and ctypes.windll.shell32.IsUserAnAdmin():
        launcher = [sys.executable, "-B", str(Path(__file__).with_name("standard_editor.py"))]
    log = checked(folder, "f2", [
        *launcher, str(editor), "--path", str(fixture), "--audio-driver", "Dummy", *DISPLAY,
        "--script", str(fixture / "f2_fixture.gd"), "--", "--out=" + result.as_posix(), "--surface-validation"],
        dict(VK_LAYER_PATH=str(layer), VK_INSTANCE_LAYERS=LAYER, VK_LAYER_SETTINGS_PATH=str(layer),
             VK_LAYER_VALIDATE_SYNC="1",
             VK_LAYER_REPORT_FLAGS="error,warn,info", VK_LAYER_LOG_FILENAME=str(validation_log),
             VK_LAYER_DEBUG_ACTION="VK_DBG_LAYER_ACTION_LOG_MSG"))
    report = read_json(result)
    require(report["failed"] == 0 and report["passed"] >= 91 and report["profile"] == "surface_validation"
            and report["rendering_method"] == "forward_plus" and report["rendering_driver"] == "vulkan"
            and "NVIDIA" in report["adapter"].upper() and "F2-RESULT" in log, "invalid F2 device result")
    if validation_log.is_file():
        log += "\n" + validation_log.read_text(encoding="utf-8", errors="replace")
    check_sync(log)
    return report["adapter"]


def check_high(status, *, require_aircraft=True):
    device = status["engine_status"]
    admission = status["admission"]
    require(admission["effective_mode"] == "full" and admission["effective_quality"] == "high"
            and status["state"] == "ACTIVE" and status["frames_submitted"] > 0
            and all(status[k] is True for k in ("scene_live", "scene_confirmed", "engine_owns_casters"))
            and (not require_aircraft or status["owns_aircraft"] is True)
            and not status["effect_error"] and not device["engine_error"] and device["debug_flags"] == 0
            and device["active"] is True and device["engine_scene"] is True and device["traced_instances"] > 0
            and [device[k] for k in ("samples", "ambient_samples", "specular_samples")] == [16, 4, 1],
            "expected a confirmed Full High draw with engine ownership")


def capture(exe, folder, high, adapter, receipt):
    png = folder / "club.png"
    display = DISPLAY if high else ["--rendering-method", "gl_compatibility", "--rendering-driver", "opengl3",
                                    "--resolution", "1920x1080", "--single-window"]
    args = ["--engine_shadows", "--rt=settings"] if high else ["--rt=off"]
    log = checked(folder, folder.name, [
        str(exe), *display, "--audio-driver", "Dummy", "--", "--capture", "--t=0", "--view=closeup",
        "--aircraft=" + STIK, "--time-of-day=12:00", "--weather=calm", "--out=" + png.as_posix(), *args],
        {"OPENRC_GRAPHICS_PROFILE": folder.name})
    report = read_json(png.with_suffix(".json"))
    scene = report["visual_evidence"]
    identity = scene["physics_backend"]["identity"]
    kernel = receipt["files"][rt.KERNEL + "/" + rt.KERNEL_DLL]
    require(report["sha256"] == file_info(png)["sha256"] and scene["aircraft"] == STIK
            and scene["camera"]["viewport"] == [1920, 1080] and scene["camera"]["mode"] == "close-up"
            and scene["field_data"]["id"] == "default" and scene["route"] == "physics-fixed" and scene["clock_s"] == 0
            and scene["provenance"]["build"]["commit"] == receipt["source"]["commit"]
            and scene["provenance"]["build"]["variant"] == rt.FEATURE
            and identity["backend"] == "native" and identity["binary_sha256"] == kernel["sha256"],
            "expected native Stik capture on the exported build")
    profiles = [json.loads(line.removeprefix("Graphics profile: ")) for line in log.splitlines()
                if line.startswith("Graphics profile: ")]
    require(len(profiles) == 1 and profiles[0]["active"] == ("high" if high else "standard")
            and report["adapter"] == adapter, "unexpected graphics profile or adapter")
    draws = [json.loads(line.removeprefix("ray_tracing ")) for line in log.splitlines()
             if line.startswith("ray_tracing ")]
    if high:
        require(report["renderer"] == "forward_plus" and "Vulkan " in log and len(draws) == 1,
                "expected one High Vulkan capture")
        check_high(draws[0])
    else:
        require(report["renderer"] == "gl_compatibility" and "OpenGL API " in log and not draws,
                "expected Standard raster")
    return report["sha256"]


def qualify(pair_path, copy, layer_zip, output):
    pair = rt.checked_pair(pair_path)
    receipt = read_json(copy / rt.RECEIPT)
    require(receipt["engine_pair"] == pair, "package and device check need the same pair")
    adapter = surface_check(pair_path.parent / pair["editor"]["path"], layer_zip, output / "f2")
    result = {"adapter": adapter, "validation_sha256": LAYER_SHA, "editor": pair["editor"]["sha256"],
              "manifest": file_info(copy / rt.RECEIPT)["sha256"]}
    for name in ("high", "standard"):
        result[name] = capture(copy / rt.EXE, output / name, name == "high", adapter, receipt)
    rt.verify(copy, pair_path)
    write_json(output / "result.json", result)
    return result
