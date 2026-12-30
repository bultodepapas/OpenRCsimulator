"""Authoritative telemetry schema source (v1 through v4). No network, runtime probes or uploads."""
from __future__ import annotations

import argparse
import json
from pathlib import Path

from hardware import HARDWARE, WORKLOAD

ROOT = Path(__file__).resolve().parent
SCHEMA_URI = "https://json-schema.org/draft/2020-12/schema"
# Each version retains its own notice. v2 added evaluator categories, v3 added pilot and audience categories, and v4 adds hardware detail.
NOTICE_V1 = "2026-11-18"
NOTICE_V2 = "2026-11-20"
NOTICE_V3 = "2026-12-27"
NOTICE = "2026-12-27-hw"
SCHEMA_VERSION = 4
# TELEM-28. ISO 3166-1 alpha-2 identifiers checked against Debian iso-codes 4.16.0 iso_3166-1.json.
# This pinned catalogue is receiver-only. Clients cannot supply a country.
COUNTRIES = (
    "ad ae af ag ai al am ao aq ar as at au aw ax az ba bb bd be bf bg bh bi bj bl bm bn bo bq br bs "
    "bt bv bw by bz ca cc cd cf cg ch ci ck cl cm cn co cr cu cv cw cx cy cz de dj dk dm do dz ec ee "
    "eg eh er es et fi fj fk fm fo fr ga gb gd ge gf gg gh gi gl gm gn gp gq gr gs gt gu gw gy hk hm "
    "hn hr ht hu id ie il im in io iq ir is it je jm jo jp ke kg kh ki km kn kp kr kw ky kz la lb lc "
    "li lk lr ls lt lu lv ly ma mc md me mf mg mh mk ml mm mn mo mp mq mr ms mt mu mv mw mx my mz na "
    "nc ne nf ng ni nl no np nr nu nz om pa pe pf pg ph pk pl pm pn pr ps pt pw py qa re ro rs ru rw "
    "sa sb sc sd se sg sh si sj sk sl sm sn so sr ss st sv sx sy sz tc td tf tg th tj tk tl tm tn to "
    "tr tt tv tw tz ua ug um us uy uz va vc ve vg vi vn vu wf ws ye yt za zm zw"
).split()
LANGUAGES = ["en", "es", "fr", "de", "it", "pt", "ru", "ja", "zh", "other", "unknown"]
PILOT_MILESTONES = [
    "ready", "chosen", "takeoff_lt60", "takeoff_60_179", "takeoff_ge180", "airborne_30", "airborne_120",
    "landed", "again", "crash_ground", "crash_lt30", "crash_later", "reset_after_crash", "home_after_crash",
]
PHYSICS_BACKENDS = [
    "native", "reference_selected", "reference_domain", "reference_stale", "reference_missing",
    "not_applicable", "unknown",
]
# Match the inspected shipped catalog; do not accept an arbitrary slug from a player.
FIXED_WING_VEHICLES = [
    "jensen-das-ugly-stik-60",
    "stik-electric-6s", "gp-extra-300s-60", "extra-300-electric", "impulso-xl", "big-gasser-123", "mega-stick",
    "mega-stick-low-wing", "mega-stick-forward-sweep", "mega-stick-aft-sweep", "mega-stick-glider", "mega-stick-biplane",
    "guaro3d-twin-porter", "p51d-mustang-120",
    "f4u-corsair-250", "sebart-avanti-s-a200-p100rx", "a10-thunderbolt",
    "turbo-lumber-evolution", "moonrunner-x99",
]
VEHICLES = [
    "none", "custom", "unknown", *FIXED_WING_VEHICLES, "xcell-60-research",
    "openrc-fpv5-x1", "rc-blimp-5m", "mt8-bisonte", "monster-car-2", "sendero-318", "neve-360", "glider_trainer",
    "openrc-speedboat-460", "openrc-manta-720-electric", "openrc-manta-720-nitro",
    "heron-110-g30", "heron-110-n120", "heron-110-e6s",
]
GPU_FAMILIES = [
    "nvidia_gtx", "nvidia_rtx", "amd_radeon", "intel_arc",
    "intel_integrated", "apple_silicon", "software", "other", "unknown",
]
HISTOGRAM_UPPER_US = [8333, 16667, 33333, 50000, 100000, 250000, 1000000, 5000000]


def enum(*values):
    return {"type": "string", "enum": list(values)}


def integer(low, high):
    return {"type": "integer", "minimum": low, "maximum": high}


def closed(properties):
    return {
        "type": "object", "additionalProperties": False,
        "required": list(properties), "properties": properties,
    }


def histogram(maximum=60000):
    return {"type": "array", "minItems": 8, "maxItems": 8, "items": integer(0, maximum)}


def event(name, properties):
    return closed({"name": {"const": name}, "seq": integer(1, 1000000), **properties})


def schemas():
    context = closed({
        "os_family": enum("windows", "macos", "linux", "other", "unknown"),
        "architecture": enum("x86_64", "arm64", "other", "unknown"),
        "cpu_family": enum("intel_core", "amd_ryzen", "apple_silicon", "other", "unknown"),
        "logical_threads_bucket": enum("le4", "5_8", "9_16", "17_plus", "unknown"),
        "ram_gib_bucket": enum("le4", "5_8", "9_16", "17_32", "33_64", "65_plus", "unknown"),
        "gpu_family": enum(*GPU_FAMILIES),
        "renderer": enum("gl_compatibility", "mobile", "forward_plus", "unknown"),
        "driver": enum("opengl3", "opengl3_es", "opengl3_angle", "metal", "vulkan", "d3d12", "unknown"),
        "resolution_class": enum("below1080p", "1080p", "1440p", "2160p", "above2160p", "other", "unknown"),
        "resolution_basis": enum("viewport_coordinates", "native_drawable_verified", "unknown"),
        "vsync": enum("off", "on", "adaptive", "mailbox", "unknown"),
        "fps_cap_bucket": enum("unlimited", "le30", "31_60", "61_120", "121_plus", "unknown"),
        "graphics_profile": enum("current_default", "custom", "unknown"),
        "input_class": enum("keyboard", "gamepad", "rc", "other", "unknown"),
        "workload": closed({key: enum(*values) for key, values in WORKLOAD.items()}),
    })
    # TELEM-29. The version rules below require both nested objects in v4 and forbid them in older batches.
    context["required"].remove("workload")
    started = event("session_started", {
        "hardware": closed({key: enum(*values) for key, values in HARDWARE.items()}),
        "audience": closed({
            "ui_language": enum(*LANGUAGES),
            "system_language": enum(*LANGUAGES),
        }),
    })
    started["required"].remove("hardware")
    started["required"].remove("audience")
    perf = event("performance_window", {
        "mode": enum("home", "flight", "workshop", "other"),
        "vehicle_id": enum(*VEHICLES),
        "phase": enum("warmup", "steady"),
        "window_complete": {"type": "boolean"},
        "interval_count": integer(1, 60000),
        "interval_sum_us": integer(1, 60000000),
        "rendered_frames": {"type": ["integer", "null"], "minimum": 0, "maximum": 60000},
        "draw_counter_status": enum("observed", "unavailable"),
        "interval_histogram": histogram(),
        "excluded_gap_count": integer(0, 1000),
        "gpu_status": enum("not_measured", "zero_ambiguous", "positive_freshness_unverified", "invalid_reading"),
        "gpu_ms": {"type": ["number", "null"], "exclusiveMinimum": 0, "maximum": 10000},
    })
    perf["allOf"] = [
        {"if": {"properties": {"draw_counter_status": {"const": "observed"}}},
         "then": {"properties": {"rendered_frames": {"type": "integer"}}},
         "else": {"properties": {"rendered_frames": {"type": "null"}}}},
        {"if": {"properties": {"gpu_status": {"const": "positive_freshness_unverified"}}},
         "then": {"properties": {"gpu_ms": {"type": "number"}}},
         "else": {"properties": {"gpu_ms": {"type": "null"}}}},
    ]
    activity = event("activity_summary", {
        "vehicle_id": enum(*[v for v in VEHICLES if v != "none"]),
        "active_seconds": integer(0, 1800),
        "simulated_seconds": integer(0, 3600),
        "outcome": enum("returned_home", "reset", "interrupted", "slice", "unknown"),
        "complete_observation": {"type": "boolean"},
        "classification": enum("accepted_fixed_wing", "unsupported"),
        "takeoffs": {"type": ["integer", "null"], "minimum": 0, "maximum": 1000},
        "landings": {"type": ["integer", "null"], "minimum": 0, "maximum": 1000},
        "aircraft_crashes": {"type": ["integer", "null"], "minimum": 0, "maximum": 1000},
        "physics_backend": enum(*PHYSICS_BACKENDS),
    })
    # The batch-level rules below require physics_backend starting with v2.
    activity["required"].remove("physics_backend")
    activity["allOf"] = [{
        "if": {"properties": {"classification": {"const": "unsupported"}}},
        "then": {"properties": {k: {"type": "null"} for k in ("takeoffs", "landings", "aircraft_crashes")}},
        "else": {"properties": {
            **{k: {"type": "integer"} for k in ("takeoffs", "landings", "aircraft_crashes")},
            "vehicle_id": {"enum": FIXED_WING_VEHICLES},
        }},
    }]
    batch = closed({
        "schema_version": {"enum": [1, 2, 3, SCHEMA_VERSION]},
        "notice_version": enum(NOTICE_V1, NOTICE_V2, NOTICE_V3, NOTICE),
        "session_id": {"type": "string", "minLength": 32, "maxLength": 32, "pattern": "^[0-9a-f]{32}$"},
        "batch_id": {"type": "string", "minLength": 32, "maxLength": 32, "pattern": "^[0-9a-f]{32}$"},
        "build": closed({
            "release_id": {"type": "string", "maxLength": 32,
                           # Repository preview tags use both v0.1.0-rc2 and v0.1.9-beta.1.
                           "pattern": r"^v[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}(-(alpha|beta|rc)\.?[0-9]{1,3})?(?![\s\S])"},
            "channel": enum("stable", "preview"),
            "engine_minor": {"const": "4.8"},
        }),
        "context": context,
        "events": {"type": "array", "minItems": 1, "maxItems": 16, "items": {"oneOf": [
            started, perf, activity,
            event("error_count", {
                "category": enum("renderer_unavailable", "asset_load_failed", "aircraft_validation_failed", "simulation_fault"),
                "count": integer(1, 1000),
            }),
            event("pilot_progress", {
                "vehicle_id": enum(*FIXED_WING_VEHICLES),
                "milestone": enum(*PILOT_MILESTONES),
            }),
        ]}},
    })
    batch["allOf"] = []
    for version, notice in ((SCHEMA_VERSION, NOTICE), (3, NOTICE_V3), (2, NOTICE_V2), (1, NOTICE_V1)):
        backend = {"required": ["physics_backend"]}
        items = {"if": {"properties": {"name": {"const": "activity_summary"}}},
                 "then": backend if version >= 2 else {"not": backend}}
        workload = {"required": ["workload"]}
        hardware = {"required": ["hardware"]}
        items["allOf"] = [{
            "if": {"properties": {"name": {"const": "session_started"}}},
            "then": hardware if version >= 4 else {"not": hardware},
        }]
        if version < 3:
            items["not"] = {"anyOf": [{"properties": {"name": {"const": "pilot_progress"}}},
                                     {"required": ["audience"]}]}
        batch["allOf"].append({
            "if": {"properties": {"schema_version": {"const": version}}},
            "then": {"properties": {
                "notice_version": {"const": notice},
                "context": workload if version >= 4 else {"not": workload},
                "events": {"items": items},
            }},
        })
    batch.update({"$schema": SCHEMA_URI, "$id": "urn:openrc:telemetry:batch:4",
                  "title": "OpenRC telemetry batch v4 (accepts v1 through v3)"})
    row = closed({
        "gpu_family": enum(*GPU_FAMILIES),
        "session_observations": integer(20, 1000000000),
        # Keep every reported integer exactly representable by common JSON consumers.
        "interval_sum_us": integer(1, 2**53 - 1),
        "rendered_frames": integer(0, 10**12),
        # Per-bucket interval counts and the excluded-gap total, summed over the cell's eligible windows.
        "interval_histogram": histogram(10**12),
        "excluded_gap_count": integer(0, 10**12),
    })
    report = closed({
        "report_version": {"const": 2},
        "aggregation_scope": {"const": "closed_day"},
        "day": {"type": "string", "minLength": 10, "maxLength": 10, "pattern": "^[0-9]{4}-[0-9]{2}-[0-9]{2}$"},
        "release_id": batch["properties"]["build"]["properties"]["release_id"],
        "period": {"type": "string", "minLength": 8, "maxLength": 8, "pattern": "^[0-9]{4}-W[0-9]{2}$"},
        "status": enum("ready", "suppressed", "no_data"),
        "basis": {"const": "eligible_daily_session_observations"},
        "rows": {"type": "array", "maxItems": len(GPU_FAMILIES), "items": row},
    })
    report["allOf"] = [
        {"if": {"properties": {"status": {"const": "ready"}}},
         "then": {"properties": {"rows": {"minItems": 1}}},
         "else": {"properties": {"rows": {"maxItems": 0}}}},
    ]
    report.update({"$schema": SCHEMA_URI, "$id": "urn:openrc:telemetry:report:2",
                   "title": "OpenRC proposed fixed GPU aggregate report"})
    error = closed({"code": enum("invalid_request", "conflict", "too_large", "unsupported_media", "rate_limited", "unavailable", "suspended")})
    openapi = {
        "openapi": "3.1.0",
        "info": {"title": "OpenRC proposed telemetry ingress", "version": "0.1.0",
                 "description": "Design only. No live service; anonymous ingestion is untrusted input."},
        "servers": [{"url": "https://telemetry.example.invalid", "description": "Non-routable documentation placeholder"}],
        "paths": {"/v1/batches": {"post": {
            "operationId": "ingestBatch", "security": [],
            "description": "Accept a closed whole batch only after durable idempotent commit. No client credentials, cookies or redirect.",
            "x-max-body-bytes": 32768, "x-max-response-bytes": 4096,
            "requestBody": {"required": True, "content": {"application/json": {"schema": {"$ref": "batch.schema.json"}}}},
            "responses": {
                "202": {"description": "Whole batch durably accepted or identical retry. Empty response body."},
                "408": {"description": "Body not received in time by the receiver or an intermediary; bounded response, body not assumed; retry within consent and queue limits."},
                "5XX": {"description": "Opaque intermediary failure; retry within consent and queue limits. No response body is assumed."},
                **{str(code): {"description": description, "content": {"application/json": {"schema": error}}}
                   for code, description in [
                       (400, "Malformed request; drop"), (409, "Conflicting retry/event identity; drop"),
                       (413, "Body too large; drop"), (415, "Unsupported media/compression; drop"),
                       (422, "Invalid schema, semantics or unapproved build; drop"),
                       (401, "Misconfigured endpoint; suspend"), (403, "Endpoint refuses collection; suspend"),
                       (410, "Collection disabled; suspend"), (503, "No durable acceptance; bounded retry"),
                   ]},
                "429": {"description": "No acceptance; bounded retry subject to consent and queue expiry",
                        "headers": {"Retry-After": {"description": "Delay seconds or HTTP date; never shorten to fit queue TTL", "schema": {"type": "string"}}},
                        "content": {"application/json": {"schema": error}}},
            },
        }}},
    }
    openapi["paths"]["/v1/compatibility/{tag}"] = {"get": {
        "summary": "Read the active release admission and canonical receiver contract digest",
        "parameters": [{"name": "tag", "in": "path", "required": True, "schema": {"type": "string"}}],
        "responses": {"200": {"description": "Installed receiver compatibility",
                              "content": {"application/json": {"schema": closed({
                                  "format": {"const": 1}, "release_id": {"type": "string"},
                                  "schema_sha256": {"type": "string", "pattern": "^[0-9a-f]{64}$"},
                                  "compatible": {"type": "boolean"}})}}},
                      "400": {"description": "Invalid release tag"}}}}
    return {"batch.schema.json": batch, "report.schema.json": report, "openapi.json": openapi}


def audience_module():
    """Keep the receiver's stored-cell checks independent of runtime schema and OS locale paths."""
    lines = ['"""Generated by research/telemetry/generate_contracts.py. Do not edit."""', "", "COUNTRIES = frozenset(("]
    for i in range(0, len(COUNTRIES), 32):
        lines.append('    "' + " ".join(COUNTRIES[i:i + 32]) + ' "')
    lines.extend([").split())", "LANGUAGES = frozenset(" + json.dumps(LANGUAGES) + ")", ""])
    for name, catalogue in (("HARDWARE", HARDWARE), ("WORKLOAD", WORKLOAD)):
        lines.append(name + " = {")
        for key, values in catalogue.items():
            lines.append(f'    "{key}": frozenset({json.dumps(values)}),')
        lines.extend(["}", ""])
    return "\n".join(lines)


def client_categories():
    lines = ["## Generated by research/telemetry/generate_contracts.py. Do not edit.", "extends RefCounted", ""]
    for name, catalogue in (("HARDWARE", HARDWARE), ("WORKLOAD", WORKLOAD)):
        lines.extend([f"const {name} := " + json.dumps(catalogue, indent="\t"), ""])
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    mismatch = []
    products = {ROOT / "contracts" / name: json.dumps(schema, indent=2, ensure_ascii=False) + "\n"
                for name, schema in schemas().items()}
    products[ROOT.parents[1] / "services/telemetry/openrc_telemetry/audience.py"] = audience_module()
    products[ROOT.parents[1] / "app/telemetry/telemetry_categories.gd"] = client_categories()
    for path, content in products.items():
        if args.check:
            if not path.exists() or path.read_text(encoding="utf-8") != content:
                mismatch.append(path.name)
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
    if mismatch:
        raise SystemExit("Generated contracts differ: " + ", ".join(mismatch))
    print("Contracts match source" if args.check else "Wrote 3 contracts and the receiver and client catalogues")


if __name__ == "__main__":
    main()
