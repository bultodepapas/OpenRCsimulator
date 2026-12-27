"""Read-only operator snapshot of the telemetry receiver, printed as JSON.

Runs on the receiver host with the deployed service package importable (current directory
`services/telemetry`, the service venv and the service's OPENRC_TELEMETRY_* environment). It uses only the
receiver's read paths and the weekly insights reducer. Monthly vehicle and hardware cells are pooled and disclosed
inside the receiver. No session or batch identifier, raw body or address is read or printed. It refuses to run unless both
databases already exist, so a wrong data directory never creates empty stores.

    python snapshot.py [--days 30] [--weeks 4] [--floor 22]

`tools/telemetry/dashboard.py fetch` pipes this file to the receiver over SSH.
"""
from __future__ import annotations

import argparse
from contextlib import closing
from datetime import datetime, timedelta, timezone
import json
import re
import sys
import time

from openrc_telemetry import insights
from openrc_telemetry.cli import status_report
from openrc_telemetry.config import Config
from openrc_telemetry.contract import ContractError
from openrc_telemetry.storage import AggStore, RawStore, StorageUnavailable

SNAPSHOT_VERSION = 2
DEFAULT_FLOOR = 22
MIN_FLOOR = max(12, insights.PRIVATE_MIN_FLOOR)
RELEASE_KEY_RE = re.compile(r"^v(\d+)\.(\d+)\.(\d+)(?:-(alpha|beta|rc)\.?(\d+))?$")
PRE_RANK = {"alpha": 0, "beta": 1, "rc": 2}
ROLLUP_TABLES = {"gpu", "vehicle", "cells"}


def release_key(release):
    """Semantic order: v0.3.10 after v0.3.9, a final release after its pre-releases; unknown forms last."""
    match = RELEASE_KEY_RE.match(release)
    if not match:
        return (-1, -1, -1, -1, -1, release)
    major, minor, patch, pre, number = match.groups()
    rank = (PRE_RANK[pre], int(number)) if pre else (9, 0)
    return (int(major), int(minor), int(patch), *rank, release)


def _iso_week(day):
    year, week, _ = day.isocalendar()
    return f"{year}-W{week:02d}"


def _rollup_state(tables_by_release, expected):
    complete = all(ROLLUP_TABLES <= tables for tables in tables_by_release.values())
    if expected is not None:
        return "complete" if complete and len(tables_by_release) == expected else "partial"
    if tables_by_release:
        return "legacy" if complete else "partial"
    return None


def _fleet_series(release):
    # v4.0.x preceded v0.5.0. The corrected crash and activity rules first shipped in v0.3.4.
    major, minor, patch, rank, _, _ = release_key(release)
    if rank != 9:
        return None
    if major == 0 and (minor == 2 or (minor == 3 and patch < 4)):
        return "legacy"
    if (major == 0 and 3 <= minor <= 7) or (major, minor) == (4, 0):
        return "current"
    return None


def _hardware_series(release):
    # TELEM-18 changed window classification in v0.3.0. Later stable tags use pixel-area bands.
    major, minor, _, rank, _, _ = release_key(release)
    if rank != 9:
        return None
    if (major, minor) == (0, 2):
        return "16:9"
    if (major == 0 and 3 <= minor <= 7) or (major, minor) == (4, 0):
        return "area"
    # Keep unreviewed stable releases separate until their classifier compatibility is known.
    return release


def _monthly_tables(rows, floor, kind):
    """Keep (date, release) distinct for metrics, but never sum overlapping token counts."""
    if type(floor) is not int or floor < MIN_FLOOR:
        raise ContractError("cohort_floor")
    tables = {}
    for table, cells in insights._pool(rows).items():
        for dims, cell in cells.items():
            if kind == "fleet" and len(dims) != 1:
                raise ContractError("insight_cell")
            daily = {}
            for (day, _release), count in cell["sessions_by_day"].items():
                daily[day] = max(daily.get(day, 0), count)
            cell["sessions_by_day"] = daily
            cell["sessions"] = sum(daily.values())
        published, combined = insights._disclose(cells, floor)
        if published or combined:
            for row in published + ([combined] if combined else []):
                if kind != "cadence":
                    row["sessions_lower_bound"] = True
            tables[table] = {"published": published, "combined": combined}
    return tables


def monthly_reports(agg, today, commits, floor, read_coverage):
    """Two calendar months, independent of the weekly and ingest selectors."""
    current = today.replace(day=1)
    previous = (current - timedelta(days=1)).replace(day=1)
    fleet, hardware = [], []
    for start, end in ((current, today), (previous, current)):
        groups = {}
        rolled = verified = 0
        elapsed = (end - start).days
        for offset in range(elapsed):
            day = (start + timedelta(days=offset)).isoformat()
            statuses = agg.day_statuses(day)
            by_release = {}
            for key in statuses:
                release, table = key.split("/", 1)
                by_release.setdefault(release, set()).add(table)
            if _rollup_state(by_release, commits.get(day)) != "complete":
                continue
            rolled += 1
            verified += read_coverage(day) == "verified"
            for release in by_release:
                if statuses[release + "/cells"] != "ready":
                    continue
                series, classifier = _fleet_series(release), _hardware_series(release)
                if not classifier:
                    continue
                rows = agg.get_cells(day, release)
                if series:
                    groups.setdefault(("fleet", series), {})[day, release] = [
                        row for row in rows if row[0] in ("usage_vehicle", "flight_vehicle")]
                groups.setdefault(("mix", classifier), {})[day, release] = [
                    row for row in rows if row[0].startswith("mix_") and row[0] != "mix_input"]
                groups.setdefault(("cadence", release), {})[day, release] = [
                    row for row in rows if row[0].startswith("flight_") and row[0] != "flight_vehicle"]
        for (kind, series), rows in sorted(groups.items()):
            report = {"month": start.isoformat()[:7], "series": series, "provisional": start == current,
                      "elapsed_days": elapsed, "rolled_days": rolled, "verified_days": verified, "floor": floor}
            if kind != "fleet":
                report.update(kind=kind, releases=sorted({r for day, r in rows}, key=release_key),
                              contributing_days=len({day for (day, r), cells in rows.items() if cells}))
            try:
                report["tables"] = _monthly_tables(rows, floor, kind)
                if kind != "fleet":
                    # Only table keys leave the receiver for withheld groups, never dimension values.
                    present = {row[0] for cells in rows.values() for row in cells}
                    report["withheld"] = sorted(present - report["tables"].keys())
            except ContractError:
                report["error"] = "Invalid monthly aggregate"
            (fleet if kind == "fleet" else hardware).append(report)
    return fleet, hardware


def collect(config, now, days=30, weeks=4, floor=DEFAULT_FLOOR):
    if type(floor) is not int or floor < MIN_FLOOR:
        raise ContractError("cohort_floor")
    for path in (config.raw_path, config.aggregates_path):
        if not path.is_file():
            raise FileNotFoundError(f"receiver database not found: {path} (check OPENRC_TELEMETRY_* paths)")
    raw = RawStore(config.raw_path, config.max_raw_bytes, read_only=True)
    agg = AggStore(config.aggregates_path, read_only=True)
    with closing(raw), closing(agg), agg.read_snapshot():
        commits = agg.rollup_commits()
        # Earlier receiver packages have no durable ingress heartbeat.
        read_coverage = getattr(agg, "ingress_coverage", lambda _day: "unknown")
        with raw.read_snapshot():
            status_report_data = status_report(config, now, raw, agg)
        today = datetime.fromtimestamp(int(now), tz=timezone.utc).date()
        # Release discovery reaches back over every reported week, not only the ingest window.
        lookback = max(days, 7 * weeks + 7)
        ingest, coverage, rollup_days, releases = [], [], {}, set()
        for offset in range(lookback - 1, -1, -1):
            iso = (today - timedelta(days=offset)).isoformat()
            in_window = offset < days
            if in_window:
                ingest.append({"day": iso, "counts": agg.ingest_counts(iso),
                               "ingress_coverage": read_coverage(iso) if offset else "pending"})
            tables_by_release = {}
            for key, status in agg.day_statuses(iso).items():
                release, table = key.split("/", 1)
                if in_window:
                    coverage.append({"day": iso, "release_id": release, "table": table, "status": status})
                    tables_by_release.setdefault(release, set()).add(table)
                if table == "cells":
                    releases.add(release)
            if in_window:
                state = _rollup_state(tables_by_release, commits.get(iso))
                if state is not None:
                    rollup_days[iso] = state
        ordered = sorted(releases, key=release_key, reverse=True)
        week_ids = sorted({_iso_week(today - timedelta(weeks=offset)) for offset in range(weeks)}, reverse=True)
        reports = []
        for week in week_ids:
            for release in ordered:
                try:
                    data = insights.collect(agg, week, release, floor, now=now)
                except ContractError as error:
                    reports.append({"week": week, "release_id": release, "error": str(error)})
                    continue
                if any(d["status"] != "missing" for d in data["days"]):
                    reports.append(data)
        fleet, hardware = monthly_reports(agg, today, commits, floor, read_coverage)
        return {
            "snapshot_version": SNAPSHOT_VERSION, "generated_unix": int(now), "days": days, "weeks": weeks,
            "floor": floor, "status": status_report_data, "ingest": ingest, "coverage": coverage,
            "rollup_days": rollup_days, "releases_with_cells": ordered, "insights": reports,
            "fleet_months": fleet, "hardware_months": hardware,
        }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--days", type=int, default=30, help="ingest and coverage history in UTC days (1-180)")
    parser.add_argument("--weeks", type=int, default=4, help="recent ISO weeks of insights (1-25)")
    parser.add_argument("--floor", type=int, default=DEFAULT_FLOOR,
                        help=f"session-days per cell (minimum {MIN_FLOOR}, default {DEFAULT_FLOOR})")
    args = parser.parse_args(argv)
    if not 1 <= args.days <= 180 or not 1 <= args.weeks <= 25 or args.floor < MIN_FLOOR:
        parser.error(f"--days must be 1-180, --weeks 1-25 and --floor >= {MIN_FLOOR}")
    try:
        result = collect(Config.from_env(), time.time(), args.days, args.weeks, args.floor)
    except FileNotFoundError as error:
        print(f"snapshot refused: {error}", file=sys.stderr)
        return 3
    except StorageUnavailable as error:
        print(f"snapshot refused: storage unavailable ({error})", file=sys.stderr)
        return 3
    json.dump(result, sys.stdout, indent=1, sort_keys=True)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
