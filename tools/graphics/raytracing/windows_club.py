"""Fixed B.1, F.1 and short C.2 comparisons inside an exclusive Windows RT partition."""

from __future__ import annotations

from contextlib import contextmanager
from datetime import datetime
import json
import math
import os
from pathlib import Path
import subprocess
import sys

from tools.graphics.raytracing.package_windows import file_info, require
from tools.testqueue.common import write_json

ARMS = ("official_off", "aircraft", "patched_off", "full")
FLIGHT = ["--capture", "--t=0", "--aircraft=jensen-das-ugly-stik-60", "--physics-backend=gdscript_reference",
          "--weather=calm", "--engine_shadows"]
APPROACH = FLIGHT + ["--time-of-day=12:00", "--rt=settings"]
BANK = FLIGHT + ["--time-of-day=08:00", "--rt=settings", "--view=closeup", "--landscape=green_paradise", "--alt=4"]
MARKER = "V1 flight 841 frames"
BANK_MARKER = "V1 flight 121 frames"


@contextmanager
def gpu_log(path: Path):
    # Sample only during timed flights. The queue owns process containment.
    with path.open("xb") as stream:
        monitor = subprocess.Popen(["nvidia-smi", "--query-gpu=name,driver_version,temperature.gpu",
                                    "--format=csv,noheader,nounits", "--loop=1"], stdout=stream,
                                   creationflags=subprocess.CREATE_NO_WINDOW)
        try:
            yield
        finally:
            if monitor.poll() is None:
                monitor.terminate()
            monitor.wait(timeout=10)


def receipt(folder: Path, binary: Path, script: Path, *, timing: bool, marker=MARKER) -> dict:
    """Translate the checked invocation to the same fields the guarded Linux runner records."""
    check_path, = folder.glob("*/report.json")
    check = json.loads(check_path.read_text(encoding="utf-8"))
    command = check["command"]
    require(check["format"] == "openrc-godot-check v1" and check["ok"] and check["complete"]
            and check["process_exit"] == 0 and check["reason"] == "passed" and marker in check["required_text"]
            and command[0] == str(binary) and command[command.index("--script") + 1] == script.as_posix()
            and command[command.index("--") + 1] == "--out=" + (folder / "result.json").as_posix(),
            "Club checked launch mismatch")
    result = dict(step="Windows checked Club flight", engine_sha256=file_info(binary)["sha256"],
                  engine_exit=check["process_exit"], stop_reason="completed", script=script.as_posix(),
                  started_utc=datetime.fromisoformat(check["started_utc"]).strftime("%Y-%m-%dT%H:%M:%SZ"),
                  duration_s=int(check["elapsed_seconds"]), capture_id=check["capture_id"],
                  extra_arguments=" ".join(command[command.index("--single-window"):command.index("--script")]))
    if timing:
        rows = (folder / "gpu.csv").read_text().splitlines()
        require(bool(rows), "missing GPU readings")
        samples = [line.rsplit(", ", 2) for line in rows]
        gpu, driver, _ = samples[0]
        require(all(len(row) == 3 and row[:2] == [gpu, driver] for row in samples), "expected one NVIDIA device")
        # NVIDIA driver 621.40 reports fractional Celsius values on Windows.
        temperatures = [float(row[2]) for row in samples]
        require(all(map(math.isfinite, temperatures)), "invalid GPU temperature")
        result.update(gpu=gpu, driver=driver, gpu_temp_peak_c=max(temperatures))
    return result


def run_club(out: Path, run, editor: Path, realism: Path, display: list[str], *,
             timing_only=False, shadows=False, light=False, ambient=False, bank=False) -> None:
    # The worker verifies both official binaries against app/get-godot.sh.
    # Godot records the running GUI binary, even when started by its console wrapper.
    registered = Path(os.environ["OPENRC_GODOT"])
    official = registered.with_name(registered.name.replace("_console.exe", ".exe"))
    require(official.is_file(), "expected the enrolled Windows engine")
    write_json(out / "official.json", file_info(official))
    failed = []

    def compare(name, reader, folders, filename):
        # Keep independent views available for diagnosis if one comparison fails.
        with (out / name / filename).open("xb") as output:
            flags = ["--ambient"] if name == "ambient" else ["--light"] if name == "light" else []
            if name == "green":
                flags = ["--light", "--bank-terms", str(folders[-1])]
                folders = folders[:-1]
            checked = subprocess.run([sys.executable, "-B", str(realism / reader), *flags, *map(str, folders)], stdout=output)
        if checked.returncode:
            failed.append(name)
        return checked.returncode == 0

    lighting = light or ambient or bank
    marker = BANK_MARKER if bank else MARKER
    if not (timing_only or shadows or lighting) and run("fin", realism / "fin_noise_probe.gd", ["--capture", "--scripted", "--t=1.5",
        "--aircraft=jensen-das-ugly-stik-60", "--visual_pose=level", "--visual_distance=20",
        "--visual_elevation=20", "--autozoom=0", "--engine_shadows", "--time-of-day=12:00", "--rt=settings"],
        required=["F.1 fin noise 21 frames"]):
        compare("fin", "fin_noise.py", [out / "fin"], "metrics.json")

    script = realism / "club_flight_probe.gd"
    # The standalone ambient timing has its own controls. Combined runs require
    # the preceding pilot or lighting comparison to pass before timing starts.
    timing_ready = ambient and not light
    views = ("pilot", "timing") if timing_only else ("pilot", "chase", "closeup", "timing")
    if shadows:
        views = ("chase", "pilot")
    if lighting:
        views = tuple(name for name, enabled in (("green", bank), ("light", light), ("ambient", ambient)) if enabled)
    for view in views:
        timed = view in ("timing", "ambient")
        if timed and not timing_ready:
            break
        camera = "pilot" if timed or lighting else view
        tape = out / camera / "official_off/flight.orfl"
        args = BANK if bank else APPROACH + ["--view=" + camera]
        arms = ARMS[2:] if timed else ARMS
        if lighting:
            fills = ("flat",) if timed else ("flat", "directional")
            arms = tuple(f"{fill}_{mode}" for fill in fills for mode in ("off", "high", "half"))
            if bank:
                arms += ("held",)
            tape = out / view / "flat_off/flight.orfl"
        folders = []
        for label in arms:
            arm = ("patched_off" if label.endswith("_off") else "full") if lighting else label
            name = f"{view}/{label}"
            folder = out / name
            profile = folder / "profile"
            settings = dict(OPENRC_RT_ARM=arm,
                            APPDATA=str(profile), LOCALAPPDATA=str(profile), XDG_DATA_HOME=str(profile))
            if not bank:
                settings["OPENRC_RT_APPROACH"] = "1"
            if shadows:
                settings["OPENRC_RT_SHADOW_REVIEW"] = "1"
            if lighting:
                settings.update(OPENRC_RT_LIGHT_TRIAL=label,
                                OPENRC_RT_DIRECTIONAL_FILL="1" if label.startswith("directional_") else "0")
                if label == "held":
                    settings.update(OPENRC_RT_LIGHT_TRIAL="flat_high", OPENRC_RT_BANK_TERMS="1")
            if folder != tape.parent:
                settings["OPENRC_RT_TAPE"] = tape.as_posix()
            binary = official if arm in ARMS[:2] else editor
            if timed:
                settings.update(OPENRC_RT_TIMING="1", OPENRC_RT_FLIGHT_HOST="1")
                with gpu_log(out / f"{label}.csv"):
                    ok = run(name, script, args, extra=settings, binary=binary, required=[MARKER],
                             display=[*display[:-2], "--disable-vsync", *display[-2:]])
                (out / f"{label}.csv").rename(folder / "gpu.csv")
            else:
                ok = run(name, script, args, extra=settings, binary=binary, required=[marker])
            if ok:
                write_json(folder / "receipt.json", receipt(folder, binary, script, timing=timed, marker=marker))
                folders.append(folder)
            elif folder == tape.parent:
                break
        if len(folders) == len(arms):
            matched = compare(view, "club_cost.py" if timed else "club_compare.py", folders,
                              "cost.json" if timed else "comparison.txt")
            if view in ("pilot", "light"):
                timing_ready = matched
    require(not failed, f"Club comparison failed for {failed}")
