"""Pass the reviewed scalar inputs, never the expected results, to the C++ implementation."""
import json
import math
from pathlib import Path
import subprocess
import sys

FIELDS = {
    "M01": ("side_px guard_px radius_m center_m extra_px",
            "old_pitch_m old_index new_pitch_m worst_upper_px"),
    "M06": ("tile_m side_px ribbon_m elevation_deg edges_in_pitch receiver_in_pitch",
            "miss_probability roof_visibility"),
    "M07": ("pitch_m gap_m receiver_slope blocker_slope shift_in_pitch J_diagonal depth_derivative_error_m_px",
            "worst_shift_m observed_delta_m remaining_gap_m condition half_tap_error_m"),
    "M08": ("D16_span_m receiver_code height_m elevation_deg D32F_span_m normalized_depth origin_delta_m",
            "D16_step_m D16_nearest_codes D32F_step_m binary16_of_penultimate_UNORM binary32_delta_m"),
}


def numbers(value):
    if isinstance(value, list):
        for item in value:
            yield from numbers(item)
    elif type(value) in (int, float) and math.isfinite(value):
        yield value
    else:
        raise ValueError(f"invalid number {value}")


def run(executable, path, name):
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    rows = {row["id"]: row for row in data["cases"]}
    if data["schema"] != "openrc.shadow.math.v1" or len(rows) != len(data["cases"]):
        raise ValueError("invalid schema or duplicate vector")
    row = rows[name]
    inputs, outputs = FIELDS[name]
    args = list(numbers([row["input"][key] for key in inputs.split()]))
    expected = list(numbers([row["expected"][key] for key in outputs.split()]))
    tolerance, = numbers(row["abs_tol"])
    if tolerance < 0:
        raise ValueError("negative tolerance")
    values = subprocess.check_output([executable, name, *map(str, args)], text=True, timeout=10)
    observed = list(numbers([float(x) for x in values.split()]))
    if len(expected) != len(observed):
        raise ValueError("wrong result count")
    for target, value in zip(expected, observed):
        if abs(value-target) > (0 if isinstance(target, int) else tolerance):
            raise ValueError(f"{name} expected {target}, got {value}")
    print(name, "PASS", observed)


if __name__ == "__main__":
    run(*sys.argv[1:])
