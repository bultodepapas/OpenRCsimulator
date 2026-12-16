"""Pair light omissions at the individual ground rays of the pilot tile."""
import sys

from flight import require
from gear_flight import STRIDE, grouped
from station import approach


def main(producer, host, asset, device, tape):
    ticks = (0, 2162, 2163, 2164)
    frames = approach(producer, "west", tape, extra=ticks)
    rows = {int(r.split()[1]): r for r in frames if r.startswith("STIKW1 ") and int(r.split()[1]) in ticks}
    require(tuple(rows) == ticks, "missing receiver controls")
    earlier = {}
    for mode in ("flight-station-aa-5-east", "flight-station-aa-2048-5-east"):
        _, checks, _, _, _ = grouped(host, asset, device, mode, rows, rays=True)
        for tick, group in zip(ticks, range(0, len(checks), STRIDE)):
            for row in checks[group+1:group+STRIDE]:
                part = row["gear"]
                large = "2048" in mode
                require(int(row["map_side"]) == (2048 if large else 1024) and row["ray_rate"] == "8",
                        "unexpected grid for ray audit")
                hit, miss, extra, hidden, crossed, outside, checked, uncertain, reversed_bits = (
                    int(row["ray_"+key]) for key in ("hit", "miss", "extra", "hidden", "crossed", "outside",
                                                       "checked", "uncertain", "reversed"))
                wanted = hit+miss+hidden
                if not tick:
                    if part == "tire_nose":
                        require(outside > 0 and not wanted and not hit, "credited ground outside the fine tile")
                    continue
                if part.startswith("tire_"):
                    require(not outside and hit and 10*hit >= 7*wanted and 5*(extra+crossed) <= wanted,
                            "lost fine tyre control")
                    require(checked > 9*uncertain and reversed_bits > 0, "ray order control ineffective")
                    if not large:
                        earlier[tick, part] = (wanted, hit, extra+crossed)
                    else:
                        prev, found, false = earlier[tick, part]
                        require(wanted == prev and hit > found and extra+crossed < false,
                                "changed tyre reference or lost light grid improvement")
                print("rays", tick, mode, part, "wanted", wanted, "matched", hit,
                      "hidden", hidden, "extra", extra, "crossed", crossed, "outside", outside)


if __name__ == "__main__":
    main(*sys.argv[1:])
