"""V2 Home transitions on the native Stik. Separate first use from 20 warm returns."""
import argparse
import hashlib
import json
from pathlib import Path

from live_cost import percentile_nearest_rank


def transitions(report, receipt):
    shutdown = report["shutdown"]
    rt = shutdown["rt_lifecycle"]
    if (shutdown["audio_released"] is not True or shutdown["preparation_drained"] is not True
            or shutdown["settings_removed"] is not True or shutdown["remaining_playbacks"]):
        raise ValueError("Failed to release application resources")
    flights, home, cycles = rt["flights"], rt["home"], report["cycles"]
    if (receipt["engine_exit"] != 0 or receipt["stop_reason"] != "completed" or report["complete"] is not True
            or rt["ok"] is not True or rt["issues"] or not 21 <= rt["requested"] <= 50
            or not len(cycles) == len(flights) == len(home) - 1 == rt["requested"]):
        raise ValueError("Incomplete transitions or cleanup")
    if (rt["engine_sha256"] != receipt["engine_sha256"] or report["adapter"] != receipt["gpu"]
            or report["viewport_size"] != [1920, 1080] or report["aircraft_id"] != "jensen-das-ugly-stik-60"
            or report["input_mode"] != "keyboard" or report["start_choice"] != "airborne"):
        raise ValueError("Unexpected flight configuration")
    for i, state in enumerate(home):
        if state["released"] is not True or any(state[k] for k in ("active", "enabled", "instances", "table_bytes", "pending")):
            raise ValueError(f"Stale resources at Home {i}")
    backend = flights[0]["backend"]
    rows = []
    for i, (cycle, flight, after) in enumerate(zip(cycles, flights, home[1:]), 1):
        if (cycle["cycle"] != i or backend["backend"] != "native" or flight["backend"] != backend
                or flight["pending"] or not flight["owns"] or not flight["active"] or not flight["rotated"]
                or flight["flags"] != 3389128 or flight["rays"] != [4, 3, 1] or flight["lit"] <= 0):
            raise ValueError(f"Unexpected renderer or backend in flight {i}")
        ready, back = cycle["fly_ready_usec"], cycle["return_first_draw_usec"]
        drawn, settled = ready + flight["ready_to_draw_usec"], ready + flight["ready_to_settled_usec"]
        if not 0 < ready <= drawn <= settled <= cycle["fly_first_draw_usec"] or back <= 0:
            raise ValueError(f"Unordered transition in flight {i}")
        rows.append(dict(ready_us=ready, post_draw_us=drawn, settled_us=settled, home_us=back,
                         lit=flight["lit"], tick_after_settle=cycle["tick_at_first_draw"],
                         flight_video_bytes=flight["memory"]["video"], home_video_bytes=after["memory"]["video"],
                         home_static_bytes=after["memory"]["static"], orphans=after["memory"]["orphans"]))
    return dict(engine=rt["engine_sha256"], backend=backend, gpu=receipt["gpu"], driver=receipt["driver"],
                started=receipt["started_utc"], initial_home=home[0], first=rows[0], warm=rows[1:],
                warm_p95={k: percentile_nearest_rank([r[k] for r in rows[1:]], 95) for k in rows[0] if k.endswith("_us")})


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    root = parser.parse_args().directory
    cycles = (root / "cycles.json").read_bytes()
    result = transitions(json.loads(cycles), json.loads((root / "receipt.json").read_bytes()))
    result["cycles_sha256"] = hashlib.sha256(cycles).hexdigest()
    print(json.dumps(result, indent=2, allow_nan=False))
