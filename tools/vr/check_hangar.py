"""Render the Hangar add-on in the Linux XR Pilot 01 template on private Monado."""

import argparse
from contextlib import chdir
import json
import os
from pathlib import Path
import re
import shutil
import signal
import sys
import tempfile
import time
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[2]
if __name__ == "__main__":
    sys.path.insert(0, str(ROOT))
from tools.vr import check_monado as monado, check_stereo, hangar_kit


SCREENS = ("home", "compact", "devices", "settings", "flight", "station", "pause", "helicopter", "quad", "car", "boat")
STATIONS = {"station", "helicopter", "quad", "car", "boat"}
SCENE = """[gd_scene format=3]

[ext_resource type="Script" path="res://probe_hangar.gd" id="1"]

[node name="Test" type="Node"]
script = ExtResource("1")
"""


def stage(out, package):
    game = out / "game"
    game.mkdir()
    for path in (package, package.with_name("libopenrc_vr_exit.so")):
        os.link(path, game / path.name)
    digest = hangar_kit.build(out / "addon.zip")
    print(f"Hangar SHA-256 {digest}", flush=True)
    with ZipFile(out / "addon.zip") as archive:
        archive.extractall(game)
    # Export templates ignore --script. Change only the private entry scene.
    (game / "tests").mkdir()
    shutil.copyfile(ROOT / "app/tests/vr_eye_capture.gd", game / "tests/vr_eye_capture.gd")
    shutil.copyfile(ROOT / "tools/vr/probe_hangar.gd", game / "probe_hangar.gd")
    (game / "probe.tscn").write_text(SCENE)
    config = game / "override.cfg"
    config.write_text(config.read_text().replace("app_state/vr_hangar.tscn", "probe.tscn"))
    return game / package.name


def measure_panel(rgb, xr, eye, tag):
    """Measure the quad against the solid surround at Monado Remote's neutral pose."""
    from PIL import Image, ImageChops

    width, height = rgb.size
    p = xr["projections"]["args"][eye]["args"]
    offset = xr["offsets"]["args"][eye]["args"][9]
    scale = 0.8 if tag == "compact" else 1.0
    cx = (1 - p[8] - p[0] * offset / 1.65) * width / 2
    cy = (1 + p[9]) * height / 2
    dx = p[0] * width / 2 * 1.28 * scale / 1.65
    dy = p[5] * height / 2 * 0.72 * scale / 1.65
    expected = (cx - dx, cy - dy, cx + dx, cy + dy)
    if not (0 < cx - dx < cx + dx < width and 0 < cy - dy < cy + dy < height):
        raise ValueError(f"Clipped panel in {tag} eye {eye}")
    pixels = ImageChops.difference(rgb, Image.new("RGB", rgb.size, rgb.getpixel((0, 0))))
    # Keep the shortcut label below the screen out of the vertical sample.
    horizontal = pixels.crop((0, height // 3, width, 2 * height // 3)).getbbox()
    vertical = pixels.crop((round(cx - dx * .8), 0, round(cx - dx * .5), height)).getbbox()
    if not horizontal or not vertical:
        raise ValueError(f"Missing panel in {tag} eye {eye}")
    found = (horizontal[0], vertical[1], horizontal[2], vertical[3])
    if any(abs(a - b) > 2 for a, b in zip(found, expected)):
        raise ValueError(f"Unexpected {tag} eye {eye} edges {found}, expected {expected}")
    return found


def verify(out):
    from PIL import Image, ImageChops

    log, = (out / "check").glob("*/engine.log")
    xr, text = check_stereo.diagnostics(log)
    if not xr["template"] or not xr["use_xr"] or not xr["window_focused"] or xr["view_count"] != 2:
        raise ValueError("Expected a focused, stereo XR export")
    if "Graphics mode: restarting" in text or "XR_ERROR_" in text or text.count("VR_HANGAR started") != 1:
        raise ValueError("Unexpected restart or XR error")
    (start, held), = re.findall(r"^VR_HANGAR_PROBE completed start=(\d+) held=(\d+)$", text, re.M)
    if int(held) <= int(start):
        raise ValueError("Simulation did not advance")
    pid = None
    previous = {}
    results = {}
    for tag in SCREENS:
        edges = []
        pair = sorted((out / "profile").rglob(f"{tag}-*-*.png"))
        if len(pair) != 2:
            raise ValueError(f"Expected one {tag} pair")
        for eye, path in enumerate(pair):
            match = re.fullmatch(rf"{tag}-(\d+)-{eye}\.png", path.name)
            recorded, = re.findall(rf"^VR_PROBE {tag}_eye={eye} .* file=(.+)$", text, re.M)
            if not match or (pid and pid != match[1]) or Path(recorded) != path:
                raise ValueError(f"Mismatched capture for {tag}")
            pid = match[1]
            with Image.open(path) as image:
                if image.format != "PNG" or image.size != tuple(xr["eye_size"]):
                    raise ValueError(f"Wrong eye target for {tag}")
                rgb = image.convert("RGB")
            lo, hi = rgb.convert("L").getextrema()
            if hi - lo < 20 or (eye in previous and not ImageChops.difference(rgb, previous[eye]).getbbox()):
                raise ValueError(f"Blank or stale eye in {tag}")
            if tag not in STATIONS:
                edges.append(measure_panel(rgb, xr, eye, tag))
            previous[eye] = rgb
        if not ImageChops.difference(previous[0], previous[1]).getbbox():
            raise ValueError(f"Identical eyes in {tag}")
        results[tag] = {"images": [p.name for p in pair], "panel_edges_px": edges}
    return results


def run(out, exe, wrapper):
    env = monado.private_environment(out)
    env["OPENRC_VR_HANGAR"] = "1"
    env.pop("OPENRC_SCENERY", None)  # The boat needs the Club lake.
    log = out / "godot.log"
    runner = [sys.executable, ROOT / "tools/godot/run_checked.py", "--timeout", "720",
              "--out-dir", out / "check", "--require-text", "VR_HANGAR_PROBE completed",
              "--require-text", "VR_HANGAR exit running=false", "--", exe, "--display-driver", "x11",
              "--resolution", "1920x1080", "--audio-driver", "Dummy", *hangar_kit.FLAGS.split(), "--log-file", log]
    with tempfile.TemporaryDirectory(dir="/tmp", prefix="vr-xr-") as runtime, chdir(exe.parent):
        with monado.private_remote(out, Path(runtime), env, wrapper) as (display, server):
            with monado.child(runner, out / "checked.log", env, signal.SIGINT) as engine:
                deadline = time.monotonic() + 240
                while not log.is_file() or "VR_HANGAR started" not in log.read_text(errors="replace"):
                    if engine.poll() is not None or time.monotonic() >= deadline:
                        raise RuntimeError(f"Hangar failed to start. See {out}")
                    time.sleep(.1)
                monado.focus_package(monado.private_keyboard(display, server, env), exe)
                if engine.wait(timeout=740):
                    raise RuntimeError(f"Hangar failed. See {out}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", type=Path, required=True)
    parser.add_argument("--wrapper", type=Path, default=Path("/usr/lib/x86_64-linux-gnu/libsocket_wrapper.so"))
    args = parser.parse_args()
    if not Path(os.environ.get("XR_RUNTIME_JSON", "")).is_absolute() or not Path(os.environ["XR_RUNTIME_JSON"]).is_file():
        parser.error("Set XR_RUNTIME_JSON to the absolute path of the private Monado manifest")
    (ROOT / "tmp").mkdir(exist_ok=True)
    out = Path(tempfile.mkdtemp(prefix="vr-hangar-", dir=ROOT / "tmp"))
    print(f"OpenXR evidence in {out}", flush=True)
    exe = stage(out, args.package.resolve(strict=True))
    run(out, exe, args.wrapper.resolve(strict=True))
    result = verify(out)
    (out / "result.json").write_text(json.dumps(result, indent=2) + "\n")
    print("Hangar stereo journey passed", result)


if __name__ == "__main__":
    main()
