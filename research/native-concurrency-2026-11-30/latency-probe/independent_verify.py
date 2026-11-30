"""Regenerate the four statistics fixture inputs and outputs without Godot or experiment code.

Run with --expectations before collecting data, or --root EXTRACTED_CAMPAIGN to
check all 36 original/actual receipts. The paired timing reducer has a separate job.
"""

import argparse
from functools import lru_cache
import hashlib
import io
import json
from pathlib import Path
import struct


SOURCE = "6461011b7dee6e0f3fa19c01600baea4a7f312db"
ENGINE = "cafc17a192acf67903910a68aeb3c076c0907a4b"
SIZES = (0, 100, 1000, 10000)
SEED = 731
STAMP = "2026-11-30T00:00:00"
U32 = struct.Struct("<I")
I32 = struct.Struct("<i")
I64 = struct.Struct("<q")
F32 = struct.Struct("<f")
F64 = struct.Struct("<d")


class DictionaryArray(list):
    """Godot Array[Dictionary] carries its element type even when it is empty."""


class MemberName(str):
    """A StringName inserted as a new named dictionary member by GDScript."""


class EmptyPackedStrings:
    """Empty PackedStringArray returned as the schema/reducer error list."""


@lru_cache(maxsize=1024)
def string_bytes(value, tag=4):
    payload = value.encode("utf-8")
    return U32.pack(tag) + U32.pack(len(payload)) + payload + bytes(-len(payload) % 4)


def encode_into(stream, value):
    """Subset of Godot core/io/marshalls.cpp used by these fixture values."""
    write = stream.write
    if isinstance(value, bool):
        write(U32.pack(1))
        write(U32.pack(value))
    elif isinstance(value, int):
        wide = not -(2**31) <= value < 2**31
        write(U32.pack(2 | (int(wide) << 16)))
        write((I64 if wide else I32).pack(value))
    elif isinstance(value, float):
        narrow = F32.pack(value)
        if F32.unpack(narrow)[0] == value:
            write(U32.pack(3))
            write(narrow)
        else:
            write(U32.pack(3 | (1 << 16)))
            write(F64.pack(value))
    elif isinstance(value, MemberName):
        write(string_bytes(value, 21))
    elif isinstance(value, str):
        write(string_bytes(value))
    elif isinstance(value, EmptyPackedStrings):
        write(U32.pack(34))
        write(U32.pack(0))
    elif isinstance(value, dict):
        write(U32.pack(27))
        write(U32.pack(len(value)))
        for key, item in value.items():
            encode_into(stream, key)
            encode_into(stream, item)
    elif isinstance(value, list):
        if isinstance(value, DictionaryArray):
            write(U32.pack(28 | (1 << 16)))
            write(U32.pack(27))
        else:
            write(U32.pack(28))
        write(U32.pack(len(value)))
        for item in value:
            encode_into(stream, item)
    else:
        raise TypeError(type(value))


def encoded_identity(value):
    with io.BytesIO() as stream:
        encode_into(stream, value)
        return stream.tell(), hashlib.sha256(stream.getbuffer()).hexdigest()


def make_flight(index):
    mix = (SEED + 48271 * index) % 2147483647
    aircraft = ("moonrunner-x99", "skywalker-x8", "stock:moonrunner-x99", "jensen-das-ugly-stik-60")
    events = [
        {"type": "fixture-observation", "tick": 240 * index + offset, "sample": offset}
        for offset in range(10)
    ]
    return {
        "kind": "flight", "id": f"flight-{index}", "seq": 2 * index + 1, "end_seq": 2 * index + 2,
        "session_id": "previous" if mix % 3 == 0 else "now", "aircraft_id": aircraft[mix % 4],
        "aircraft_name": "Fixture", "utc": STAMP, "account_epoch": 0, "aircraft_epoch": 0,
        "airborne_seconds": 1.0 + (mix % 3600) / 8, "outcome": "completed", "start_kind": "takeoff",
        "full_stops": 1, "touch_and_go": mix % 2, "failed_landings": 0, "unknown_landings": 0,
        "max_tas_mps": 27.0, "max_groundspeed_mps": 23.0, "complete_observation": True,
        "config_hash": "", "rules_version": "flight-statistics-rules-v3", "ended_utc": STAMP,
        "metadata": {"events": events},
    }


def expected_overview(flights, airborne):
    size = len(flights)
    touches = sum(r["touch_and_go"] for r in flights)
    # This wholesale projection is independently derived for the campaign's closed
    # all-aircraft lifetime cohort. Field order and Variant types are observable in
    # var_to_bytes. It is not a second implementation for arbitrary live stores.
    body = {
        "ok": True, "available": True, "errors": EmptyPackedStrings(),
        "started": size, "completed": size, "airborne_seconds": airborne,
        "average_seconds": airborne / size if size else -1.0, "average_count": size,
        "landings": size + touches, "touch_and_go": touches, "full_stops": size,
        "failed_landings": 0, "unknown_landings": 0, "crashes": 0, "restarts": 0,
        "max_tas_mps": 27.0 if size else -1.0, "max_groundspeed_mps": 23.0 if size else -1.0,
        "landing_rate": 1.0 if size else -1.0, "current_streak": size, "best_streak": size,
        "current_clean_seconds": airborne, "best_clean_seconds": airborne,
        "closed": size, "active": 0, "partial": 0,
        "history_count": size, "history_record_count": size, "history_flight_count": size,
        "history_counts": {"flight": size, "crash": 0, "restart": 0, "gap": 0},
        "history_count_label": "records", "first_history_date": STAMP if size else "",
        "last_history_date": STAMP if size else "", "history_total": size,
        "history_has_more": False, "period_label": "Lifetime history", "aircraft_id": "",
        "period": "lifetime", "session_id": "",
    }
    # The service decorates new keys by named member assignment. Existing string
    # keys such as available keep their original wire type and position.
    for name, value in (("revision", 17), ("has_lifetime_history", bool(flights)),
                        ("tracking_started_utc", STAMP), ("durable_tick", 240), ("save_pending", False)):
        body[MemberName(name)] = value
    return body


def expected_case(size):
    flights = [make_flight(index) for index in range(size)]
    data = {
        "schema_version": 1, "pilot_id": "fixture-pilot", "generation": 0, "sequence": size * 2,
        "tracking_started_utc": STAMP, "current_session": "now",
        "sessions": [
            {"id": "now", "opened_utc": STAMP, "closed_utc": "", "status": "open"},
            {"id": "previous", "opened_utc": STAMP, "closed_utc": STAMP, "status": "closed"},
        ],
        "records": flights,
        "epochs": {"account": 0, "aircraft": {}, "account_utc": STAMP, "aircraft_utc": {}},
        "clean_exit": False, "active_context": {},
    }
    ledger_bytes, ledger_sha = encoded_identity(data)
    # Bare historic aliases match one another; stock-prefixed names belong to a distinct scope.
    selected = [r for r in flights if r["aircraft_id"] in ("moonrunner-x99", "skywalker-x8")]
    selected_time = sum((r["airborne_seconds"] for r in selected), 0.0)
    all_time = sum((r["airborne_seconds"] for r in flights), 0.0)
    home = [selected_time, len(selected), 0, True, all_time, size, size, True]
    # All generated flights complete, and none interrupts another flight's clean streak.
    # The canonical history page is typed, even for zero records. The harness leaves
    # the unused second-page value as its original untyped [] when there is no page.
    first = DictionaryArray(reversed(flights[-50:]))
    second = DictionaryArray(reversed(flights[-100:-50])) if size > 50 else []
    return {
        "ledger_bytes": ledger_bytes, "ledger_sha256": ledger_sha, "home_values": home,
        "home_sha256": encoded_identity(home)[1], "overview_sha256": encoded_identity(expected_overview(flights, all_time))[1],
        "first_page_sha256": encoded_identity(first)[1], "second_page_sha256": encoded_identity(second)[1],
        "first_page_size": len(first), "second_page_size": len(second),
    }


def verify(root, cases):
    expected_names = {
        f"b{block}-n{size}-{role}.json"
        for block in range(1, 4) for size in SIZES for role in ("A1", "A2", "B")
    }
    found_names = {p.name for p in root.glob("b*-n*-*.json") if not p.name.endswith(".process.json")}
    if found_names != expected_names:
        raise ValueError("canonical receipt roster differs")
    for name in sorted(found_names):
        receipt = json.loads((root / name).read_bytes())
        _, size_name, role = name[:-5].split("-")
        size = int(size_name[1:])
        if (receipt["source"]["revision"], receipt["engine"]["hash"], receipt["variant"],
                receipt["flights"], receipt["seed"], receipt["event_details"], receipt["failures"]) != (
                    SOURCE, ENGINE, role, size, SEED, size * 10, []):
            raise ValueError(f"{name} case identity or engine control failure")
        expected = cases[size]
        for key, value in expected.items():
            if receipt.get(key) != value:
                raise ValueError(f"{name} {key}: expected {value!r}, observed {receipt.get(key)!r}")
        if len(receipt["rows"]) != 1:
            raise ValueError(f"{name} actual row count")
        actual = receipt["rows"][0]["actual_sha256"]
        for field, source_key in (("overview", "overview_sha256"), ("first_page", "first_page_sha256"), ("second_page", "second_page_sha256"),
                                  ("home", "home_sha256"), ("home_warm", "home_sha256")):
            if actual[field] != expected[source_key]:
                raise ValueError(f"{name} actual {field} differs from the regenerated bytes")
    return len(expected_names)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--root", type=Path, help="extracted campaign directory")
    group.add_argument("--expectations", action="store_true", help="only produce pre-collection identities")
    args = parser.parse_args()
    cases = {size: expected_case(size) for size in SIZES}
    result = {"source": SOURCE, "engine": ENGINE, "seed": SEED, "cases": cases}
    if args.root is not None:
        result["verified_receipts"] = verify(args.root, cases)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
