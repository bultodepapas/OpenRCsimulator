"""Check coverage and reduce paired block totals at their original boundaries."""

import json
import math
import statistics
import sys
from pathlib import Path


ARMS = ("current", "repeat", "precomputed", "charged", "public_current", "copy_on_mutation")
OFFSETS = (0, 1, 5, 2, 4, 3)
PAIRS = {"repeat": "current", "precomputed": "current", "charged": "current", "copy_on_mutation": "public_current"}


def require(valid, message):
    if not valid:
        raise ValueError(message)


def median(values):
    return round(statistics.median(values), 3)


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def reduce_cell(count, cell):
    work = cell["work"]
    expected = {"ticks": 48, "events": 48 * count, "new_events": count, "persistent_events": 46 * count,
                "ended_events": count, "frame_releases": 12}
    require(all(work.get(k) == v for k, v in expected.items()), f"Incorrect work counts for {count}")
    require(len(cell["matched_components"]) == count and len(cell["probe_ids"]) == count,
            f"Missing stock component matches for {count}")
    require(cell["statuses"] == [{"ok": True, "status": "accepted" if count else "duplicate"}] * 48,
            f"Unexpected public status stream for {count}")
    require(len(cell["checkpoint_sha256"]) == 64 and len(cell["report_sha256"]) == 64, "Missing exact-state evidence")
    blocks = cell["blocks"]
    require([b["index"] for b in blocks] == list(range(-2, 12)), "Missing or duplicate warmup/measured blocks")
    for block in blocks:
        require(block["order"] == [ARMS[(block["index"] + offset) % 6] for offset in OFFSETS], "Wrong order")
        durations = block["elapsed_us"]
        require(set(durations) == set(ARMS) and all(math.isfinite(x) and x > 0 for x in durations.values()),
                "Missing or invalid arm duration")
        require(block["preparation_us"] > 0 and block["exact_status_checkpoint_report"] == dict.fromkeys(ARMS, True),
                "Failed preparation or exact comparison")
    measured = [b for b in blocks if b["index"] >= 0]
    pairs = {}
    for arm, baseline in PAIRS.items():
        saved = [b["elapsed_us"][baseline] - b["elapsed_us"][arm] for b in measured]
        percent = [100 * delta / b["elapsed_us"][baseline] for delta, b in zip(saved, measured)]
        pairs[arm] = {"paired_median_us_saved_per_tick": median([x / 48 for x in saved]),
                      "paired_median_percent_saved": median(percent), "faster_blocks": sum(x > 0 for x in saved)}
    aa_abs = sorted(abs(100 * (b["elapsed_us"]["current"] - b["elapsed_us"]["repeat"]) / b["elapsed_us"]["current"])
                    for b in measured)
    aa_p90 = aa_abs[math.ceil(0.90 * len(aa_abs)) - 1]  # Nearest rank, no interpolation.
    candidate = pairs["copy_on_mutation"]
    threshold = max(5.0, aa_p90)
    return {"ticks_per_block": 48, "events_per_block": work["events"],
            "median_us_per_tick": {arm: median([b["elapsed_us"][arm] / 48 for b in measured]) for arm in ARMS},
            "median_separate_preparation_us_per_tick": median([b["preparation_us"] / 48 for b in measured]),
            "pairs": pairs, "aa_abs_p90_percent": round(aa_p90, 3),
            "candidate_exceeds_screen": candidate["paired_median_percent_saved"] > threshold and candidate["faster_blocks"] >= 9}


def main(folder):
    raw = read(folder / "raw.json")
    source = read(folder / "source.json")
    require(raw["format"] == "openrc-x02-component-v1" and not raw["errors"], "Incomplete or failed screen")
    require(raw["candidate_sha256"] == source["candidate_sha256"], "Generated candidate identity differs")
    require(raw["ticks"] == 48 and raw["warmup_blocks"] == 2 and raw["measured_blocks"] == 12, "Unexpected design")
    require(set(raw["cells"]) == {"0", "1", "3"}, "Missing load case")
    require(set(raw["controls"]) == {"gear", "invalid", "digest_mutation", "scope_clear"}
            and all(c["ok"] is True for c in raw["controls"].values()), "Missing or failed control")
    require(raw["controls"]["gear"]["committed_event_ticks"] == [1, 4, 8, 12, 13], "Gear release schedule differs")
    summary = {"format": "openrc-x02-component-summary-v1", "source_commit": source["experiment_commit"],
               "engine_sha256": source["engine_sha256"], "candidate_sha256": raw["candidate_sha256"],
               "scope": "Synthetic workload; production incident-ledger component on hosted Linux; no solver or renderer timing",
               "cells": {k: reduce_cell(int(k), raw["cells"][k]) for k in ("0", "1", "3")}}
    zero_crossed = summary["cells"]["0"]["candidate_exceeds_screen"]
    summary["zero_hull_negative_control_crossed"] = zero_crossed
    summary["copy_candidate_follow_up"] = (not zero_crossed and summary["cells"]["3"]["candidate_exceeds_screen"])
    (folder / "summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    print("X02_SUMMARY " + json.dumps(summary, separators=(",", ":")))
    compact = {k: [[b["index"], b["preparation_us"], *[b["elapsed_us"][a] for a in ARMS]]
                   for b in raw["cells"][k]["blocks"]] for k in ("0", "1", "3")}
    print("X02_RAW_BLOCK_US " + json.dumps({"columns": ["index", "prepare", *ARMS], "cells": compact},
                                            separators=(",", ":")))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
