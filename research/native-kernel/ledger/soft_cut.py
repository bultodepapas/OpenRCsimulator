"""FWU-61 finite-pack Stik fixture and accepted-endpoint ESC checks."""
from __future__ import annotations

import json
import math
from pathlib import Path

AIRCRAFT = "stik-electric-6s"
CATALOG = Path("data/aircraft/battery/stik_electric_6s_pack.json")
SAMPLES = 4800
SOC = 0.08


def fixture(stock: bytes) -> bytes:
    data = json.loads(stock)
    if data["id"] != AIRCRAFT:
        raise ValueError("expected the finite-pack Stik")
    data["propulsion"]["battery"]["initial_soc"].update(
        value=SOC, source="FWU-61 low-charge measurement fixture")
    return (json.dumps(data, ensure_ascii=False, allow_nan=False, indent=2) + "\n").encode()


def check(row: dict, source: bytes, warmup: int) -> dict:
    """Check the 240 Hz command, threshold crossing, debounce and entire soft ramp."""
    prop = json.loads(source)["propulsion"]
    profile = prop["esc"]["low_voltage_cutoff"]
    if (prop["battery"]["initial_soc"]["value"] != SOC or profile["mode"] != "soft"
            or profile["cell_detection"] != "fixed" or profile["fixed_cells"]["value"] != 6):
        raise ValueError("wrong low-charge pack or supervisor")
    cutoff = 6 * profile["cutoff_per_cell_v"]["value"]
    debounce = 240 * profile["debounce_s"]["value"]
    ramp = 240 * profile["soft_ramp_s"]["value"]
    floor = profile["soft_limit"]["value"]
    if (cutoff, debounce, ramp, floor) != (6 * 3.2, 120, 720, 0.5):
        raise ValueError("unexpected Stik cutoff profile")
    debounce, ramp = int(debounce), int(ramp)
    points = row.get("endpoints")
    if not isinstance(points, list) or len(points) != row["ticks"]:
        raise ValueError("incomplete electrical trace")

    crossing = None
    for tick, point in enumerate(points, warmup + 1):
        if not isinstance(point, dict) or point.get("tick") != tick:
            raise ValueError("nonconsecutive electrical trace")
        for key in ("sensed_v", "cutoff_v", "duty", "effective", "limit", "shaft_w", "motor_a"):
            value = point.get(key)
            if type(value) not in (int, float) or not math.isfinite(value):
                raise ValueError(f"invalid {key} at tick {tick}")
        if point["cutoff_v"] != cutoff or point["sensed_v"] <= 0:
            raise ValueError(f"invalid supervisor voltage at tick {tick}")
        if point["motor_a"] < 0:
            raise ValueError(f"negative motor current at tick {tick}")
        duty = min(1.0, (tick - warmup) / 480)
        if crossing is None and point["sensed_v"] < cutoff:
            if duty < 1:
                raise ValueError("early cutoff before full throttle")
            crossing = tick
            # The crossing is the first low sample. A new limit is held for the next tick.
            cut = crossing + debounce - 1
        phase, limit = "normal", 1.0
        if crossing is not None:
            if tick <= cut and point["sensed_v"] >= cutoff:
                raise ValueError("interrupted low-voltage interval")
            if tick < cut:
                phase = "debounce"
            else:
                phase = "soft_cut"
                limit = 1 - (1 - floor) * min(1.0, (tick - cut) / ramp)
        if point.get("phase") != phase or abs(point["limit"] - limit) > 1e-12:
            raise ValueError(f"incorrect phase or limit at tick {tick}")
        if abs(point["duty"] - duty) > 1e-12 or abs(point["effective"] - min(duty, limit)) > 1e-12:
            raise ValueError(f"incorrect requested or effective duty at tick {tick}")

    if crossing is None or cut + ramp >= warmup + len(points):
        raise ValueError("missing soft cut or incomplete ramp")
    event = points[cut - warmup - 1]
    settled = points[cut + ramp - warmup - 1]
    if event["shaft_w"] <= 0 or settled["shaft_w"] >= event["shaft_w"]:
        raise ValueError("missing shaft power reduction")
    return dict(ticks=len(points), initial_soc=SOC, cutoff_v=cutoff, crossing_tick=crossing,
                cut_tick=cut, cut_sensed_v=event["sensed_v"], cut_shaft_w=event["shaft_w"],
                ramp_end_tick=cut + ramp, ramp_end_duty=settled["effective"], ramp_end_shaft_w=settled["shaft_w"],
                ramp_end_motor_a=settled["motor_a"])
