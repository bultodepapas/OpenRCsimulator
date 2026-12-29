"""RCV-53 gearbox geometry and straight-line speed calculations. Standard library only."""

import argparse
import json
from dataclasses import dataclass
from math import acos, atan, cos, degrees, hypot, isfinite, pi, radians, sin, sqrt, tan

CENTER = 31.5
ALPHA_N = radians(20)
PITCH_MM = 14
DOGS = 12
ROLLOUT = PITCH_MM * DOGS / 1000
KV = 3000


@dataclass(frozen=True)
class Stage:
    pinion: int
    wheel: int
    normal_module: float
    face: float
    gap: float = 0

    @property
    def ratio(self):
        return self.wheel / self.pinion

    @property
    def module(self):
        return 2 * CENTER / (self.pinion + self.wheel)

    @property
    def beta(self):
        return acos(self.normal_module / self.module)

    @property
    def pressure(self):
        return atan(tan(ALPHA_N) / cos(self.beta))

    def radius(self, n):
        return n * self.module / 2

    def twist(self, n, x):
        # Opposite hands on mating gears, reversed at the mid-plane.
        hand = 1 if n == self.pinion else -1
        return hand * max(0, abs(x) - self.gap / 2) * tan(self.beta) / self.radius(n)

    def profile(self, n):
        """Transverse involute in mm with a simplified radial root transition."""
        r = self.radius(n)
        base = r * cos(self.pressure)
        root = r - 1.25 * self.normal_module
        tip = r + self.normal_module

        def half(rad):
            a = acos(min(1, base / rad))
            # Remove 0.05 mm of transverse tooth thickness per member.
            return (
                pi / (2 * n)
                - 0.025 / r
                + tan(self.pressure)
                - self.pressure
                - (tan(a) - a)
            )

        start = max(root, base)
        flank = [(root, half(start))]
        for i in range(11):
            rad = start + (tip - start) * i / 10
            if rad > root:
                flank.append((rad, half(rad)))
        points = [(p, -a) for p, a in flank] + [(tip, 0)] + flank[::-1]
        return [
            (p * cos(2 * pi * j / n + a), p * sin(2 * pi * j / n + a))
            for j in range(n)
            for p, a in points
        ]

    def describe(self):
        path = sum(
            sqrt(
                (self.radius(n) + self.normal_module) ** 2
                - (self.radius(n) * cos(self.pressure)) ** 2
            )
            for n in (self.pinion, self.wheel)
        ) - CENTER * sin(self.pressure)
        transverse = path / (pi * self.module * cos(self.pressure))
        band = (self.face - self.gap) / 2 if self.gap else self.face
        overlap = band * sin(self.beta) / (pi * self.normal_module)
        return dict(
            pinion=self.pinion,
            wheel=self.wheel,
            ratio=self.ratio,
            normal_module_mm=self.normal_module,
            transverse_module_mm=self.module,
            normal_pressure_deg=degrees(ALPHA_N),
            transverse_pressure_deg=degrees(self.pressure),
            helix_deg=degrees(self.beta),
            width_mm=self.face,
            gap_mm=self.gap,
            band_mm=band,
            contact_transverse=transverse,
            overlap_per_band=overlap,
            total_per_band=transverse + overlap,
            axial_per_tangential_per_band=tan(self.beta),
            pinion_pitch_diameter_mm=2 * self.radius(self.pinion),
            wheel_pitch_diameter_mm=2 * self.radius(self.wheel),
        )


FAST = Stage(16, 81, 0.6, 6.8, 0.8)
FINAL = Stage(18, 72, 0.7, 7.6)
REDUCTION = FAST.ratio * FINAL.ratio


def speeds(rpm, ratio=REDUCTION, slip=0):
    if not (
        isfinite(rpm) and rpm >= 0 and isfinite(ratio) and ratio > 0 and 0 <= slip <= 1
    ):
        raise ValueError(
            "Use a nonnegative rpm magnitude, a positive ratio and slip between 0 and 1"
        )
    belt = rpm / ratio * ROLLOUT / 60
    return dict(
        motor_rpm=rpm,
        ratio=ratio,
        sprocket_rpm=rpm / ratio,
        belt_m_s=belt,
        slip_fraction=slip,
        ground_m_s=belt * (1 - slip),
        ground_km_h=belt * (1 - slip) * 3.6,
    )


def operating_point(rpm, slip=0):
    result = speeds(rpm, slip=slip)
    result.update(
        countershaft_rpm=rpm / FAST.ratio,
        input_mesh_hz=rpm * FAST.pinion / 60,
        output_mesh_hz=rpm / FAST.ratio * FINAL.pinion / 60,
        input_pitch_speed_m_s=2 * pi * FAST.radius(FAST.pinion) / 1000 * rpm / 60,
    )
    return result


def report():
    return dict(
        input=FAST.describe(),
        output=FINAL.describe(),
        total_ratio=REDUCTION,
        centres_mm=CENTER,
        pitch_mm=PITCH_MM,
        pitch_radius_mm=ROLLOUT * 1000 / (2 * pi),
        belt_teeth=DOGS,
        rollout_m=ROLLOUT,
        ideal_no_load=[dict(volts=v, **operating_point(KV * v)) for v in (7.4, 8.4)],
        target_without_slip=operating_point(2 * 60 * REDUCTION / ROLLOUT),
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--rpm",
        type=float,
        help="Loaded motor rpm magnitude, constant speed, both sides equal",
    )
    parser.add_argument(
        "--run",
        nargs=2,
        type=float,
        metavar=("METRES", "SECONDS"),
        help="Timed straight run on the same interval as --rpm",
    )
    args = parser.parse_args()
    result = report() if args.rpm is None else operating_point(args.rpm)
    if args.run:
        distance, seconds = args.run
        if (
            args.rpm is None
            or args.rpm <= 0
            or not all(isfinite(v) and v > 0 for v in args.run)
        ):
            parser.error("--run requires positive rpm, metres and seconds")
        actual = distance / seconds
        result.update(
            ground_m_s=actual,
            ground_km_h=actual * 3.6,
            slip_fraction=1 - actual / result["belt_m_s"],
        )
    elif args.rpm is not None:
        # Shaft speed alone cannot supply a road measurement.
        for key in ("slip_fraction", "ground_m_s", "ground_km_h"):
            del result[key]
    print(json.dumps(result, indent=2, allow_nan=False))
