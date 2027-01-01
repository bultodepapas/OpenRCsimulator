"""X-PERC-9.4c. Measure MSAA or spotter frame intervals on a single Windows development pack."""

from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import os
from pathlib import Path
import re
from unittest.mock import patch

from tools.debug import debugctl
from tools.vr.spotter_timing import timing_summary
from tools.vr import check_moving, windows_focus, windows_simulator as vr


RUNS = {"roll-default": "", "roll-8x": "8"}
TIMING = "spotter-timing"
EYE_SIZE = (1344, 1512)
PROBE = "tools/vr/probe_edition_pack.gd"
SCRIPTS = [PROBE, "app/tests/probe_vr_runtime.gd", "app/tests/vr_eye_capture.gd",
           "app/tests/vr_flight_observations.gd", "app/app_state/vr_flight_timing.gd", "app/tests/test_vr_flight.gd"]


def command(exe: Path, folder: Path) -> list[str]:
    return [os.environ["OPENRC_GODOT"], "--main-pack", str(exe), "--audio-driver", "Dummy",
            "--log-file", str(folder / "motion.log"), "--resolution", "1920x1080", "--xr-mode", "on",
            "--rendering-method", "mobile", "--rendering-driver", "vulkan", "--script", str(vr.ROOT / PROBE),
            "--", "--vr-pilot", "--quick-flight", "--start=runway"]


def trial_folder(out, label, exe, pins):
    folder = out / label
    folder.mkdir()
    inputs = {name: sha256((vr.ROOT / name).read_bytes()).hexdigest() for name in SCRIPTS}
    inputs.update(pack=pins[exe.name], runtime=vr.SHA256, bridge=pins["openrc_vr_exit.dll"])
    vr.common.write_json(folder / "inputs.json", inputs)
    print(f"Starting {label}", flush=True)
    return folder


def capture(exe, folder, manifest, replay, samples):
    timing = samples is None
    profile, simulator = folder / "profile", folder / "simulator"
    profile.mkdir()
    vr._simulator(simulator, EYE_SIZE)
    port = debugctl.free_port()
    env = dict(vr._scene_env(profile), XR_RUNTIME_JSON=str(manifest), SIMXR_AUTOMATION_ONLY="1",
               SIMXR_DATA_DIR=str(simulator), OPENRC_VR_MOTION="1",
               OPENRC_VR_PROBE_BRIDGE=exe.with_name("openrc_vr_exit.dll").as_posix(),
               **windows_focus.bridge_env(profile, port))
    args = command(exe, folder)
    cmd = vr.standard_command(Path(args[0])) + args[1:]
    if timing:
        env["OPENRC_VR_VISIBILITY"] = TIMING
        markers = [m for m in vr.MARKERS if not m.startswith("VR_PROBE eye=")]
        markers.append("VR_PROBE timing ")
    else:
        env.update(OPENRC_VR_VISIBILITY="silhouette", OPENRC_VR_PROBE_MSAA=samples,
                   OPENRC_VR_CAPTURE_EYES="1", OPENRC_VR_CAPTURE_LEAN="1")
        markers = [*vr.MARKERS, "VR_PROBE moving complete tick=0 frames=60"]
    with patch.dict(os.environ, env, clear=True), ThreadPoolExecutor(max_workers=1) as pool:
        flight = pool.submit(vr.run_checked, cmd, folder / "check", timeout=360, required=markers,
                             label="timing" if timing else "roll")
        vr.drive_motion(flight, folder / "motion.log", simulator,
                        focus=lambda log: windows_focus.source_focus(log, profile, port))
        result = flight.result()
    if not result["complete"] or not result["ok"]:
        raise RuntimeError(f"Failed {folder.name}. See {result['log']}")
    text = Path(result["log"]).read_text(encoding="utf-8", errors="replace")
    backend, digest = replay["editor"]["backend"], replay["numeric_sha256"]
    if timing:
        if ("XR_ERROR_" in text or "OpenXR: Failed to end session" in text
                or re.search(r"^VR_PROBE (?:.*_)?eye=", text, re.M)
                or any(profile.rglob("*.png")) or any(simulator.glob("screenshot*"))):
            raise ValueError("OpenXR error or unexpected readback during spotter timing")
        flight = vr.verify_rendered(text, backend, digest, EYE_SIZE)
        return {**flight, "eye_size": list(EYE_SIZE), "modes": timing_summary(text)}
    return vr.verify_flight(text, profile, backend, digest, eye_size=EYE_SIZE)


def time_spotter(exe, out, manifest, replay, pins):
    folder = trial_folder(out, TIMING, exe, pins)
    return capture(exe, folder, manifest, replay, samples=None)


def compare(exe, out, manifest, replay, pins):
    for label, samples in RUNS.items():
        folder = trial_folder(out, label, exe, pins)
        capture(exe, folder, manifest, replay, samples)
    data = check_moving.verify(out / "roll-8x", out / "roll-default")
    if data["msaa"] != {"original": 4, "requested": "8", "active": 8}:
        raise ValueError("Expected default 4x and trial 8x targets")
    return {k: data[k] for k in ("eye_size", "msaa", "msaa_comparison", "silhouette_summary")}
