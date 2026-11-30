"""Rebuild the fixed experiment roster, exact byte oracles, paired comparisons and allocation decision."""
import collections
import json
from pathlib import Path
import statistics
import sys

from prepare_probe import ARTIFACT, DLL_SHA, EDITOR_SHA, ORDER, SOURCE, ZIP_SHA, check, digest, read, write

OPS = ("admission_control", "begin_staged_setup", "finish_staged_setup", "set_field", "set_lake_context",
       "set_rc_track", "build_collision_world", "set_collision_world", "setup_failures", "setup_out_of_trim",
       "setup_weather", "final_reset", "set_soft_hull_contacts")
CONTACT = OPS[3:11]
TICKS = 8


def natural(value):
    return type(value) is int and value >= 0


def check_row(raw, arm, entry, folder, label):
    check(raw["entry"] == entry and [r["operation"] for r in raw["boundaries"]] == list(OPS), "operation order")
    check(natural(raw["total_usec"]) and 0 < raw["through_reset_usec"] <= raw["total_usec"], "parent clock")
    check(raw["library_checked_before"] is (entry == "warm")
          and raw["library_checked_after_control"] is (entry == "warm" or arm == "admit")
          and raw["library_checked_after_finish"] is True, "unexpected first library admission")
    commit = raw["runway_commit"]
    check(natural(commit["generation_before"]) and commit["generation_after"] == commit["generation_before"] + 1
          and commit["ok"] is True and commit["status"] == "converged" and commit["fallback"] == "none"
          and commit["start_error"] == "", "runway transaction did not commit")
    changes = ("absent", "absent", "installed", "replaced", "replaced", "replaced", "same", "same",
               "same", "same", "removed", "installed", "replaced")
    for op, change, boundary in zip(OPS, changes, raw["boundaries"]):
        expected = "gdscript_reference" if op in ("admission_control", "begin_staged_setup", "setup_weather") else "native"
        reason = "pending configuration requires reset" if op == "setup_weather" else ""
        check((boundary["helper_change"], boundary["backend"], boundary["reason"]) == (change, expected, reason),
              "unexpected Windows native transition: " + op)
    check(raw["identity"]["binary_sha256"] == DLL_SHA and raw["identity"]["backend"] == "native", "binary mismatch")
    spans = raw["spans_usec"]
    if arm == "plain":
        check(spans == {} and "contacts_owner_usec" not in raw and "setup_owner_usec" not in raw, "inner timers on")
    else:
        check(set(spans) == set(OPS) and all(natural(n) for n in spans.values()), "timing roster")
        check(sum(spans[x] for x in CONTACT) <= raw["contacts_owner_usec"] <= raw["total_usec"], "contact nesting")
        check(spans["begin_staged_setup"] + spans["finish_staged_setup"] <= raw["setup_owner_usec"]
              <= raw["total_usec"], "setup nesting")
        check(sum(spans[x] for x in OPS[:-1]) <= raw["through_reset_usec"]
              and raw["through_reset_usec"] + spans["set_soft_hull_contacts"] <= raw["total_usec"], "timer nesting")
    before, after = raw["collision_before"], raw["collision_after"]
    delta = {k: after[k] - before[k] for k in ("hits", "misses", "bypasses")}
    check(delta == {"hits": int(entry == "warm"), "misses": int(entry == "cold"), "bypasses": 0},
          "wrong collision cache regime")
    check(0 < after["entry_bytes"] <= after["budget_bytes"], "collision cache bound")
    teardown = raw["teardown"]
    check(all(teardown[k] is True for k in ("session_gone", "sim_gone", "helper_gone", "clean")), "lifetime check")
    check(teardown["trim"]["staged_worker_active"] is False and teardown["trim"]["managed_owner"] == "",
          "trim worker retained")
    tape = raw["tape"]
    check(tape["accepted"] == tape["input_reads"] == TICKS, "tape incomplete")
    stages = tape["per_tick_context_and_stage_calls"]
    ticks = tape["per_tick_integrator_calls_answers_faults"]
    check(len(ticks) == len(stages) == TICKS and all(len(x) == 2 and x[0] >= 1 and x[1] >= 4 for x in stages),
          "native stage coverage")
    check(all(len(x) == 3 and all(natural(i) for i in x) and x[1] <= x[0] <= 1 and x[2] == 0 for x in ticks)
          and sum(x[1] for x in ticks) == tape["accepted_native_integrated_ticks"], "native integrate_tick coverage")
    path = folder / (label + "-" + entry + ".bin")
    oracle = raw["oracle"]
    check(oracle["file"] == path.name and oracle["sha256"] == digest(path) and path.stat().st_size == oracle["bytes"]
          and oracle["checkpoints"] == TICKS + 1 and oracle["bytes"] > 0, "oracle integrity")
    check(raw["world"]["bytes"] == (folder / "world.bin").stat().st_size and raw["world"]["proxies"] > 0
          and raw["world"]["bins"] > 0 and bool(raw["world"]["identity"]), "actual world")
    return path.read_bytes()


def reduce(root):
    manifest, install = read(root / "manifest.json"), read(root / "verified-install.json")
    check(manifest["source_commit"] == SOURCE and manifest["zip_sha256"] == ZIP_SHA and
          manifest["upstream_artifact_id"] == ARTIFACT and manifest["process_order"] == list(map(list, ORDER)),
          "wrong manifest")
    check(install["dll_sha256"] == DLL_SHA and install["editor_sha256"] == EDITOR_SHA, "installed hashes")
    folder = root / "runs"
    world_sha = digest(folder / "world.bin")
    roster = {f"block-{block}-{arm}" for block, arms in enumerate(ORDER, 1) for arm in arms}
    check({p.stem for p in folder.glob("*.json")} == roster, "missing or extra processes")
    expected_bins = {"world.bin"} | {f"{label}-{entry}.bin" for label in roster for entry in ("cold", "warm")}
    check({p.name for p in folder.glob("*.bin")} == expected_bins, "missing or extra raw byte oracles")
    runs, facts, baseline_bytes = {}, None, None
    host_id = None
    for block, arms in enumerate(ORDER, 1):
        for arm in arms:
            label = f"block-{block}-{arm}"
            record = read(folder / (label + ".json"))
            check(record["format"] == "openrc-native-startup-attribution-v1" and record["complete"] is True
                  and record["failure"] == "" and record["arm"] == arm and record["block"] == block, label)
            check(record["aircraft"] == "jensen-das-ugly-stik-60" and record["field_id"] == "default"
                  and record["track_empty"] is True and record["seed_value"] == 20261129
                  and record["os"] == "Windows" and record["architecture"] == "x86_64"
                  and record["display"] == "headless" and record["engine"]["hash"].startswith("cafc17a19")
                  and record["aircraft_sha256"] == manifest["input_sha256"]["app/data/aircraft/jensen_ugly_stik_60.json"],
                  "workload/platform identity")
            identity = [record[k] for k in ("weather", "failure_config", "trim_practice", "lake_identity",
                                           "aircraft_path", "engine")]
            if host_id is None:
                host_id = identity
            check(identity == host_id, "input/configuration changed")
            check(len(record["cycles"]) == 2 and record["partial"] == {}, "incomplete process")
            for entry, raw in zip(("cold", "warm"), record["cycles"]):
                payload = check_row(raw, arm, entry, folder, label)
                check(raw["world"]["sha256"] == world_sha, "raw world digest")
                same = {k: raw[k] for k in ("world", "identity", "tape", "boundaries")}
                if baseline_bytes is None:
                    baseline_bytes, facts = payload, same
                check(payload == baseline_bytes and same == facts, "byte or state mismatch: " + label + "/" + entry)
                runs[block, arm, entry] = raw

    paired = []
    leaders = []
    for block in range(1, 4):
        item = {"block": block}
        for entry in ("cold", "warm"):
            timed, plain, admit = [runs[block, a, entry] for a in ("timed", "plain", "admit")]
            aa = timed["total_usec"] - plain["total_usec"]
            charged = admit["total_usec"] - timed["total_usec"]
            item[entry] = {
                "plain_total_us": plain["total_usec"], "timed_total_us": timed["total_usec"],
                "precharged_total_us": admit["total_usec"], "timed_minus_plain_us": aa,
                "precharged_minus_timed_us": charged,
                "admission_us": admit["spans_usec"]["admission_control"],
                "setup_displaced_us": timed["setup_owner_usec"] - admit["setup_owner_usec"],
                "aa_within_band": abs(aa) <= max(40_000, .15 * plain["total_usec"]),
                "charged_within_band": abs(charged) <= max(60_000, .20 * timed["total_usec"]),
            }
        cold = item["cold"]
        cold_setup = runs[block, "timed", "cold"]["setup_owner_usec"]
        fee = cold["admission_us"]
        cold["ownership_signal"] = (fee >= 100_000 and cold["setup_displaced_us"] >= max(100_000, .20 * cold_setup)
                                    and abs(cold["setup_displaced_us"] - fee) <= max(50_000, .30 * fee)
                                    and item["warm"]["admission_us"] <= .10 * fee)
        warm = runs[block, "timed", "warm"]
        leader = max(CONTACT, key=warm["spans_usec"].__getitem__)
        duration = warm["spans_usec"][leader]
        qualified = duration >= 25_000 and duration >= .25 * warm["contacts_owner_usec"]
        leaders.append(leader if qualified else None)
        item["warm_contact_leader"] = {"name": leader, "duration_us": duration,
                                       "parent_us": warm["contacts_owner_usec"], "cleared_floor": qualified}
        paired.append(item)

    control = all(sum(p[e]["aa_within_band"] for p in paired) >= 2 for e in ("cold", "warm"))
    supports_admission = control and sum(p["cold"]["ownership_signal"] and p["cold"]["charged_within_band"]
                                          for p in paired) >= 2
    votes = collections.Counter(x for x in leaders if x is not None)
    named = next((k for k, n in votes.items() if control and n >= 2), None)
    medians = {entry: {k: statistics.median([runs[b, "timed", entry]["spans_usec"][k] for b in range(1, 4)])
                       for k in OPS} for entry in ("cold", "warm")}
    return {
        "format": "openrc-native-startup-reduction-v1", "complete": True, "source_commit": SOURCE,
        "experiment_commit": manifest["experiment_commit"], "run_id": manifest["run_id"],
        "independent_processes": len(roster), "numeric_entries": len(runs), "paired_blocks": paired,
        "component_median_us": medians, "same_work_aa_screen": control,
        "cold_source_admission_merits_target_trace": supports_admission, "warm_contact_target_trace": named,
        "native_calls_per_entry": facts["tape"], "oracle_sha256": runs[1, "timed", "cold"]["oracle"]["sha256"],
        "world_sha256": world_sha, "per_entry_boundaries": facts["boundaries"],
        "scope": "Windows source editor, single hosted VM, detached startup, no visual world overlap or audio. "
                 "The precharged arm pays first admission inside its parent. A nomination selects a target trace.",
    }


if __name__ == "__main__":
    root = Path(sys.argv[1]).resolve()
    result = reduce(root)
    write(root / "reduction.json", result)
    print(json.dumps({k: result[k] for k in ("numeric_entries", "same_work_aa_screen",
                                            "cold_source_admission_merits_target_trace", "warm_contact_target_trace")}))
