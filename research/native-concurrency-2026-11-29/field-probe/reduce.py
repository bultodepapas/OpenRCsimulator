"""Verify the qualified fixture and parse the pinned debugger's single synchronous public-call profile."""
from collections import Counter
from decimal import Decimal
import json
from pathlib import Path
import re
import runpy
import sys

HERE = Path(__file__).resolve().parent
field = runpy.run_path(str(HERE / "prepare_probe.py"))
# The frozen reducer imports its sibling prepare_probe by name. Load this module first on its own path.
sys.path.insert(0, str(field["BASE"]))
startup = runpy.run_path(str(field["BASE"] / "reduce.py"))
check, read, digest = (field[key] for key in ("check", "read", "digest"))
ORDER = field["ORDER"]
ORACLE = "19e39810d6ac0fbbd53cf64d3301caf83553d6256914acd17084e09e75143dde"
WORLD = "ca6a0af1dc1603e0e99c46e1dd3dd12c1f9e079c63dfca2a4c97cfbae18a0e77"
ENGINE = "cafc17a192acf67903910a68aeb3c076c0907a4b"
SESSION = "res://sim/flight_session.gd"
NATIVE = "res://sim/native_stage.gd"
SURF = "res://physics/ground_surfaces.gd"
# Counts refer to this whole isolated setter invocation, not to a generic process-wide profile.
CONTRACT = {
    "field": (SESSION, "set_field", 1),
    "load_table": (SURF, "load_table", 1),
    "validate_table": (SURF, "validate", 1),
    "wheel_build": (SURF, "build", 1),
    "airframe_build": (SURF, "build_airframe", 1),
    "wheel_setter": (SESSION, "@ground_surfaces_setter", 1),
    "airframe_setter": (SESSION, "@airframe_surfaces_setter", 1),
    "hull_rebuild": (SESSION, "_prepare_hull_contact", 1),
    "registry_install": ("res://sim/environment.gd", "install_ground_registry", 1),
    "registry_prepare": ("res://physics/ground_support.gd", "prepare_legacy", 2),
    "refresh": (SESSION, "_refresh_stage_backend", 3),
    "session_prepare": (SESSION, "_prepare_stage_backend", 3),
    "native_prepare": (NATIVE, "prepare", 3),
    "configuration_prepare": ("res://sim/native/native_configuration.gd", "prepare", 3),
    "mirror_check": (NATIVE, "_mirrored_source_error", 3),
    "source_check": (NATIVE, "_source_error", 3),
    "native_install": (NATIVE, "install", 3),
    "native_context": (NATIVE, "tick_context", 3),
    "fresh_admission": (NATIVE, "_load_library", 0),
    "setup": (SESSION, "begin_staged_setup", 0),
    "finish": (SESSION, "finish_staged_setup", 0),
    "lake": (SESSION, "set_lake_context", 0),
    "track": (SESSION, "set_rc_track", 0),
    "world": (SESSION, "set_collision_world", 0),
    "reset": (SESSION, "reset", 0),
    "checkpoint": (SESSION, "checkpoint", 0),
    "flight_tick": (SESSION, "_physics_process", 0),
}
DISJOINT = ("load_table", "wheel_build", "airframe_build", "registry_install", "refresh")
NUMBER = r"[-+]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][-+]?\d+)?"
STATS = re.compile(rf"\s*total:\s*({NUMBER})/-?\d+ %\s+self:\s*({NUMBER})/-?\d+ %\s+tcalls:\s*(\d+)\s*")
IDENTITY = re.compile(r"(\d+):(.*)")
SIGNATURE = re.compile(r"(.+)::(\d+)::([^:\r\n]+)")
ROSTER = {(p, n): (key, count) for key, (p, n, count) in CONTRACT.items()}


def microseconds(value):
    return int((Decimal(value) * 1_000_000).to_integral_value())


def check_nested_times(selected):
    def duration(name):
        return selected[name]["total_us"]

    # Each list names either one nested inclusive child or known disjoint siblings. Never add a child to its parent.
    for parent, children in (
        ("field", ("wheel_setter", "airframe_setter", "load_table", "wheel_build", "airframe_build", "registry_install")),
        ("field", (*DISJOINT, "hull_rebuild")), ("airframe_setter", ("hull_rebuild",)),
        ("load_table", ("validate_table",)), ("refresh", ("session_prepare",)),
        ("session_prepare", ("native_prepare", "native_install", "native_context")),
        ("native_prepare", ("mirror_check", "configuration_prepare")), ("mirror_check", ("source_check",)),
    ):
        check(sum(duration(child) for child in children) <= duration(parent) + 10, "impossible nested profile: " + parent)
    check(duration("registry_prepare") <= duration("wheel_build") + duration("registry_install") + 10,
          "impossible aggregate registry preparation")


def parse_profile(lines, block):
    start = f"OPENRC_FIELD_PROFILE_BEGIN block={block} entry=warm"
    stop = f"OPENRC_FIELD_PROFILE_END block={block} entry=warm"
    markers = [s for s in lines if s.startswith(("OPENRC_FIELD_PROFILE_", "BEGIN PROFILING", "ACCUMULATED:", "FRAME: total:"))]
    check(len(markers) == 4 and markers[:2] == [start, "BEGIN PROFILING"] and markers[3] == stop
          and re.fullmatch(rf"ACCUMULATED: total: {NUMBER}", markers[2]), "missing, repeated or contaminated profile markers")
    first, last = lines.index(start), lines.index(stop)
    check(lines[first + 1:first + 3] == markers[1:3], "profile boundaries differ")
    table = lines[first + 3:last]
    check(len(table) % 2 == 0 and 0 < len(table) // 2 < 32768, "truncated or saturated accumulated profiler table")
    selected = {}
    active = []
    for ordinal in range(len(table) // 2):
        sign = IDENTITY.fullmatch(table[2 * ordinal])
        stats = STATS.fullmatch(table[2 * ordinal + 1])
        check(sign is not None and int(sign[1]) == ordinal and stats is not None, "incomplete profile row " + str(ordinal))
        sig, calls = sign[2], int(stats[3])
        total, own = microseconds(stats[1]), microseconds(stats[2])
        check(0 <= own <= total and (calls != 0 or total == 0), "invalid profile time: " + sig)
        parsed = SIGNATURE.fullmatch(sig)
        if not parsed:
            check(calls == 0, "unidentified active script: " + sig)
            continue
        path, name = parsed[1], parsed[3].rsplit(".", 1)[-1]
        if calls:
            check(path.startswith("res://") and path.endswith(".gd") and not path.endswith("field_driver.gd"),
                  "non-project script or research wrapper inside the setter: " + sig)
            active.append({"signature": sig, "calls": calls, "total_us": total, "self_us": own})
        lookup = ROSTER.get((path, name))
        if lookup is None:
            continue
        key, expected = lookup
        check(key not in selected and calls == expected, "unexpected count or duplicate: " + key + " / " + str(calls))
        selected[key] = {"signature": sig, "calls": calls, "total_us": total, "self_us": own}
    check(selected.keys() == CONTRACT.keys(), "missing profile contracts: " + str(CONTRACT.keys() - selected.keys()))
    check_nested_times(selected)
    return {"total_rows": len(table) // 2, "active_rows": len(active), "active_functions": active, "functions": selected}


def read_checked(root, roster):
    checks = {}
    for report in sorted((root / "checks").glob("*/report.json")):
        data = read(report)
        label, log = data["label"], report.with_name("engine.log")
        check(label not in checks and data["format"] == "openrc-godot-check v1" and data["complete"] is True
              and data["ok"] is True and data["reason"] == "passed" and data["process_exit"] == data["exit_code"] == 0
              and not data["counts"]["error"] and not data["missing_required_text"]
              and data["log_sha256"] == digest(log) and data["log_bytes"] == log.stat().st_size, "invalid check: " + label)
        checks[label] = (data, log)
    check(checks.keys() == roster | {"import", "parse", "native-session"}, "checked-run roster")
    check("--import" in checks["import"][0]["command"] and "--check-only" in checks["parse"][0]["command"]
          and "res://tests/test_native_session.gd" in checks["native-session"][0]["command"], "workflow check inputs")
    return checks


def is_natural(value):
    return type(value) is int and value >= 0


def field_row(raw, arm, entry, field_hash, field_size):
    m = raw["field_measurement"]
    check(m["ok"] is True and m["arm"] == arm and m["worker_drained"] is True
          and m["debugger_available"] is (arm != "plain") and m["capture"] is (entry == "warm" and arm == "profile"),
          "field observer regime")
    times = [m[k] for k in ("activation_us", "public_call_us", "deactivation_us")]
    check(all(is_natural(x) for x in times) and m["public_call_us"] > 0 and m["charged_window_us"] == sum(times)
          and m["charged_window_us"] <= raw["spans_usec"]["set_field"] <= raw["contacts_owner_usec"] <= raw["total_usec"],
          "public wall and fully charged nesting")
    w = m["witness"]
    check(w["ok"] is True and w["replaced_owner"] is True and w["detached_field"] is True and w["tick"] == 0
          and w["sha256"] == field_hash and w["bytes"] == field_size > 0
          and w["bound_identity"] == raw["identity"] and len(w["registry_identity"]) == 64
          and w["wheel_sha256"] == "2b9c5d3ed71af81c29e92168d6953341459b0268e6f56ae6a65c32778857bcc0"
          and w["airframe_sha256"] == "c1aae85f154158c494e797fd70bffb73d0e7a156139de3dfd36789c986ca9458"
          and w["hull_surface_sha256"] == w["airframe_sha256"] and w["hull_points_values"] > 0
          and w["hull_points_values"] % 3 == 0 and re.fullmatch("[0-9a-f]{64}", w["hull_points_sha256"])
          and w["region_ids"] == ["field:runway", "field:helicopter-pad-surface", "field:rough", "__outside__"]
          and w["materials"] == ["maintained_turf", "mown_grass", "long_grass", "long_grass"], "post-field witness")
    check(raw["tape"]["per_tick_context_and_stage_calls"] == [[1, 4]] * 8
          and raw["tape"]["per_tick_integrator_calls_answers_faults"] == [[1, 1, 0]] * 8
          and raw["tape"]["accepted_native_integrated_ticks"] == 8, "eight accepted actual native answers")
    return m


def reduce(root):
    manifest = read(root / "manifest.json")
    install = read(root / "verified-install.json")
    fp, prior = manifest["field_probe"], field["prior"]
    field["check_fixture"]()
    check(manifest["source_commit"] == prior["SOURCE"] and manifest["source_trees"] == prior["TREES"]
          and manifest["zip_sha256"] == prior["ZIP_SHA"] and manifest["upstream_artifact_id"] == prior["ARTIFACT"]
          and fp["fixture_commit"] == field["FIXTURE"] and fp["fixture_sha256"] == field["FROZEN"]
          and fp["process_order"] == list(map(list, ORDER)) and fp["driver_sha256"] == digest(root / "field_driver.gd")
          and (root / "field_driver.gd").read_bytes() == field["driver_source"]().encode("utf-8")
          and install["dll_sha256"] == prior["DLL_SHA"] and install["editor_sha256"] == prior["EDITOR_SHA"],
          "fixture, install, driver or source identity")
    check(fp["workflow_and_harness_sha256"] == {p.relative_to(field["ROOT"]).as_posix(): digest(p)
                                                for p in field["EXPERIMENT_FILES"]}, "experiment source roster or hash")
    check(manifest["input_sha256"] == {p: digest(field["ROOT"] / p) for p in (*prior["DATA"], *field["FIELD_INPUTS"])},
          "fixture input roster or hash")
    folder = root / "runs"
    world = folder / "world.bin"
    field_file = folder / "field.bin"
    field_hash = digest(field_file)
    check(digest(world) == WORLD and world.stat().st_size == 4_987_844, "upstream world bytes")
    roster = {f"block-{block}-{arm}" for block, arms in enumerate(ORDER, 1) for arm in arms}
    expected_files = {"world.bin", "field.bin"} | {label + ".json" for label in roster}
    expected_files |= {f"{label}-{entry}.bin" for label in roster for entry in ("cold", "warm")}
    check({p.name for p in folder.iterdir()} == expected_files, "raw evidence roster")
    checks = read_checked(root, roster)
    profiles, rows = {}, {}
    shared = None
    for block, arms in enumerate(ORDER, 1):
        for arm in arms:
            label = f"block-{block}-{arm}"
            checked, log = checks[label]
            cmd = checked["command"]
            check(("-d" in cmd) is (arm != "plain") and ("--ignore-error-breaks" in cmd) is (arm != "plain")
                  and "--profiling" not in cmd and "--arm=timed" in cmd and "--block=" + str(block) in cmd
                  and checked["max_log_bytes"] == field["LOG_LIMIT"] and "--headless" in cmd and "Dummy" in cmd,
                  "wrong process flags: " + label)
            lines = log.read_text(encoding="utf-8-sig", errors="replace").splitlines()
            if arm == "profile":
                profiles[block] = parse_profile(lines, block)
            else:
                check(not any(l.startswith(("OPENRC_FIELD_PROFILE_", "BEGIN PROFILING", "ACCUMULATED:", "FRAME: total:"))
                              for l in lines), "unexpected control-arm profiling: " + label)
            r = read(folder / (label + ".json"))
            check(r["format"] == "openrc-native-startup-attribution-v1" and r["complete"] is True and not r["partial"]
                  and r["failure"] == "" and r["block"] == block and r["arm"] == "timed" and len(r["cycles"]) == 2
                  and r["os"] == "Windows" and r["architecture"] == "x86_64" and r["display"] == "headless"
                  and r["engine"]["hash"] == ENGINE and r["aircraft"] == "jensen-das-ugly-stik-60"
                  and r["aircraft_sha256"] == manifest["input_sha256"]["app/data/aircraft/jensen_ugly_stik_60.json"]
                  and r["field_id"] == "default" and r["track_empty"] is True and r["seed_value"] == 20261129,
                  "wrong platform, process, fixture or completion: " + label)
            for entry, raw in zip(("cold", "warm"), r["cycles"]):
                payload = startup["check_row"](raw, "timed", entry, folder, label)
                check(raw["oracle"]["sha256"] == ORACLE and len(payload) == 30_788 and raw["world"]["sha256"] == WORLD
                      and raw["world"]["proxies"] == 6139 and raw["world"]["bins"] == 1078, "prior typed flight/world")
                measured = field_row(raw, arm, entry, field_hash, field_file.stat().st_size)
                facts = ([r[k] for k in ("weather", "failure_config", "trim_practice", "lake_identity", "aircraft_path", "engine")],
                         [raw[k] for k in ("identity", "tape", "world", "boundaries")], measured["witness"], payload)
                if shared is None:
                    shared = facts
                check(facts == shared, "state, route, field, flight bytes or ownership differs: " + label)
                rows[block, arm, entry] = raw

    roster_counts = [sorted((r["signature"], r["calls"]) for r in profiles[b]["active_functions"]) for b in (1, 2, 3)]
    check(roster_counts[0] == roster_counts[1] == roster_counts[2], "active script roster or calls changed across profiles")
    results, votes = [], []
    for block in range(1, 4):
        costs = {}
        for arm in ("plain", "debug", "profile"):
            raw = rows[block, arm, "warm"]
            measured = raw["field_measurement"]
            costs[arm] = {k: measured[k] for k in ("public_call_us", "activation_us", "deactivation_us", "charged_window_us")}
            costs[arm].update(field_with_checks_us=raw["spans_usec"]["set_field"], parent_startup_us=raw["total_usec"])
        plain, debug, profiled = [costs[a]["public_call_us"] for a in ("plain", "debug", "profile")]
        within_debug = abs(debug - plain) <= max(15_000, 0.15 * plain)
        within_profile = abs(profiled - debug) <= max(15_000, 0.15 * debug)
        funcs = profiles[block]["functions"]
        parent = funcs["field"]["total_us"]
        parent_match = abs(parent - profiled) <= max(1_000, 0.02 * profiled)
        groups = {k: funcs[k]["total_us"] for k in DISJOINT}
        residue = parent - sum(groups.values())
        # Only these source-disjoint groups share the denominator. Whole-function native/VM timings have print rounding.
        accounting = residue >= -10 and parent > 0
        groups["other_field_work"] = max(0, residue)
        leader = max(groups, key=groups.get)
        usable = within_debug and within_profile and parent_match and accounting
        if usable and leader != "other_field_work" and groups[leader] >= max(25_000, .5 * parent):
            votes.append(leader)
        results.append({"block": block, "warm_arms": costs, "debug_vs_plain_within_band": within_debug,
                        "profile_vs_debug_within_band": within_profile, "profile_parent_matches_public_wall": parent_match,
                        "disjoint_accounting_valid": accounting, "timing_usable": usable, "disjoint_us": groups,
                        "unclamped_residual_us": residue, "longest_group": leader, "profile": profiles[block]})
    winner = next((k for k, count in Counter(votes).items() if count >= 2), None)
    return {"format": "openrc-native-field-profile-v1", "source_commit": prior["SOURCE"],
            "experiment_commit": manifest["experiment_commit"], "run_id": manifest["run_id"], "complete": True,
            "fresh_processes": 9, "entries": 18, "accepted_native_answers": 144, "accepted_native_faults": 0,
            "field_sha256": field_hash, "oracle_sha256": ORACLE, "world_sha256": WORLD,
            "post_field_witness": shared[2], "profiled_blocks": results, "owner_nominated_for_physical_trace": winner,
            "scope": "Hosted Windows editor, headless Dummy audio, same public setter. Source-disjoint groups only. "
                     "Nested function totals overlap. Trace nomination is conditional on matched overhead controls."}


if __name__ == "__main__":
    root = Path(sys.argv[1]).resolve()
    result = reduce(root)
    field["write"](root / "reduction.json", result)
    print(json.dumps({k: result[k] for k in ("entries", "accepted_native_answers", "owner_nominated_for_physical_trace")}))
