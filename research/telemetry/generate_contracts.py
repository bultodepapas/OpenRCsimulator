"""Authoritative telemetry schema source (v1 and v2). No network, runtime probes or uploads."""
from __future__ import annotations

import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SCHEMA_URI = "https://json-schema.org/draft/2020-12/schema"
# v2 (2026-11-20, legacy modes audit): activity summaries report the physics backend; a new notice discloses it.
# The receiver keeps accepting v1 batches under the v1 notice from builds released before the change.
NOTICE_V1 = "2026-11-18"
NOTICE = "2026-11-20"
SCHEMA_VERSION = 2
PHYSICS_BACKENDS = [
    "native", "reference_selected", "reference_domain", "reference_stale", "reference_missing",
    "not_applicable", "unknown",
]
# Match the inspected shipped catalog; do not accept an arbitrary slug from a player.
FIXED_WING_VEHICLES = [
    "jensen-das-ugly-stik-60",
    "stik-electric-6s", "gp-extra-300s-60", "extra-300-electric", "big-gasser-123", "mega-stick",
    "mega-stick-low-wing", "mega-stick-forward-sweep", "mega-stick-aft-sweep", "mega-stick-glider", "mega-stick-biplane",
    "guaro3d-twin-porter", "p51d-mustang-120",
    "f4u-corsair-250", "sebart-avanti-s-a200-p100rx",
    "turbo-lumber-evolution", "moonrunner-x99",
]
VEHICLES = [
    "none", "custom", "unknown", *FIXED_WING_VEHICLES, "xcell-60-research",
    "openrc-fpv5-x1", "rc-blimp-5m", "mt8-bisonte", "monster-car-2", "sendero-318",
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
    })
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
    # v1 activity summaries have no physics_backend; the batch-level rule below requires it exactly for v2.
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
        "schema_version": {"enum": [1, SCHEMA_VERSION]},
        "notice_version": enum(NOTICE_V1, NOTICE),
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
            event("session_started", {}), perf, activity,
            event("error_count", {
                "category": enum("renderer_unavailable", "asset_load_failed", "aircraft_validation_failed", "simulation_fault"),
                "count": integer(1, 1000),
            }),
        ]}},
    })
    activity_items = {"if": {"properties": {"name": {"const": "activity_summary"}}}}
    batch["allOf"] = [{
        "if": {"properties": {"schema_version": {"const": SCHEMA_VERSION}}},
        "then": {"properties": {
            "notice_version": {"const": NOTICE},
            "events": {"items": {**activity_items, "then": {"required": ["physics_backend"]}}},
        }},
        "else": {"properties": {
            "notice_version": {"const": NOTICE_V1},
            "events": {"items": {**activity_items, "then": {"not": {"required": ["physics_backend"]}}}},
        }},
    }]
    batch.update({"$schema": SCHEMA_URI, "$id": "urn:openrc:telemetry:batch:2",
                  "title": "OpenRC telemetry batch v2 (accepts v1)"})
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    mismatch = []
    for name, schema in schemas().items():
        path = ROOT / "contracts" / name
        content = json.dumps(schema, indent=2, ensure_ascii=False) + "\n"
        if args.check:
            if not path.exists() or path.read_text(encoding="utf-8") != content:
                mismatch.append(name)
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")
    if mismatch:
        raise SystemExit("Generated contracts differ: " + ", ".join(mismatch))
    print("Contracts match source" if args.check else "Wrote 3 contracts")


if __name__ == "__main__":
    main()
