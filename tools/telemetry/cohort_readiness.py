"""Evaluate saved private receiver snapshots for TELEM-13-R1 and TELEM-15-R1."""
from __future__ import annotations

import argparse
from datetime import date, datetime, timedelta, timezone
import json
from pathlib import Path
import sys

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parents[1] / "services" / "telemetry"))

from openrc_telemetry import insights
from openrc_telemetry.contract import ContractError
from openrc_telemetry.report import (FIRST_ABOVE_33_MS, FIRST_ABOVE_50_MS, FIRST_ABOVE_100_MS,
                                     check_release, parse_week, week_closed)
from openrc_telemetry.rollup import MIN_TOKENS

FIELD_FLOOR = 22
MANUAL = {
    "isolation": "Retain per-host receipts for every attested UTC day. End the interval at the last good check before a failure.",
    "release_prerequisites": "Verify exact tagged package, consent, target-device performance, retention and reporting receipts.",
    "volunteers": "Record the named opt-in release and predeclared question. Session-days cannot establish volunteer enrollment or unique people.",
    "normal_traffic": "On controlled normal traffic require zero HTTP 429s and <1% unexpected rejections among received requests after excluding scripted faults. Snapshot counters combine all releases and traffic.",
    "exclusions": "Document scripted faults, missing observations and other exclusions separately on all seven dates.",
    "comparison": "Match schema, GPU/driver, renderer, pacing, resolution and exposure. Separate table marginals cannot prove joint context.",
    "decision": "Reproduce a lead on the same controlled flight tape and hardware before assigning cause, or document a justified no-action decision.",
}


def keyed(entries, key):
    result = {}
    for row in entries:
        if row[key] in result:
            raise ValueError("duplicate snapshot row")
        result[row[key]] = row
    return result


def outcomes(counts):
    if counts is None:
        return None
    result = dict.fromkeys(("accepted", "duplicate", "retryable_503", "rate_limited_429", "rejected_validation", "refused_other"), 0)
    for name, count in counts.items():
        if type(count) is not int or count < 0:
            raise ValueError("invalid receiver counter")
        if name == "forwarded_for_present":
            continue
        if name in ("accepted", "duplicate"):
            category = name
        elif name.startswith("rejected:"):
            category = "rejected_validation"
        elif name in ("internal_unavailable", "storage_unavailable"):
            category = "retryable_503"
        elif name == "rate_limited":
            category = "rate_limited_429"
        else:
            category = "refused_other"
        result[category] += count
    return result


def disclosed(tables, floor):
    available, flight = [], {}
    for name, entry in sorted(tables.items()):
        if name not in insights.KINDS:
            raise ValueError("unknown insight table")
        rows = [(False, row) for row in entry["published"]]
        if entry["combined"] is not None:
            rows.append((True, entry["combined"]))
        for combined, row in rows:
            dims, sessions, metrics = row["dims"], row["sessions"], row["metrics"]
            if combined and dims != ["combined small cells"]:
                raise ValueError("invalid combined cell")
            insights.validate_cell(name, ["combined"] if combined else dims, sessions, metrics, combined=combined)
            if sessions < floor:
                raise ValueError("snapshot contains an under-floor cell")
            if name not in available:
                available.append(name)
            if name in insights.FLIGHT_TABLES:
                bins = [metrics[f"hist{i}"] for i in range(insights.HIST_LEN)]
                flight.setdefault(name, []).append({
                    "context": dims, "combined": combined, "session_days": sessions,
                    "session_days_lower_bound": row.get("sessions_lower_bound", False),
                    "eligible_windows": metrics["windows"],
                    "observed_minutes": round(metrics["interval_sum_us"] / 60_000_000, 3),
                    "excluded_gaps": metrics["excluded_gap_count"],
                    "interval_count": metrics["interval_count"],
                    "over_33333_us": sum(bins[FIRST_ABOVE_33_MS:]),
                    "over_50000_us": sum(bins[FIRST_ABOVE_50_MS:]),
                    "over_100000_us": sum(bins[FIRST_ABOVE_100_MS:]),
                })
    return available, flight


def evaluate(snapshot, release, first_week, weeks, floor=FIELD_FLOOR, *, isolated_from=None, isolated_through=None):
    check_release(release)
    first = parse_week(first_week)[0]
    if weeks not in (1, 4) or type(floor) is not int or floor < MIN_TOKENS:
        raise ValueError("select one or four weeks and a predeclared floor of at least 20")
    if snapshot.get("snapshot_version") not in (1, 2):
        raise ValueError("unsupported snapshot version")
    # Re-pooling a lower-floor export could disclose groups across report versions.
    if snapshot.get("floor") != floor:
        raise ValueError("the saved snapshot must use the predeclared floor")
    stamp = snapshot["generated_unix"]
    if type(stamp) is not int:
        raise ValueError("invalid snapshot time")
    if (isolated_from is None) != (isolated_through is None):
        raise ValueError("both ends of the verified lab isolation interval are required")
    isolation = None
    if isolated_from is not None:
        start, end = date.fromisoformat(isolated_from), date.fromisoformat(isolated_through)
        if start > end or end >= datetime.fromtimestamp(stamp, timezone.utc).date():
            raise ValueError("isolation dates must cover full UTC days closed at snapshot time")
        isolation = {"from": start.isoformat(), "through": end.isoformat(), "source": "operator attestation"}
    intake = keyed(snapshot["ingest"], "day")
    by_week = keyed((r for r in snapshot["insights"] if r["release_id"] == release), "week")
    result = []
    for offset in range(weeks):
        monday = first + timedelta(weeks=offset)
        year, number, _ = monday.isocalendar()
        week = f"{year:04d}-W{number:02d}"
        report = by_week.get(week, {})
        closed = week_closed(week, stamp)
        modern = report.get("insights_version") == 2 and report.get("floor") == floor
        supported = modern and closed and report.get("week_closed") is True
        day_reports = keyed(report.get("days", []), "day")
        days = []
        for day in parse_week(week):
            iso = day.isoformat()
            observed = intake.get(iso, {})
            reported = day_reports.get(iso, {})
            heartbeat = observed.get("ingress_coverage", "unknown")
            rollup = snapshot.get("rollup_days", {}).get(iso, "unknown")
            days.append({"day": iso, "receiver_coverage": heartbeat, "rollup": rollup,
                         "isolation_attested": isolation is not None and isolation["from"] <= iso <= isolation["through"],
                         "release_cells": reported.get("status", "missing"),
                         "verified": heartbeat == reported.get("ingress_coverage") == "verified"
                         and rollup == "complete" and isinstance(observed.get("counts"), dict)
                         and reported.get("status") in ("ready", "no_data", "missing"),
                         "all_release_outcomes": outcomes(observed.get("counts"))})
        available, cadence = disclosed(report.get("tables", {}), floor) if supported else ([], {})
        reasons = []
        if floor < FIELD_FLOOR:
            reasons.append("below_field_assessment_floor")
        if not all(d["isolation_attested"] for d in days):
            reasons.append("lab_isolation_unverified")
        if not closed:
            reasons.append("week_open_at_snapshot")
        if not supported:
            reasons.append("closed_release_report_unavailable")
        if not all(d["verified"] for d in days):
            reasons.append("seven_day_evidence_incomplete")
        if not available:
            reasons.append("no_floor_qualified_table")
        if available and not any(d["release_cells"] == "ready" for d in days):
            raise ValueError("weekly measurements have no contributing release day")
        result.append({"week": week, "snapshot_evidence_usable": not reasons, "gaps": reasons,
                       "days": days, "available_private_tables": available, "flight_measurements": cadence})
    return {"audience": "private operator", "release": release, "floor_session_days": floor,
            "lab_isolation": isolation,
            "snapshot_generated_unix": stamp, "weeks": result,
            "four_consecutive_usable_weeks": all(r["snapshot_evidence_usable"] for r in result)
            if weeks == 4 else None, "requires_separate_evidence": MANUAL}


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, epilog=(
        "Run with the receiver dependencies installed. Use a private snapshot covering all requested dates, "
        "for example snapshot.py --days 42 --weeks 6 --floor 22. Per-day outcomes cover all releases. "
        "Flight tables can overlap. Read rows within their reported context. Exit 0 means each selected "
        "week has usable snapshot evidence, 1 means extend observation, 2 means invalid input. Volunteer "
        "participation, exclusions, controlled traffic thresholds and target hardware require separate evidence."))
    parser.add_argument("snapshot", type=Path, help="saved operator snapshot JSON (offline)")
    parser.add_argument("--release", required=True, help="exact release tag")
    parser.add_argument("--start-week", required=True, help="first UTC ISO week, e.g. 2026-W49")
    parser.add_argument("--weeks", type=int, choices=(1, 4), default=1)
    parser.add_argument("--floor", type=int, default=FIELD_FLOOR, help="predeclared session-day floor (default 22)")
    parser.add_argument("--isolated-from", help="first full UTC date with lab exclusion evidence (YYYY-MM-DD)")
    parser.add_argument("--isolated-through", help="last such date inclusive. Without both dates the gate cannot pass")
    args = parser.parse_args(argv)
    try:
        result = evaluate(json.loads(args.snapshot.read_text(encoding="utf-8")), args.release,
                          args.start_week, args.weeks, args.floor,
                          isolated_from=args.isolated_from, isolated_through=args.isolated_through)
    except (OSError, ContractError, ValueError, TypeError, KeyError, AttributeError, OverflowError):
        parser.error("invalid snapshot or cohort selection; check version, week, release, floor and isolation dates")
    print(json.dumps(result, indent=2, sort_keys=True))
    return int(any(not week["snapshot_evidence_usable"] for week in result["weeks"]))


if __name__ == "__main__":
    raise SystemExit(main())
