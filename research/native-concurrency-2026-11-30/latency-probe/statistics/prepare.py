"""Build a value-only Godot project from pinned production files; the checkout is read-only."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil


HERE = Path(__file__).resolve().parent
MANIFEST = json.loads((HERE / "inputs.json").read_text())


def method(source, name):
    match = re.search(r"^(?:static )?func " + name + r"\(.*?(?=\n\n(?:\n|\Z)|\Z)", source, re.M | re.S)
    if not match:
        raise ValueError(f"missing pinned function {name}")
    return match.group(0).rstrip() + "\n"


def between(source, start, stop):
    return source[source.index(start):source.index(stop, source.index(start))]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--upstream", "--repo", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if args.out.exists() and any(args.out.iterdir()):
        parser.error("use a new empty output directory")
    sources = {}
    for path, expected in MANIFEST["sources"].items():
        payload = (args.upstream / path).read_bytes()
        blob = hashlib.sha1(b"blob " + str(len(payload)).encode() + b"\0" + payload).hexdigest()
        if [blob, hashlib.sha256(payload).hexdigest()] != expected:
            raise ValueError(f"source identity mismatch: {path}")
        sources[path] = payload.decode("utf-8")
    args.out.mkdir(parents=True, exist_ok=True)
    for name in ("statistics/aircraft_identity.gd", "statistics/schema.gd", "statistics/reducer.gd"):
        dest = args.out / name
        dest.parent.mkdir(exist_ok=True)
        shutil.copyfile(args.upstream / "app" / name, dest)
    service = sources["app/statistics/service.gd"]
    screen = sources["app/ui/statistics_screen.gd"]
    reducer = sources["app/statistics/reducer.gd"]
    query = method(service, "query")
    call = '.query(data, aircraft_id, period)'
    if query.count(call) != 1:
        raise ValueError("unexpected query shape")
    reduced = query.replace("func query(", "func overview(").replace("_query_cache", "_overview_cache").replace(
        call, '.query(data, aircraft_id, period, "", false, false)')
    header = """extends RefCounted
const AircraftIdentity := preload("res://statistics/aircraft_identity.gd")
var revision: int = 17
var data: Dictionary = {}
var detector: RefCounted
var _active_record: Dictionary = {}
var _aircraft_id := ""
var _dirty := false
var _query_cache: Dictionary = {}
var _overview_cache: Dictionary = {}
var _summary_cache: Dictionary = {}
var _writer: RefCounted
var _durable_tick := 240
var _available := true
"""
    (args.out / "query_owner.gd").write_text("\n".join([header, method(service, "_update_active"), method(service, "_upsert"),
            query, reduced, method(service, "summary")]))
    projected = """extends RefCounted
var _history: Array = []
var _expanded_history_ids: Dictionary = {}
"""
    (args.out / "stock_history.gd").write_text("\n".join([projected, method(screen, "_newest_first_history"),
            method(screen, "_prune_expanded_history_ids"), method(screen, "_history_record_id")]))
    # The candidate reverses only schema-verified primary seq order, after exact production scope predicates.
    # Time the complete validation each time the caller asks for a page on this immutable benchmark snapshot.
    page = """extends RefCounted
const Schema := preload("res://statistics/schema.gd")
const AircraftIdentity := preload("res://statistics/aircraft_identity.gd")
const PAGE_SIZE := 50

static func read(data: Dictionary, aircraft_id: String, period: String, page: int) -> Dictionary:
	var validation := Schema.validate(data)
	if not validation.ok:
		return {ok = false, history = [], errors = validation.errors}
	var resolved_period := period.to_lower()
	if resolved_period == "since_reset": resolved_period = "counters"
	if resolved_period not in ["session", "lifetime", "counters"] or page < 0:
		return {ok = false, history = []}
	var session_id := ""
	var matches := 0
	var rows: Array[Dictionary] = []
"""
    page += between(reducer, "\tvar resolved_session: String = session_id", "\tfor record_value: Variant")
    page += "\tfor index: int in range(data.records.size() - 1, -1, -1):\n\t\tvar record_value: Variant = data.records[index]\n"
    page += between(reducer, "\t\tif typeof(record_value)", "\t\tselected.append(record)")
    page += """		if record.get("kind") == "gap":
			continue
		if matches >= page * PAGE_SIZE:
			rows.append(record.duplicate(true))
			if rows.size() == PAGE_SIZE:
				break
		matches += 1
	return {ok = true, history = rows}
"""
    (args.out / "page.gd").write_text(page)
    (args.out / "project.godot").write_text('config_version=5\n[application]\nconfig/name="Statistics component receipt"\n')
    for filename in ("inputs.json", "harness.gd"):
        shutil.copyfile(HERE / filename, args.out / filename)


if __name__ == "__main__":
    main()
