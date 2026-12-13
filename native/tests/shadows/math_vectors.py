"""Pass the reviewed scalar inputs, never the expected results, to the C++ implementation."""
import json
import math
from pathlib import Path
import subprocess
import sys

FIELDS = {
    "M01": ("side_px guard_px radius_m center_m extra_px",
            "old_pitch_m old_index new_pitch_m worst_upper_px"),
    "M02": ("near_m far_m vertical_fov_deg aspect",
            "center_m radius_m mean_center_radius_m pitch_ratio"),
    "M03": ("elevation_deg height_m diameter_deg half_width_m side_px guard_px receiver_u_m",
            "beam_distance_m radius_m virtual_pitch_m padded_pitch_m padded_to_virtual_ratio blocked_slope_disc"),
    "M04": ("elevation_deg height_m diameter_deg half_span_v_m",
            "D_m half_width_u_m projected_left_m projected_right_m mean_depth_estimator visibility_slope_disc solid_angle_lower_bound"),
    "M05": ("half_angle_deg sphere_radius_m centers_t_rho_m",
            "distance_m old_rho_bound_m"),
    "M06": ("tile_m side_px ribbon_m elevation_deg edges_in_pitch receiver_in_pitch",
            "miss_probability roof_visibility"),
    "M07": ("pitch_m gap_m receiver_slope blocker_slope shift_in_pitch J_diagonal depth_derivative_error_m_px",
            "worst_shift_m observed_delta_m remaining_gap_m condition half_tap_error_m"),
    "M08": ("D16_span_m receiver_code height_m elevation_deg D32F_span_m normalized_depth origin_delta_m",
            "D16_step_m D16_nearest_codes D32F_step_m binary16_of_penultimate_UNORM binary32_delta_m"),
    "M09": ("half_angle_deg center_above_tangent_deg",
            "brighter_fraction dimmer_fraction tangent_relative_to_normal"),
    "M10": ("half_angle_deg powers weights lobe_factors",
            "inner_fraction worst_mask_error mask_bytes_1080p_two_u16"),
    "M11": ("offset umbra penumbra grid u log_677 log_503 spectral_weights luminance",
            "mean_bright_share_dark_share"),
    "M12": ("shutter_s blades phase_unit_rad interval ripple uniform_time_segments",
            "blocked_time blocked_linear_knots blocked_angular_64_256_1024 minimax_endpoint_error"),
    "M13": ("rpm blades fps frames shutter_s duty",
            "mean_min_max_first_amplitude"),
    "M14": ("D16_MiB A radii_m scale_px_per_m tolerance_px aggregate_guard_px world_sides actor_sides baseline",
            "enumerated feasible optimal_sides baseline_loss optimal_loss padded_MiB"),
    "M15": ("frames runs_count_ms serial_stages_count_ms stall_count stall_frames stall_ms normal_ms",
            "difference_p95_vs_p95_difference_ms sum_p95_ms p95_sum_ms p99_ms"),
    "M16": ("n_and_required_wins power_at interim_n",
            "fair_tail power false_positive_any_interim false_positive_ten_independent_11"),
    "M17": ("diameter_deg beam_m strip_half_width_m crop_m spacing_m samples",
            "blocked_center_edge MAE_max_miss_count"),
}


def numbers(value):
    if isinstance(value, dict) and set(value) == {"A", "B"}:
        yield from numbers([value["A"], value["B"]])
    elif isinstance(value, list):
        for item in value:
            yield from numbers(item)
    elif type(value) in (int, float) and math.isfinite(value):
        yield value
    else:
        raise ValueError(f"invalid number {value}")


def unique_fields(pairs):
    fields = dict(pairs)
    if len(fields) != len(pairs):
        raise ValueError("duplicate JSON key")
    return fields


def read_vectors(text):
    data = json.loads(text, object_pairs_hook=unique_fields)
    rows = {row["id"]: row for row in data["cases"]}
    if data["schema"] != "openrc.shadow.math.v1" or len(rows) != len(data["cases"]) or rows.keys() != FIELDS.keys():
        raise ValueError("invalid schema or vector inventory")
    vectors = {}
    for name, row in rows.items():
        inputs, outputs = FIELDS[name]
        args = list(numbers([row["input"][key] for key in inputs.split()]))
        expected = list(numbers([row["expected"][key] for key in outputs.split()]))
        tolerance, = numbers(row["abs_tol"])
        if tolerance < 0:
            raise ValueError("negative tolerance")
        vectors[name] = args, expected, tolerance
    return vectors


def run(executable, path, name):
    args, expected, tolerance = read_vectors(Path(path).read_text(encoding="utf-8"))[name]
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
