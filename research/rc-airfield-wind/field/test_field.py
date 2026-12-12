#!/usr/bin/env python3
"""Focused, offline checks for the field comparison and estimator."""
from __future__ import annotations

import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import numpy as np
from netCDF4 import Dataset
from scipy.signal import periodogram

import acquire_splash
import askervein
from mode_probe import perturbation
from ou_reference import estimator_coefficients, predict
from splash_spectra import EDGES, RATE, SEGMENT, read_hour, spectral_energy


class TestField(unittest.TestCase):
    def test_python_modes_match_captured_production_fixture(self):
        # Godot reference, actual production provider: probe_sonic_modes.gd.
        expected = [
            [0.253482165606417, 0.015988241045053808, -0.24425964003136896],
            [-0.01730337715348007, 0.12016260059702666, -0.35293259494263834],
            [0.556698613052498, -0.014606477302543608, 0.04935699429151348],
            [-1.0506871538832603, 0.9858964178628034, 0.12703156055086734],
            [0.5366465970650265, 0.009176724225660404, -0.29285908141306893],
            [0.5785673281422872, 0.12001835680769402, -0.07677385466753345],
        ]
        times = [0.0, 0.1, 7.3, 119.9, 1800.0, 3599.9]
        actual = [perturbation(107, 3.0, 225.0, 0, 0, 4.62, t) for t in times]
        np.testing.assert_allclose(actual, expected, rtol=0, atol=2e-12)

    def test_ou_filtered_expectation_matches_independent_random_segments(self):
        # Sample AR(1), the exact discretization of a stationary OU process.
        n, count, tau, variance = 600, 2000, 2.5, 0.8
        coeff = estimator_coefficients(RATE, n, EDGES)
        expected = predict(coeff, RATE, variance, tau)
        rng = np.random.default_rng(113)
        innovations = rng.normal(size=(count, n))
        a = np.exp(-1.0 / (RATE * tau))
        innovations[:, 0] *= np.sqrt(variance)
        for i in range(1, n):
            innovations[:, i] = a * innovations[:, i-1] + np.sqrt(variance * (1-a*a)) * innovations[:, i]
        freq, power = periodogram(innovations, fs=RATE, window="hann", detrend="linear", axis=-1)
        measured = np.array([power[:, (freq >= lo) & (freq < hi)].sum(axis=-1).mean() * RATE / n for lo, hi in EDGES])
        np.testing.assert_allclose(measured, expected, rtol=0.06, atol=1e-6)

    def test_periodogram_preserves_sine_variance(self):
        t = np.arange(SEGMENT) / RATE
        signal = np.sin(2 * np.pi * t)[None, None, :]
        energy = spectral_energy(signal)[0]
        self.assertAlmostEqual(energy[2], 0.5, places=5)
        self.assertLess(energy[0] + energy[1], 1e-7)

    def test_incomplete_sonic_segments_are_discarded(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "synthetic.nc"
            start = 18 * 3600 * RATE
            size = start + 3600 * RATE
            with Dataset(path, "w") as data:
                data.createDimension("time", size)
                time = data.createVariable("time", "f8", ("time",))
                time[start:] = np.arange(start, size) * 100
                for axis, value in zip("uvw", (2.0, 1.0, 0.0)):
                    wind = data.createVariable(f"metek_{axis}", "f4", ("time",), fill_value=-9999.0)
                    wind[start:] = value
                data["metek_u"][start + SEGMENT + 7] = -9999.0
            hour = read_hour(path)
            self.assertEqual(len(hour["accepted_segments"]), 29)
            self.assertNotIn(1, hour["accepted_segments"])
            np.testing.assert_allclose(hour["mean_east_north_up"], [2, 1, 0])
            with Dataset(path, "a") as data:
                data["time"][start + 100] += 1
            with self.assertRaisesRegex(ValueError, "sample grid"):
                read_hour(path)

    def test_rejects_unrecognized_terrain_dataset(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "unrelated.txt"
            path.write_text("not the Wakebench dataset")
            with self.assertRaisesRegex(ValueError, "hash differs"):
                askervein.records(path)

    def test_range_reader_refuses_unbounded_server_response(self):
        class BadResponse:
            status = 200
            headers = {}
            def __enter__(self): return self
            def __exit__(self, *_): return False
        with patch("acquire_splash.urlopen", return_value=BadResponse()):
            reader = acquire_splash.RangeReader("https://invalid.example", 100)
            with self.assertRaisesRegex(OSError, "byte range"):
                reader.read(10)

    @unittest.skipUnless(os.environ.get("OPENRC_ASKERVEIN_VALIDATION"), "no downloaded Askervein file")
    def test_askervein_measured_transect_and_unique_summit(self):
        rows = askervein.records(Path(os.environ["OPENRC_ASKERVEIN_VALIDATION"]))
        result = askervein.compare(rows)
        self.assertEqual(len(result["training_stations"]), 9)
        self.assertEqual(len(result["holdout_stations"]), 13)
        self.assertEqual(result["holdout_stations"].count("CP (FRG_t)"), 1)
        self.assertAlmostEqual(result["holdout_flat"]["rmse_fsr"], 0.3467568423, places=9)
        self.assertAlmostEqual(result["holdout_surrogate"]["rmse_fsr"], 0.2036476035, places=9)


if __name__ == "__main__":
    unittest.main()
