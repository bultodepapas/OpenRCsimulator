# SPDX-License-Identifier: MIT
"""Compare real OpenRC native helpers without installing a library or running Godot."""
import argparse
import json
import math
from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]


def lake_fixture() -> str:
    lake = json.loads((ROOT / "app/data/fields/lake.json").read_text(encoding="utf-8"))
    n, e = (lake["origin"][k] for k in ("north_m", "east_m"))
    level = lake["water_level_down_m"]
    # Independent evaluation of lake_surface.gd at time zero, at full shore fade.
    polygon = lake["shoreline_offsets_ne_m"]
    for (x, y), (u, v) in zip(polygon, polygon[1:] + polygon[:1]):
        dx, dy = u - x, v - y
        t = max(0., min(1., -(x * dx + y * dy) / (dx * dx + dy * dy)))
        if math.hypot(x + t * dx, y + t * dy) <= lake["waves"]["shore_fade_m"]:
            raise ValueError("center is too close to the shore for this fixture")
    up = 0.
    for wave in lake["waves"]["components"]:
        angle = wave["heading_rad"]
        distance = n * math.cos(angle) + e * math.sin(angle)
        phase = math.tau * distance / wave["wavelength_m"] + wave["phase_rad"]
        up += wave["amplitude_m"] * math.sin(phase)
    values = [n, e, level, level - up]
    for key in ("shoreline_offsets_ne_m", "bank_offsets_ne_m"):
        values.append(len(lake[key]))
        for dn, de in lake[key]:
            values.extend([n + dn, e + de])
    values.append(len(lake["bed_profile"]))
    for pair in lake["bed_profile"]:
        values.extend([pair["inset_m"], pair["depth_m"]])
    return " ".join(map(str, values)) + "\n"


def negative_control(build: list, fixture: str, reason: str, diagnostics: tuple = ()) -> None:
    subprocess.run(build, check=True)
    result = subprocess.run([build[-1]], input=fixture, text=True, capture_output=True)
    expected_stderr = "\n".join((*diagnostics, f"FAIL {reason}"))
    if result.returncode != 1 or result.stderr.strip() != expected_stderr:
        raise SystemExit(f"Unexpected mutation result: {result}")
    print(f"mutation: rejected {reason}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cxx", default="g++")
    parser.add_argument("--sanitize", action="store_true")
    parser.add_argument("--mutation", action="store_true", help="also check arithmetic, traction and drag mutations")
    args = parser.parse_args()
    flags = ["-std=c++17", "-Wall", "-Wextra", "-ffp-contract=off", "-fno-fast-math"]
    if args.sanitize:
        flags += ["-O1", "-g", "-fsanitize=address,undefined", "-fno-sanitize-recover=all",
                  "-fno-omit-frame-pointer", "-no-pie"]
    else:
        flags += ["-O2"]
    fixture = lake_fixture()
    with tempfile.TemporaryDirectory(prefix="one-physics-") as folder:
        exe = Path(folder) / "probe"
        build = [args.cxx, *flags, HERE / "physics_probe.cpp", "-o", exe]
        subprocess.run(build, check=True)
        subprocess.run([exe], input=fixture, text=True, check=True)
        if args.mutation:
            negative_control([*build[:1], "-DNK_MUTATION", *build[1:]], fixture, "wheel arithmetic order")
            # Suppress the tire force upstream of both force and acceleration outputs.
            # Copy only the headers and the test. Never edit production sources in place.
            copy = Path(folder) / "one-engine"
            copy.mkdir()
            for src in ("native-kernel/src", "rc-monster-truck/native/src"):
                target = Path(folder) / src
                target.mkdir(parents=True)
                for header in (HERE.parent / src).glob("*.hpp"):
                    shutil.copyfile(header, target / header.name)
            source = copy / "physics_probe.cpp"
            shutil.copyfile(HERE / source.name, source)
            header = Path(folder) / "native-kernel/src/nk_wheels.hpp"
            original = header.read_text(encoding="utf-8")
            token = "tire = -minf(limit / kSlipReferenceSpeed, mass / relaxation) * slip;"
            if original.count(token) != 1:
                raise ValueError("review changed tire law before updating negative control")
            header.write_text(original.replace(token, "tire = 0.0;"), encoding="utf-8")
            copied_build = [args.cxx, *flags, source, "-o", exe]
            negative_control(copied_build, fixture, "airplane tire force")
            header.write_text(original, encoding="utf-8")
            header = Path(folder) / "native-kernel/src/nk_math.hpp"
            original = header.read_text(encoding="utf-8")
            token = "return (x * x + y * y) + z * z;"
            if original.count(token) != 1:
                raise ValueError("review shared squared speed before updating negative control")
            header.write_text(original.replace(token, "(void)y; return x * x + z * z;"), encoding="utf-8")
            negative_control(copied_build, fixture, "drag load bytes",
                             ("gear load bytes differ", "fuselage load bytes differ"))


if __name__ == "__main__":
    main()
