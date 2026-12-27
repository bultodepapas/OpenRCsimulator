"""Release admission fixtures selected from a separately supplied tagged client schema."""

from functools import lru_cache
from hashlib import sha256
import json

from jsonschema import Draft202012Validator
from jsonschema.exceptions import SchemaError

from .contract import ContractError, encode


def _values(property_schema):
    if "const" in property_schema:
        return [property_schema["const"]]
    return property_schema["enum"]


def _events(branches, performance, version):
    yield {"name": "session_started", "seq": 1}
    for vehicle in branches["performance_window"]["properties"]["vehicle_id"]["enum"]:
        yield {**performance, "vehicle_id": vehicle}
    activity = branches["activity_summary"]
    props = activity["properties"]
    fixed = next(rule["else"]["properties"]["vehicle_id"]["enum"] for rule in activity["allOf"]
                 if "vehicle_id" in rule.get("else", {}).get("properties", {}))
    for vehicle in props["vehicle_id"]["enum"]:
        event = {"name": "activity_summary", "seq": 1, "vehicle_id": vehicle, "active_seconds": 1,
                 "simulated_seconds": 1, "outcome": "returned_home", "complete_observation": True,
                 "classification": "unsupported", "takeoffs": None, "landings": None, "aircraft_crashes": None}
        if version >= 2:
            event["physics_backend"] = "unknown"
        yield event
        if vehicle in fixed:
            yield {**event, "classification": "accepted_fixed_wing", "takeoffs": 0, "landings": 0, "aircraft_crashes": 0}
    for category in branches["error_count"]["properties"]["category"]["enum"]:
        yield {"name": "error_count", "seq": 1, "category": category, "count": 1}
    if version >= 3:
        audience = branches["session_started"]["properties"]["audience"]["properties"]
        empty = {"ui_language": "unknown", "system_language": "unknown"}
        if set(audience) != set(empty):
            raise ValueError("invalid audience catalogue")
        for field in empty:
            for value in audience[field]["enum"]:
                yield {"name": "session_started", "seq": 1, "audience": {**empty, field: value}}
        pilot = branches["pilot_progress"]["properties"]
        vehicles, milestones = pilot["vehicle_id"]["enum"], pilot["milestone"]["enum"]
        if vehicles != fixed or not milestones:
            raise ValueError("invalid pilot catalogue")
        # Check both independent axes without multiplying the release probe by every pair.
        for vehicle in vehicles:
            yield {"name": "pilot_progress", "seq": 1, "vehicle_id": vehicle, "milestone": "ready"}
        for milestone in milestones:
            yield {"name": "pilot_progress", "seq": 1, "vehicle_id": vehicles[0], "milestone": milestone}


def _fixtures(envelope, branches, performance, version, props):
    """Exercise each tagged hardware code without a Cartesian product of the two independent catalogues."""
    if version < 4:
        envelope = {**envelope, "context": {k: v for k, v in envelope["context"].items() if k != "workload"}}
    else:
        hardware = branches["session_started"]["properties"]["hardware"]["properties"]
        workload = props["context"]["properties"]["workload"]["properties"]
        empty = dict.fromkeys(hardware, "unknown")
        context = {**envelope["context"], "workload": dict.fromkeys(workload, "unknown")}
        envelope = {**envelope, "context": context}
    for event in _events(branches, performance, version):
        if version == 4 and event["name"] == "session_started":
            event["hardware"] = empty
        yield {**envelope, "events": [event]}
    if version == 4:
        def sample(fields, i):
            return {key: spec["enum"][i % len(spec["enum"])] for key, spec in fields.items()}

        for i in range(max(len(spec["enum"]) for spec in (*hardware.values(), *workload.values()))):
            start = {"name": "session_started", "seq": 1, "hardware": sample(hardware, i)}
            yield {**envelope, "context": {**context, "workload": sample(workload, i)}, "events": [start]}


def check_catalogue(contracts, allowed, tag, example, client_schema_bytes):
    """Exercise the catalogue from the release input against the installed schema and semantic validator."""
    try:
        schema = json.loads(client_schema_bytes)
        Draft202012Validator.check_schema(schema)
        client = Draft202012Validator(schema)
        props = schema["properties"]
        branches = {e["properties"]["name"]["const"]: e for e in props["events"]["items"]["oneOf"]}
        versions = _values(props["schema_version"])
        expected = {"performance_window", "activity_summary", "session_started", "error_count"}
        if 3 in versions:
            expected.add("pilot_progress")
        if set(branches) != expected:
            return False, "tagged event catalogue needs updated release fixtures"
        base = {**example, "build": {**example["build"], "release_id": tag,
                                     "engine_minor": props["build"]["properties"]["engine_minor"]["const"],
                                     "channel": "preview" if "-" in tag else "stable"}}
        performance = next(e for e in example["events"] if e["name"] == "performance_window")
        checked = 0
        for version in versions:
            if version not in (1, 2, 3, 4):
                return False, "tagged schema version needs updated release fixtures"
            found_notice = False
            for notice in _values(props["notice_version"]):
                envelope = {**base, "schema_version": version, "notice_version": notice}
                first = next(_fixtures(envelope, branches, performance, version, props))
                if not client.is_valid(first):
                    continue
                found_notice = True
                for payload in _fixtures(envelope, branches, performance, version, props):
                    event = payload["events"][0]
                    if not client.is_valid(payload):
                        return False, f"tagged schema {version}: invalid {event['name']} release fixture"
                    try:
                        contracts.validate_ingest(encode(payload), allowed)
                    except ContractError as error:
                        detail = event.get("vehicle_id", event.get("category", ""))
                        if "milestone" in event:
                            detail += " " + event["milestone"]
                        return False, f"receiver refused schema {version}/{notice} {event['name']} {detail}: {error}"
                    checked += 1
            if not found_notice:
                return False, f"no supported tagged fixture for schema {version}"
        if not checked:
            return False, "empty tagged event catalogue"
    except (KeyError, ValueError, TypeError, ZeroDivisionError, StopIteration, SchemaError, RuntimeError):
        return False, "unrecognised tagged batch schema or fixture"
    return True, (f"accepted {checked} catalogue fixtures; client_schema_sha256={sha256(client_schema_bytes).hexdigest()} "
                  f"receiver_schema_sha256={contracts.batch_schema_sha256}")


@lru_cache(maxsize=4)
def receiver_compatibility(contracts):
    """Compute once from the installed validator. Successful GETs only perform tag admission."""
    canonical = json.dumps(contracts.batch_validator.schema, sort_keys=True, separators=(",", ":"),
                           ensure_ascii=False, allow_nan=False).encode("utf-8")
    fingerprint = sha256(canonical).hexdigest()
    try:
        path = contracts.schema_dir.parent / "examples" / "batch.json"
        example = json.loads(path.read_bytes())
    except (OSError, ValueError):
        return fingerprint, False
    tag = "v0.0.0"
    ok, _message = check_catalogue(contracts, {tag}, tag, example, canonical)
    return fingerprint, ok
