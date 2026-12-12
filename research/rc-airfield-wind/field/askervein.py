#!/usr/bin/env python3
"""Exploratory Askervein 10 m mean speedup transfer, A -> AA.

Inputs are the unmodified Wakebench version-1.0 validation file. No production
terrain field is exercised by this small statistical baseline.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import math
from pathlib import Path

import numpy as np

EXPECTED_SHA256 = "3143c40eae2eff7b162bceb5f46680a129fb3cc7bbaabad3160d80c605411086"


def records(path: Path) -> list[dict]:
    raw = path.read_bytes()
    if hashlib.sha256(raw).hexdigest() != EXPECTED_SHA256:
        raise ValueError("Wakebench validation file hash differs from the recorded version")
    rows = list(csv.DictReader(raw.decode("utf-8-sig").splitlines()))
    a_names = {"ASW85", "ASW50", "ASW35", "ASW20", "ASW10", "HT", "ANE10", "ANE20", "ANE40"}
    aa_names = {f"AASW{i}" for i in (10, 20, 30, 40, 50, 60, 70)} | {f"AANE{i}" for i in (10, 20, 30, 40, 50, 60)}
    result = []
    seen = set()
    for row in rows:
        name, sensor = row["Name"].strip(), row["Sensor"].strip()
        if float(row["H(m)"]) != 10.0:
            continue
        if name in a_names and sensor == "AES  gill uvw":
            split = "A"
        elif name in aa_names or name == "CP (FRG_t)":
            split = "AA"
        else:
            continue
        # The same CP sonic appears again in line B: keep the AA occurrence once.
        if name in seen:
            continue
        seen.add(name)
        fsr = float(row["FSR"])
        if fsr <= -998:
            continue
        x, y, z = (float(row[k]) for k in ("X(m)", "Y(m)", "Z(m)"))
        # 043 degree surveyed grid line. Approximate direction of 210-degree inflow.
        along = x * math.sin(math.radians(43)) + y * math.cos(math.radians(43))
        result.append(dict(name=name, sensor=sensor, split=split, x=x, y=y, z=z, along=along, fsr=fsr))
    return result


def features(rows: list[dict]) -> np.ndarray:
    """Elevation and along-transect finite-difference grade; geometry is not speedup.

    One-sided grade at endpoints, chord between nearest neighboring stations elsewhere.
    Fixed 125 m scale corresponds approximately to crest elevation, not a fit parameter.
    """
    order = sorted(range(len(rows)), key=lambda i: rows[i]["along"])
    feats = np.empty((len(rows), 3), dtype=float)
    for j, idx in enumerate(order):
        left = order[max(0, j - 1)]
        right = order[min(len(order) - 1, j + 1)]
        a, b = rows[left], rows[right]
        grade = (b["z"] - a["z"]) / (b["along"] - a["along"])
        feats[idx] = [1.0, rows[idx]["z"] / 125.0, grade]
    return feats


def score(truth: np.ndarray, prediction: np.ndarray) -> dict:
    err = prediction - truth
    return {"rmse_fsr": float(np.sqrt(np.mean(err**2))),
            "mean_error_fsr": float(np.mean(err)),
            "max_abs_error_fsr": float(np.max(np.abs(err)))}


def compare(rows: list[dict]) -> dict:
    train = [r for r in rows if r["split"] == "A"]
    holdout = [r for r in rows if r["split"] == "AA"]
    x_train, x_holdout = features(train), features(holdout)
    y_train = np.array([r["fsr"] for r in train])
    y_holdout = np.array([r["fsr"] for r in holdout])
    coef, _, rank, _ = np.linalg.lstsq(x_train, y_train, rcond=None)
    if rank != 3:
        raise ValueError("training geometry is rank deficient")
    pred = x_holdout @ coef
    return {
        "training_stations": [r["name"] for r in train],
        "holdout_stations": [r["name"] for r in holdout],
        "coefficients_intercept_elevation_grade": coef.tolist(),
        "training_surrogate": score(y_train, x_train @ coef),
        "holdout_flat": score(y_holdout, np.zeros_like(y_holdout)),
        "holdout_surrogate": score(y_holdout, pred),
        "holdout_points": [{"name": r["name"], "observed_fsr": r["fsr"], "predicted_fsr": float(p)} for r, p in zip(holdout, pred)],
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("validation", type=Path)
    args = parser.parse_args()
    print(json.dumps(compare(records(args.validation)), indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
