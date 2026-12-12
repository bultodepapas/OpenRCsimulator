"""FW-RGB-19. Synthetic per-tip, maximum-life, full-density Workshop reference."""
import argparse
import csv
import math
from pathlib import Path
import sys
from typing import NamedTuple

LOOP = 3840
LOOKS = ("gold", "silver", "response", "aurora")
SIDES = ("left", "right")


class Packet(NamedTuple):
    look: str
    cycle: int
    side: str
    start: int
    birth: int
    death_limit: int
    offered: int
    finish: str


def spray(run, life):
    return range(0, run, max(12, (life + 7) // 8))


def packets(look, side, cycle):
    first = cycle * LOOP + 1920
    gold = [(first, 120, 96, "gold")]
    silver = [(first, 0, 60, "silver")]
    recipes = {
        "gold": gold,
        "silver": silver,
        "response": gold if side == "left" else [(first + 240, 0, 60, "silver")],
        "aurora": [(first, 240, 120, "cyan/violet"), (first + 240, 240, 120, "rose/amber")],
    }
    for start, run, life, finish in recipes[look]:
        for offset in spray(run, life) if run else (0,):
            birth = start + offset
            yield Packet(look, cycle, side, start, birth, birth + life, 4 if run else 32, finish)


def check(ok, label):
    if not ok:
        raise RuntimeError(label)


def check_schedule():
    # Independently declared landmarks for the four audition copies.
    expected = {
        "gold": [(1920, 2028, 2124, 10)] * 2,
        "silver": [(1920, 1920, 1980, 1)] * 2,
        "response": [(1920, 2028, 2124, 10), (2160, 2160, 2220, 1)],
        "aurora": [(1920, 2385, 2505, 32)] * 2,
    }
    rows = []
    for look in LOOKS:
        for i, side in enumerate(SIDES):
            live = []
            for cycle in (0, 1):
                group = list(packets(look, side, cycle))
                offset = cycle * LOOP
                landmarks = (group[0].birth - offset, group[-1].birth - offset,
                             group[-1].death_limit - offset, len(group))
                check(landmarks == expected[look][i], (look, side, landmarks))
                for p in group:
                    live = [q for q in live if q.death_limit > p.birth]
                    live.append(p)
                    count = sum(q.offered for q in live)
                    check(count <= 32, p)
                    if look == "aurora" and p.birth == offset + 2160:
                        check(count == 32 and live[-2].birth == p.birth - 15, p)
                        check(live[-2].finish != p.finish, p)
                    rows.append((*p, count))
    return rows


def check_phase():
    # Exact phase comparison in 1/4-tick units, including both split boundaries.
    restarts = 0
    for x in range(960 * 4):
        i = min(2, x // (240 * 4))
        local = x - 4 * (0, 240, 480)[i]
        turns = (0, 0.25, 0.50)[i]
        check((local + round(3840 * turns)) % 3840 == x, x)
        restarts += local != x
    check(restarts == 2880, "negative control")
    print("Wave phase matched at 3840/3840 samples. Uncorrected differences", restarts)


def check_art():
    for run, age in ((144, 105), (240, 15)):
        last = spray(run, 120)[-1]
        check(240 - last == age, "transition age")
        print(f"Aurora run {run}, last +{last}, old maximum coverage {(1-age/120)**1.5:.3%}")
    # Initial weights are bounded by one reference head before exposure and bloom.
    for n in (4, 32):
        weights = [1.0, 0.65, 0.5, 0.25] * (n // 4)
        factor = 1 / max(1.0, sum(weights))
        for retained in range(n + 1):
            check(sum(weights[:retained]) * factor <= 1 + 1e-12, "prefix energy")
        print(f"{n} newborns, co-located weight {sum(weights):.2f} -> {sum(weights)*factor:.2f}")
    print("Lag at 25 m/s after 120 ms, k=1/8/20, metres",
          *(round(25 * (0.12 + math.expm1(-k * 0.12) / k), 3) for k in (1, 8, 20)))


def compare_trace(path, rows):
    """Compare only unrestricted, pre-LOD, per-packet audit output."""
    fields = Packet._fields[:5]
    expected = {row[:5]: row[6] for row in rows}
    seen = set()
    issues = []
    with path.open(newline="", encoding="utf-8-sig") as stream:
        data = csv.DictReader(stream, strict=True)
        header = data.fieldnames or ()
        if len(header) != len(set(header)) or not set((*fields, "offered")) <= set(header):
            raise ValueError("Need unique columns including " + ", ".join((*fields, "offered")))
        for row in data:
            if None in row or None in row.values():
                raise ValueError(f"Malformed CSV row at line {data.line_num}")
            key = (row["look"], int(row["cycle"]), row["side"], int(row["start"]), int(row["birth"]))
            if key in seen:
                issues.append(f"duplicate {key}")
            elif key not in expected:
                issues.append(f"unexpected {key}")
            elif int(row["offered"]) != expected[key]:
                issues.append(f"wrong offer {key}, expected {expected[key]}, got {row['offered']}")
            seen.add(key)
    issues.extend(f"missing {key}" for key in expected if key not in seen)
    if issues:
        raise ValueError(f"{len(issues)} schedule differences\n" + "\n".join(issues[:8]))
    print(f"Matched {len(seen)} packet keys and offer counts before LOD")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--csv", action="store_true", help="write only the packet manifest to stdout")
    mode.add_argument("--compare", type=Path, metavar="TRACE.csv", help="check a complete pre-LOD trace")
    args = parser.parse_args()
    rows = check_schedule()
    if args.compare:
        try:
            compare_trace(args.compare, rows)
        except (ValueError, OSError, csv.Error) as error:
            parser.error(str(error))
    elif args.csv:
        out = csv.writer(sys.stdout, lineterminator="\n")
        out.writerow((*Packet._fields, "max_live_after_birth"))
        out.writerows(rows)
    else:
        print(len(rows), "packets across four looks, two sides and two cycles")
        check_phase()
        check_art()


if __name__ == "__main__":
    main()
