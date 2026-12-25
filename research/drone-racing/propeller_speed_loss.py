"""What the 5-inch quad gains by keeping its static thrust at speed, against measured 5-inch propellers.

History: the quad's law until 2026-12-25, quadratic-static-v1, had no advance ratio (now quadratic-advance-v1). UIUC measured how thrust (CT) and power (CP) of two
5-inch propellers fall with J = V / (n D). This script applies that fall to the quad's own thrust, torque, motor,
battery, drag and mass data, outside the app, and prints full-throttle results with and without it.

python3 research/drone-racing/propeller_speed_loss.py
"""
import json
import math
from pathlib import Path

QUAD = Path(__file__).resolve().parents[2] / "app/data/multirotors/openrc-fpv5-x1.json"
RHO, G = 1.225, 9.80665

# UIUC Propeller Data Site, volume 2, (J, CT, CP). The first row is the static run at the closest speed.
# da4052_5x3.75_3b_1209ga_7044.txt and _static_1204ga.txt (7,044 rpm)
THREE_BLADE_375 = (
    (0.0, 0.1493, 0.0945), (0.163097, 0.138983, 0.086010), (0.245034, 0.127197, 0.082916),
    (0.324629, 0.111209, 0.078225), (0.405593, 0.091878, 0.070561), (0.489270, 0.070332, 0.060442),
    (0.570686, 0.047589, 0.048207), (0.655440, 0.023410, 0.034044), (0.732235, 0.000664, 0.019256),
    (0.777614, -0.012399, 0.010343))
# da4002_5x4.92_1195ga_6041.txt, _1196ga_6067.txt and _static_1190ga.txt (about 6,050 rpm)
TWO_BLADE_492 = (
    (0.0, 0.1485, 0.1475), (0.192570, 0.141315, 0.143399), (0.331375, 0.130534, 0.133014),
    (0.478101, 0.120887, 0.123772), (0.621995, 0.103347, 0.109819), (0.756603, 0.080870, 0.094324),
    (0.852311, 0.062320, 0.080670), (0.952699, 0.042950, 0.064775), (1.044260, 0.022781, 0.045801),
    (1.140286, 0.000428, 0.023163), (1.188747, -0.011786, 0.010044))


def interpolate(x: float, table, column: int) -> float:
    for a, b in zip(table, table[1:]):
        if x <= b[0]:
            return a[column] + (b[column] - a[column]) * (x - a[0]) / (b[0] - a[0])
    return table[-1][column]


def zero_thrust(table) -> float:
    a, b = next((a, b) for a, b in zip(table, table[1:]) if b[1] < 0)
    return a[0] + (b[0] - a[0]) * a[1] / (a[1] - b[1])


class Quad:
    """Full-throttle quad; `table` gives the shape of the loss, None keeps the static law of the app."""

    def __init__(self, table=None):
        d = json.loads(QUAD.read_text())
        law, power = d["rotor_law"], d["powertrain"]
        self.kt, self.kq = law["thrust_coefficient"]["value"], law["torque_coefficient"]["value"]
        self.drag, self.ceiling = law["rotor_drag"]["value"], law["max_speed"]["value"]
        self.kv, self.resistance = power["kv"]["value"], power["resistance"]["value"]
        self.idle = power["no_load_current"]["value"]
        self.pack_r, self.pack_v = d["battery"]["resistance"]["value"], d["battery"]["ocv_points"]["value"][-1][1]
        self.areas = d["airframe"]["drag_areas"]["value"]
        self.weight = G * d["provenance"]["derived_diagnostics"]["mass_kg"]
        self.table, self.diameter = table, 5.1 * 0.0254
        # The F5146 is a 5.1 x 4.6 propeller: its zero-thrust J lies between the two measured ones by pitch / diameter.
        low, high = zero_thrust(THREE_BLADE_375), zero_thrust(TWO_BLADE_492)
        self.zero_j = low + (high - low) * (4.6 / 5.1 - 0.75) / (0.984 - 0.75)

    def thrust(self, axial: float) -> tuple[float, float]:
        """One rotor at full throttle with all four on the pack: (rad/s, N)."""
        low, high = 10.0, self.ceiling
        for _ in range(40):
            w = 0.5 * (low + high)
            t = p = 1.0
            if self.table:
                j = max(axial, 0.0) / (w / math.tau * self.diameter) / self.zero_j * zero_thrust(self.table)
                t = interpolate(j, self.table, 1) / self.table[0][1]
                p = interpolate(j, self.table, 2) / self.table[0][2]
            current = self.kq * w * w * p * self.kv + self.idle
            if self.pack_v - 4 * current * self.pack_r - w / self.kv - current * self.resistance > 0:
                low = w
            else:
                high = w
        return w, self.kt * w * w * t

    def _holds_level(self, v: float) -> bool:
        for tilt in range(0, 91):
            s, c = math.sin(math.radians(tilt)), math.cos(math.radians(tilt))
            w, t = self.thrust(v * s)
            plane = 4 * self.drag * w * v * c + 0.5 * RHO * (v * c) ** 2 * self.areas[0]
            normal = 4 * t - 0.5 * RHO * (v * s) ** 2 * self.areas[2]
            if normal * c + plane * s >= self.weight and normal * s >= plane * c:
                return True
        return False

    def _climbs(self, v: float) -> bool:
        return 4 * self.thrust(v)[1] > self.weight + 0.5 * RHO * v * v * self.areas[2]

    @staticmethod
    def _limit(holds) -> float:
        low, high = 1.0, 150.0
        while high - low > 0.1:
            middle = 0.5 * (low + high)
            low, high = (middle, high) if holds(middle) else (low, middle)
        return low

    def top_speed(self) -> float:
        return self._limit(self._holds_level)

    def top_climb(self) -> float:
        return self._limit(self._climbs)


def main() -> None:
    print("thrust / weight at full throttle, air along the rotor axis, and top speeds in m/s")
    print("law                          " + "".join(f"{v:7d}" for v in (0, 20, 40, 60)) + "   level   climb")
    for name, table in (("static, the old law", None), ("fall of 5x3.75 three-blade", THREE_BLADE_375),
                        ("fall of 5x4.92 two-blade", TWO_BLADE_492)):
        quad = Quad(table)
        ratios = "".join(f"{4 * quad.thrust(v)[1] / quad.weight:7.1f}" for v in (0, 20, 40, 60))
        print(f"{name:29s}{ratios}  {quad.top_speed():6.1f}  {quad.top_climb():6.1f}")


if __name__ == "__main__":
    main()
