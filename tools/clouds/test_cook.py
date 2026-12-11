#!/usr/bin/env python3
"""Independent scalar and reproducibility checks for the C++ cloud cook."""
from __future__ import annotations

import hashlib
import math
import os
from pathlib import Path
import random
import struct
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "tools/clouds/cook.cpp"
DIGEST = "93d9fa956cd6ef849e0e5c78e3d8de1a416edd31e0b158c3012b00bb4a305bac"
SIZE = 2048
MASK = 0xFFFFFFFF


def value(x: int, y: int, seed: int) -> float:
    qx = (x * 1597334677) & MASK
    qy = (y * 3812015801) & MASK
    n = ((qx ^ qy ^ ((seed * 2654435761) & MASK)) * 1597334677) & MASK
    return (n >> 8) / 16777216.0


def noise(x: float, y: float, period: int, seed: int) -> float:
    ix, iy = math.floor(x), math.floor(y)
    fx, fy = x - ix, y - iy
    ux = fx**3 * (fx * (fx * 6.0 - 15.0) + 10.0)
    uy = fy**3 * (fy * (fy * 6.0 - 15.0) + 10.0)
    x0, y0 = ix % period, iy % period
    x1, y1 = (x0 + 1) % period, (y0 + 1) % period
    a, b = value(x0, y0, seed), value(x1, y0, seed)
    c, d = value(x0, y1, seed), value(x1, y1, seed)
    top, bottom = a + (b - a) * ux, c + (d - c) * ux
    return top + (bottom - top) * uy


def reference(x: int, y: int) -> tuple[float, float]:
    total = 0.0
    low = 0.0
    for octave in range(5):
        scale = 1 << octave
        total += 0.5 / scale * noise((x + 0.5) * scale / 32.0,
                                     (y + 0.5) * scale / 32.0,
                                     64 * scale, 1253 + octave * 7919)
        if octave == 2:
            low = total
    return total / 0.96875, low


class CookTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.tmp = tempfile.TemporaryDirectory(prefix="openrc-cloud-test-")
        cls.dir = Path(cls.tmp.name)
        cls.exe = cls.dir / ("cook.exe" if os.name == "nt" else "cook")
        cls.output = cls.dir / "tile.rgh"
        subprocess.run([os.environ.get("CXX", "c++"), "-std=c++17", "-O2", "-Wall", "-Wextra", "-Werror",
                        "-pedantic", "-fno-fast-math", "-ffp-contract=off", str(SOURCE), "-o", str(cls.exe)],
                       cwd=ROOT, check=True)
        subprocess.run([str(cls.exe), str(cls.output)], cwd=ROOT, check=True, capture_output=True)
        cls.data = cls.output.read_bytes()

    @classmethod
    def tearDownClass(cls) -> None:
        cls.tmp.cleanup()

    def test_fixed_identity_and_size(self) -> None:
        self.assertEqual(len(self.data), SIZE * SIZE * 4)
        self.assertEqual(hashlib.sha256(self.data).hexdigest(), DIGEST)

    def test_independent_reference_including_edges(self) -> None:
        rng = random.Random(1253)
        points = [(0, 0), (SIZE - 1, SIZE - 1), (0, SIZE - 1), (SIZE - 1, 0)]
        points.extend((rng.randrange(SIZE), rng.randrange(SIZE)) for _ in range(1024))
        for x, y in points:
            actual = struct.unpack_from("<ee", self.data, 4 * (y * SIZE + x))
            expected = reference(x, y)
            for channel in (0, 1):
                self.assertTrue(math.isfinite(actual[channel]))
                self.assertLessEqual(abs(actual[channel] - expected[channel]), 0.0003,
                                     (x, y, channel, actual[channel], expected[channel]))

    def test_unwritable_output_is_failure(self) -> None:
        missing_parent = self.dir / "missing" / "output.rgh"
        result = subprocess.run([str(self.exe), str(missing_parent)], cwd=ROOT, capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(missing_parent.exists())


if __name__ == "__main__":
    unittest.main()
