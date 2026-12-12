#!/usr/bin/env python3
"""Exploratory single-mast band-energy comparison, not a production backend test."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path

import numpy as np
from netCDF4 import Dataset
from scipy.optimize import nnls
from scipy.signal import periodogram

from ou_reference import fit_components

RATE = 10
TRAIN_START_S = 18 * 3600
HOUR_S = 3600
SEGMENT = 120 * RATE
EDGES = ((0.02, 0.1), (0.1, 0.5), (0.5, 2.0))
HEIGHT_M = 4.62
MODE_COUNT = 64
LAMBDA_MIN = 2.0
LAMBDA_MAX = 100.0
COHERENCE_S = 4.0
# One contiguous log-wavelength stratum per group, to keep the fitted model small.
GROUPS = 4


def spectral_energy(samples: np.ndarray) -> np.ndarray:
    """Mean Hann-window periodogram energy: shape (component, segment, sample)."""
    f, pxx = periodogram(samples, fs=RATE, window="hann", detrend="linear", axis=-1)
    df = RATE / SEGMENT
    return np.stack([pxx[..., (f >= lo) & (f < hi)].sum(axis=-1).mean(axis=-1) * df
                     for lo, hi in EDGES], axis=-1)


def read_hour(path: Path, start_s: int = TRAIN_START_S) -> dict:
    with Dataset(path) as data:
        t = np.asarray(data["time"][start_s * RATE:(start_s + HOUR_S) * RATE], dtype=float)
        vals = np.ma.stack([data[f"metek_{axis}"][start_s * RATE:(start_s + HOUR_S) * RATE] for axis in "uvw"], axis=0)
        if vals.shape != (3, HOUR_S * RATE) or not np.all(np.diff(t) == 100):
            raise ValueError("unexpected sample grid")
        vals = np.ma.filled(vals, np.nan).astype(float).reshape(3, -1, SEGMENT)
        good = np.isfinite(vals).all(axis=(0, 2)) & (np.abs(vals) < 50.0).all(axis=(0, 2))
        if good.sum() < 15:
            raise ValueError("fewer than 15 complete 120-second blocks")
        vals = vals[:, good, :]
        mean = np.mean(vals, axis=(1, 2))
        horizontal = math.hypot(mean[0], mean[1])
        if horizontal < 1e-6:
            raise ValueError("mean direction is too uncertain")
        ex, ny = mean[0] / horizontal, mean[1] / horizontal
        rotated = np.stack([ex * vals[0] + ny * vals[1],
                            -ny * vals[0] + ex * vals[1], vals[2]])
        return {"sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                "accepted_segments": np.flatnonzero(good), "mean_east_north_up": mean,
                "speed_mps": horizontal, "direction": np.array([ex, ny]),
                "energy": spectral_energy(rotated)}


def resolve_modes(seed: int, reference_east: float, reference_north: float) -> list[tuple]:
    """Direct Python expression of the existing finite-mode coefficient recipe."""
    state = (seed ^ 1013904223) & 0xffffffff
    if state == 0:
        state = 1831565813

    def uniform() -> float:
        nonlocal state
        state = (state ^ (state << 13)) & 0xffffffff
        state = (state ^ (state >> 17)) & 0xffffffff
        state = (state ^ (state << 5)) & 0xffffffff
        return state / 4294967296.0

    modes = []
    for i in range(MODE_COUNT):
        jitter = uniform() - 0.5
        stratum = max(0.0, min(1.0, (i + 0.5 + 0.75 * jitter) / MODE_COUNT))
        wave = LAMBDA_MIN * (LAMBDA_MAX / LAMBDA_MIN) ** stratum
        k = math.tau / wave
        vertical_share = 0.5 + 0.5 * uniform()
        k_down = k * vertical_share
        k_horizontal = k * math.sqrt(max(0.0, 1.0 - vertical_share * vertical_share))
        angle = math.tau * uniform()
        kn, ke = k_horizontal * math.cos(angle), k_horizontal * math.sin(angle)
        angle = math.tau * uniform()
        an, ae = math.cos(angle), math.sin(angle)
        cross = -ae * kn + an * ke
        amplitude = 2.0 / math.sqrt(MODE_COUNT) / math.hypot(k_down, cross)
        phase = math.tau * uniform()
        sign = -1.0 if uniform() < 0.5 else 1.0
        omega = sign * math.tau / COHERENCE_S * (0.5 + uniform()) - kn * reference_north - ke * reference_east
        modes.append((i // (MODE_COUNT // GROUPS), kn, ke, k_down, an, ae, cross, amplitude, phase, omega))
    return modes


def expected_basis(hour: dict, seeds: range, scale_sets: tuple[np.ndarray, ...] = ()) -> tuple[np.ndarray, list[np.ndarray]]:
    """Basis and realized summed-field spectra. Units (m/s)^2 for rms_mps=1."""
    speed = hour["speed_mps"]
    ex, ny = hour["direction"]
    # Production mode advection uses the speed at the reference 10 m height.
    speed10 = speed * math.log(10 / 0.03) / math.log(HEIGHT_M / 0.03)
    segments = hour["accepted_segments"]
    t = ((segments[:, None] * SEGMENT + np.arange(SEGMENT)) / RATE).ravel()
    out = np.zeros((GROUPS, 3, len(EDGES)))
    realized = [np.zeros((3, len(EDGES))) for _ in scale_sets]
    for seed in seeds:
        group = np.zeros((GROUPS, 3, len(t)))
        for g, kn, ke, kd, an, ae, cross, amp, phase0, omega in resolve_modes(seed, speed10 * ex, speed10 * ny):
            wall = min(1.0, max(0.0, kd * HEIGHT_M / math.tau))
            wall_weight = wall**3 * (10 + wall * (-15 + 6 * wall))
            wall_slope = 30 * wall**2 * (1-wall)**2 * kd / math.tau if 0 < wall < 1 else 0
            vsin, vcos = math.sin(kd * HEIGHT_M), math.cos(kd * HEIGHT_M)
            deriv = wall_slope * vsin + wall_weight * kd * vcos
            horizontal = amp * deriv * np.cos(phase0 + omega * t)
            # Source uses N/E/down. Rotate into measured along/across/up frame.
            east, north = -an, ae
            group[g, 0] += (ex * east + ny * north) * horizontal
            group[g, 1] += (-ny * east + ex * north) * horizontal
            group[g, 2] += -amp * wall_weight * vsin * cross * np.sin(phase0 + omega * t)
        out += spectral_energy(group.reshape(GROUPS, 3, len(segments), SEGMENT))
        for result, scales in zip(realized, scale_sets):
            summed = np.tensordot(np.sqrt(scales), group, axes=1)
            result += spectral_energy(summed.reshape(3, len(segments), SEGMENT))
    return out / len(seeds), [result / len(seeds) for result in realized]


def fit(basis: np.ndarray, target: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Nonnegative spectrum weights, equal relative importance to all nine cells."""
    design = basis.reshape(GROUPS, -1).T
    scale = target.ravel()
    weighted = design / scale[:, None]
    baseline = nnls(weighted.sum(axis=1, keepdims=True), np.ones(len(scale)))[0]
    candidate = nnls(weighted, np.ones(len(scale)))[0]
    return baseline, candidate


def error(predicted: np.ndarray, target: np.ndarray) -> float:
    return float(np.sqrt(np.mean(((predicted - target) / target) ** 2)))


def run(train_path: Path, heldout_path: Path) -> dict:
    train = read_hour(train_path)
    expected_train = "1f931ae8232996e4f9658869df16b602efe10051739778ae28e48eb381218bb5"
    expected_holdout = "6b44c676c5ef47f2489df592d7cfe7a16a0c69642f0de39d480bb0ef0afca22d"
    if train["sha256"] != expected_train:
        raise ValueError("training day SHA-256 mismatch")
    hours = {hour: read_hour(heldout_path, hour * HOUR_S) for hour in range(12, 24)}
    if any(hour["sha256"] != expected_holdout for hour in hours.values()):
        raise ValueError("holdout day SHA-256 mismatch")
    selected_hour = min(hours, key=lambda h: (abs(hours[h]["speed_mps"] - train["speed_mps"]), h))
    heldout = hours[selected_hour]
    fixed_time = hours[18]
    b_train, _ = expected_basis(train, range(100, 116))
    baseline, candidate = fit(b_train, train["energy"])
    ou_params, ou_energy = fit_components(train["energy"], RATE, SEGMENT, EDGES)
    scales = (np.full(GROUPS, baseline[0]), candidate)
    b_holdout, held_realized = expected_basis(heldout, range(200, 216), scales)
    b_fixed, fixed_realized = expected_basis(fixed_time, range(200, 216), scales)
    train_equal = b_train.sum(axis=0) * baseline[0]
    train_weighted = np.tensordot(candidate, b_train, axes=1)
    held_equal = b_holdout.sum(axis=0) * baseline[0]
    held_weighted = np.tensordot(candidate, b_holdout, axes=1)
    return {
        "input_train_sha256": train["sha256"], "input_heldout_sha256": heldout["sha256"],
        "train_start_hour_utc": 18, "holdout_matched_start_hour_utc": selected_hour,
        "training_seeds": list(range(100, 116)), "heldout_seeds": list(range(200, 216)),
        "height_m": HEIGHT_M, "mode_count": MODE_COUNT, "wavelength_bounds_m": [LAMBDA_MIN, LAMBDA_MAX],
        "coherence_time_s": COHERENCE_S, "reference_roughness_m": 0.03,
        "holdout_candidate_hours_utc": list(hours),
        "train_accepted_segments": train["accepted_segments"].tolist(),
        "heldout_accepted_segments": heldout["accepted_segments"].tolist(),
        "train_mean_east_north_up_mps": train["mean_east_north_up"].tolist(),
        "heldout_mean_east_north_up_mps": heldout["mean_east_north_up"].tolist(),
        "frequency_bands_hz": EDGES, "components": ["along", "across", "up"],
        "weights_are_variances": True, "equal_variance_scale": baseline.tolist(),
        "ou_variance_m2s2_and_time_s": ou_params.tolist(),
        "ou_expected_band_variance": ou_energy.tolist(),
        "ou_train_relative_rmse": error(ou_energy, train["energy"]),
        "ou_holdout_relative_rmse": error(ou_energy, heldout["energy"]),
        "ou_fixed_18utc_holdout_relative_rmse": error(ou_energy, fixed_time["energy"]),
        "weighted_wavelength_group_scales": candidate.tolist(),
        "train_observed_band_variance": train["energy"].tolist(),
        "train_equal_band_variance": train_equal.tolist(),
        "train_weighted_band_variance": train_weighted.tolist(),
        "holdout_observed_band_variance": heldout["energy"].tolist(),
        "holdout_equal_band_variance": held_equal.tolist(),
        "holdout_weighted_band_variance": held_weighted.tolist(),
        "train_relative_rmse_equal": error(train_equal, train["energy"]),
        "train_relative_rmse_weighted": error(train_weighted, train["energy"]),
        "holdout_relative_rmse_equal": error(held_equal, heldout["energy"]),
        "holdout_relative_rmse_weighted": error(held_weighted, heldout["energy"]),
        "holdout_realized_equal_band_variance": held_realized[0].tolist(),
        "holdout_realized_weighted_band_variance": held_realized[1].tolist(),
        "holdout_realized_relative_rmse_equal": error(held_realized[0], heldout["energy"]),
        "holdout_realized_relative_rmse_weighted": error(held_realized[1], heldout["energy"]),
        "fixed_18utc_holdout_mean_east_north_up_mps": fixed_time["mean_east_north_up"].tolist(),
        "fixed_18utc_holdout_observed_band_variance": fixed_time["energy"].tolist(),
        "fixed_18utc_holdout_relative_rmse_equal": error(b_fixed.sum(axis=0) * baseline[0], fixed_time["energy"]),
        "fixed_18utc_holdout_relative_rmse_weighted": error(np.tensordot(candidate, b_fixed, axes=1), fixed_time["energy"]),
        "fixed_18utc_holdout_realized_equal_band_variance": fixed_realized[0].tolist(),
        "fixed_18utc_holdout_realized_weighted_band_variance": fixed_realized[1].tolist(),
        "fixed_18utc_holdout_realized_relative_rmse_equal": error(fixed_realized[0], fixed_time["energy"]),
        "fixed_18utc_holdout_realized_relative_rmse_weighted": error(fixed_realized[1], fixed_time["energy"]),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("training_day", type=Path)
    parser.add_argument("heldout_day", type=Path)
    args = parser.parse_args()
    print(json.dumps(run(args.training_day, args.heldout_day), indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
