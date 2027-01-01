"""Snapshot + dashboard on a receiver database seeded through the real ingest and rollup paths.

    python -m unittest tools/telemetry/test_dashboard.py      (from the repository root, service deps installed)

Set OPENRC_DASHBOARD_DEMO=<dir> to keep the rendered demo page and snapshot for a visual check.
"""
from __future__ import annotations

from datetime import date, datetime, timedelta, timezone
import hashlib
import json
import os
from pathlib import Path
import sys
import unittest
import unittest.mock

HERE = Path(__file__).resolve().parent
SERVICE = HERE.parents[1] / "services" / "telemetry"
sys.path[:0] = [str(SERVICE), str(HERE)]

from openrc_telemetry import insights  # noqa: E402
from openrc_telemetry.contract import ContractError, load_contracts  # noqa: E402
from openrc_telemetry.rollup import run_rollup  # noqa: E402
from openrc_telemetry.storage import AggStore, RawStore  # noqa: E402
from tests.support import (RELEASE, SCHEMA_DIR, TempDir, activity_event, batch, encode, make_config,  # noqa: E402
                           perf_event, unix)

import dashboard  # noqa: E402
import github_archive as downloads  # noqa: E402
import snapshot  # noqa: E402
from deploy.ct import backup_archive  # noqa: E402
from deploy.host import check_dashboard_health  # noqa: E402

MONDAY = date(2027, 1, 11)
NOW = unix("2027-01-20T09:30:00Z")  # Sunday + 47 h has passed; W02 is closed
MIX = {"nvidia_rtx": 30, "amd_radeon": 12, "intel_integrated": 8, "apple_silicon": 6, "nvidia_gtx": 3, "software": 1}
SLOW = [0, 900, 700, 150, 40, 8, 2, 0]  # a heavier frame-interval histogram (sums to 1800)


class DashboardCase(unittest.TestCase):
    def setUp(self):
        self._tmp = TempDir()
        self.dir = self._tmp.__enter__()
        self.config = make_config(self.dir)
        self.raw = RawStore(self.config.raw_path)
        self.agg = AggStore(self.config.aggregates_path)
        self.raw.count(), self.agg.ingest_counts("2000-01-01")  # create both databases, as a running receiver has
        self.serial = 0

    def tearDown(self):
        self.raw.close()
        self.agg.close()
        self._tmp.__exit__()

    def seed_day(self, day):
        for gpu, count in MIX.items():
            for _ in range(count):
                self.serial += 1
                heavy = gpu in ("intel_integrated", "software")
                events = [perf_event(1, histogram=SLOW if heavy else None, frames=1500 if heavy else 1800),
                          activity_event(2, vehicle="f4u-corsair-250" if self.serial % 3 else "stik-electric-6s",
                                         seconds=300 + 60 * (self.serial % 7))]
                payload = batch(self.serial, batch_id=self.serial, events=events, gpu=gpu)
                body = encode(payload)
                receipt = unix(f"{day.isoformat()}T12:00:00Z")
                self.raw.ingest(payload["batch_id"], hashlib.sha256(body).hexdigest(), payload["session_id"],
                                [ev["seq"] for ev in payload["events"]], body, receipt)
        run_rollup(load_contracts(SCHEMA_DIR), self.raw, self.agg, day.isoformat(),
                   unix(f"{day.isoformat()}T00:00:00Z") + 26 * 3600, frozenset({RELEASE}))

    def seed_week(self):
        for offset in range(7):
            day = MONDAY + timedelta(days=offset)
            self.seed_day(day)
            self.agg.add_ingest_counts([(day.isoformat(), "accepted", 61 * (1 + offset % 3)),
                                        (day.isoformat(), "duplicate", offset),
                                        (day.isoformat(), "rejected:unapproved_release", 4 if offset == 2 else 0),
                                        (day.isoformat(), "rate_limited", 2 if offset == 5 else 0),
                                        (day.isoformat(), "forwarded_for_present", 61)])
        # 01-18 had traffic and was never rolled up (missed); 01-19 is still inside its window (overdue).
        self.agg.add_ingest_counts([("2027-01-20", "accepted", 37), ("2027-01-19", "accepted", 80),
                                    ("2027-01-18", "accepted", 12), ("2027-01-19", "rate_limited", 3)])

    def test_snapshot_and_render(self):
        self.seed_week()
        data = snapshot.collect(self.config, NOW, days=14, weeks=2, floor=20)
        json.dumps(data)  # serialisable
        self.assertEqual(data["snapshot_version"], 2)
        self.assertEqual([r["week"] for r in data["insights"]], ["2027-W02"])
        week = data["insights"][0]
        self.assertTrue(week["week_closed"])
        gpu = week["tables"]["flight_gpu"]
        self.assertNotIn(["software"], [row["dims"] for row in gpu["published"]])
        self.assertIsNotNone(gpu["combined"])
        self.assertEqual(data["releases_with_cells"], [RELEASE])
        self.assertEqual(len(data["ingest"]), 14)
        text = json.dumps(data)
        for forbidden in ("session_id", "batch_id"):
            self.assertNotIn(forbidden, text)

        rows = dashboard.ingest_rows(data)
        self.assertEqual(rows[-1]["counts"]["accepted"], 37)
        _, cells, day_state = dashboard.coverage_model(data, rows)
        self.assertEqual(day_state["2027-01-18"], "missed")
        self.assertEqual(day_state["2027-01-19"], "overdue")
        self.assertEqual(day_state["2027-01-20"], "pending")
        self.assertEqual(day_state["2027-01-10"], "unknown")
        self.assertEqual(cells[(RELEASE, "2027-01-13")][0], "ready")
        titles = [title for _, title, _ in dashboard.alerts(data, rows, day_state)]
        self.assertEqual(titles[0], "Raw row past 48 h")  # the seeded raw rows were never purged
        self.assertIn("1 day(s) never rolled up", titles)
        self.assertIn("Rollup overdue for 2027-01-19", titles)
        self.assertIn("Rate limiting", titles)
        # Raw rows end on 01-17, but the counters show batches today: no silence alert, "today" from counters.
        self.assertNotIn("No batch in 24 h", titles)
        self.assertEqual(dashboard.last_seen(data, rows)[1:], ("today", "daily counters (UTC day)"))

        page = dashboard.render(data)
        self.assertIn("<title>OpenRC Stats Dashboard</title>", page)
        self.assertIn("Operator-only", page)
        self.assertIn("nvidia_rtx", page)
        self.assertNotIn(">software<", page)
        self.assertIn("rejected:unapproved_release", page)
        self.assertIn("Old snapshot.", page)  # a 2027 fixture rendered now is stale
        self.assertNotIn("forwarded_for_present", page.split("<h2>Daily rollup")[0].split("Refusals")[1])

        demo = os.environ.get("OPENRC_DASHBOARD_DEMO")
        if demo:
            Path(demo).mkdir(parents=True, exist_ok=True)
            (Path(demo) / "dashboard.snapshot.json").write_text(json.dumps(data, indent=1), encoding="utf-8")
            (Path(demo) / "dashboard.html").write_text(page, encoding="utf-8")

    def test_empty_receiver_renders(self):
        data = snapshot.collect(self.config, NOW, days=7, weeks=1, floor=20)
        rows = dashboard.ingest_rows(data)
        _, _, day_state = dashboard.coverage_model(data, rows)
        self.assertEqual([t for _, t, _ in dashboard.alerts(data, rows, day_state)], ["Waiting for first batch"])
        page = dashboard.render(data)
        self.assertIn("Waiting for the first accepted batch.", page)
        self.assertIn("never", page)

    def test_silence_after_raw_purge_is_not_first_batch(self):
        self.agg.add_ingest_counts([("2027-01-16", "accepted", 5)])
        data = snapshot.collect(self.config, NOW, days=7, weeks=1, floor=20)
        rows = dashboard.ingest_rows(data)
        _, _, day_state = dashboard.coverage_model(data, rows)
        alerts = dashboard.alerts(data, rows, day_state)
        self.assertIn(("warning", "No batch in 24 h", "last accepted batch on 2027-01-16"), alerts)
        self.assertEqual(dashboard.last_seen(data, rows)[1], "on 2027-01-16")
        self.assertIn("1 day(s) never rolled up", [t for _, t, _ in alerts])
        self.assertIn("2027-01-16", dashboard.render(data))
        self.assertIn("The receiver has accepted batches. Weekly rollup data is unavailable.", dashboard.render(data))

    def test_legacy_rollup_and_interrupted_ingress_do_not_establish_zero_for_a_missing_release(self):
        data = snapshot.collect(self.config, NOW, days=4, weeks=1, floor=20)
        day = "2027-01-17"
        data["releases_with_cells"] = [RELEASE, "v0.3.2"]
        data["coverage"] = [{"day": day, "release_id": RELEASE, "table": table, "status": "ready"}
                            for table in ("gpu", "vehicle", "cells")]
        data["rollup_days"] = {day: "legacy"}
        self.assertEqual(dashboard.coverage_model(data, dashboard.ingest_rows(data))[1][("v0.3.2", day)][0], "unknown")
        data["rollup_days"][day] = "complete"
        self.assertEqual(dashboard.coverage_model(data, dashboard.ingest_rows(data))[1][("v0.3.2", day)][0], "unknown")
        data["ingest"][0]["ingress_coverage"] = "verified"
        self.assertEqual(dashboard.coverage_model(data, dashboard.ingest_rows(data))[1][("v0.3.2", day)][0], "none")
        data["ingest"][0]["counts"] = {"rate_limited": 1}
        cells = dashboard.coverage_model(data, dashboard.ingest_rows(data))[1]
        self.assertEqual(cells[("v0.3.2", day)][0], "unknown")
        self.assertEqual(cells[(RELEASE, day)][0], "ready")

    def test_weekly_cohort_summary_respects_overlap_and_refuses_legacy_combined_rows(self):
        tables = {"mix_os": {"published": [{"dims": ["windows"], "sessions": 25},
                                          {"dims": ["macos"], "sessions": 24}],
                             "combined": {"dims": ["combined small cells"], "sessions": 30,
                                          "sessions_lower_bound": True}}}
        report = {"insights_version": 1, "week": "2027-W02", "release_id": RELEASE, "floor": 20,
                  "days": [{"day": "2027-01-17", "status": "ready"}], "week_closed": True, "tables": tables}
        data = {"insights": [report]}
        self.assertEqual(dashboard.latest_week_players(data), ("2027-W02", RELEASE, 25))
        tables["mix_pacing"] = tables.pop("mix_os")
        self.assertEqual(dashboard.latest_week_players(data), ("2027-W02", RELEASE, 25))
        old = dashboard.report_section(0, report, False, {}, set())
        self.assertNotIn("combined small cells", old)
        report["insights_version"] = 2
        self.assertEqual(dashboard.latest_week_players(data), ("2027-W02", RELEASE, 30))
        updated = dashboard.report_section(0, report, False, {}, {"2027-01-17"})
        self.assertIn("<td>≥30</td>", updated)
        self.assertIn("Receiver-wide ingress interruptions on 1 day(s)", updated)

    def fleet_day(self, day, releases):
        reports = {k: {"status": "suppressed", "rows": []} for k in ("vehicle", "gpu")}
        prepared = {}
        for release, vehicles in releases.items():
            payloads = []
            for i in range(max(vehicles.values())):
                events = []
                for name, count in vehicles.items():
                    if i < count:
                        events.append(activity_event(len(events) + 1, vehicle=name, seconds=60))
                        events.append(perf_event(len(events) + 1, vehicle=name))
                payloads.append(batch(i, release=release, events=events))
            prepared[release] = (reports, insights.encode_cells(insights.daily_cells(payloads)))
        self.agg.put_rollup(day, prepared, NOW)

    def pilot_day(self, day, repeats=6, *, audience=False):
        # Independent, ordered synthetic grants. Include an incomplete start, a short landing
        # and an accident with no known next action so the funnel cannot infer missing steps.
        paths = [
            (), ("ready", "crash_ground", "reset_after_crash"),
            ("ready", "chosen", "takeoff_lt60", "crash_lt30", "home_after_crash"),
            ("ready", "takeoff_lt60", "airborne_30", "crash_later"),
            ("ready", "chosen", "takeoff_60_179", "airborne_30", "landed", "again"),
            ("ready", "takeoff_ge180", "airborne_30", "airborne_120"),
            ("ready", "chosen", "takeoff_60_179", "airborne_30", "airborne_120", "landed"),
            ("ready", "chosen", "takeoff_lt60", "airborne_30", "airborne_120", "landed", "again"),
        ]
        payloads = []
        countries = {}
        for i, path in enumerate(paths * repeats):
            aircraft = "f4u-corsair-250" if i % 2 else "jensen-das-ugly-stik-60"
            events = [{"name": "session_started", "seq": 1}]
            if audience:
                events[0]["audience"] = {
                    "ui_language": "es" if i % 3 else "en",
                    "system_language": ["es", "en", "pt", "de"][i % 4],
                }
            events.extend({"name": "pilot_progress", "seq": n, "vehicle_id": aircraft, "milestone": milestone}
                          for n, milestone in enumerate(path, 2))
            data = batch(i + 1, release="v0.7.1", events=events)
            if audience:
                countries[data["batch_id"]] = ["co", "es", "unknown", "mx", "co", "es", "unknown", "cl"][i % 8]
            data.update(schema_version=3, notice_version="2026-12-27")
            data["context"]["input_class"] = ["keyboard", "rc", "gamepad"][i % 3]
            payloads.append(data)
        reports = {k: {"status": "suppressed", "rows": []} for k in ("vehicle", "gpu")}
        cells = insights.encode_cells(insights.daily_cells(payloads, countries=countries))
        self.agg.put_rollup(day, {"v0.7.1": (reports, cells)}, NOW)
        self.agg.add_ingest_counts([(day, "accepted", len(payloads))])

    def test_audience_disclosure_and_language_denominators(self):
        self.pilot_day("2027-01-12", repeats=4)
        self.pilot_day("2027-01-18", repeats=1, audience=True)
        data = snapshot.collect(self.config, NOW, floor=12)
        self.assertIn("Waiting for a disclosed week", dashboard.audience_section(data))
        self.pilot_day("2027-01-19", repeats=11, audience=True)
        data = snapshot.collect(self.config, NOW, floor=22)
        page = dashboard.render(data)
        self.assertIn('id="panel-audience"', page)
        self.assertIn('href="#audience"', page)
        section = dashboard.audience_section(data)
        self.assertEqual(section.count(" starts with audience data"), 1)
        self.assertIn("96 starts with audience data", section)
        self.assertIn("CO</span>", section)
        self.assertIn(">Unresolved</span>", section)
        self.assertIn("Estimated country", section)
        self.assertIn('href="https://db-ip.com/" rel="noreferrer noopener"', section)
        self.assertIn("Grouped for privacy", section)
        for country in ("MX", "CL"):
            self.assertNotIn(f"{country}</span>", section)
        self.assertIn("Portuguese", section)
        self.assertIn("63 · 65.6%", section)
        self.assertIn("24 · 25.0%", section)
        self.assertNotIn("session_id", page)
        strict = dashboard.audience_section(snapshot.collect(self.config, NOW, floor=30))
        self.assertNotIn("CO</span>", strict)
        self.assertNotIn(">Unresolved</span>", strict)
        self.assertIn("96 · 100.0%", strict)

    def test_pilot_funnel_matches_accepted_paths_and_hides_small_segments(self):
        data = snapshot.collect(self.config, NOW)
        self.assertIn("Waiting for a disclosed week", dashboard.pilot_section(data))
        self.pilot_day("2027-01-18", repeats=1)
        data = snapshot.collect(self.config, NOW, floor=12)
        self.assertIn("Waiting for a disclosed week", dashboard.pilot_section(data))
        self.pilot_day("2027-01-19", repeats=6)
        data = snapshot.collect(self.config, NOW, floor=12)
        page = dashboard.render(data)
        self.assertIn('id="panel-pilot"', page)
        self.assertIn('href="#pilot"', page)
        section = dashboard.pilot_section(data)
        self.assertIn("28 of 49 runway starts", section)
        self.assertIn("21 of 42 first takeoffs", section)
        self.assertIn("Successful landing</th><td>14</td>", section)
        self.assertIn("Next takeoff</th><td>7</td>", section)
        self.assertIn("Unobserved</span><b>7</b>", section)
        self.assertIn("Ugly Stik", section)
        self.assertIn("F4U Corsair", section)
        self.assertIn("RC transmitter", section)
        self.assertNotIn("session_id", json.dumps(data))
        higher = dashboard.pilot_section(snapshot.collect(self.config, NOW, floor=30))
        self.assertIn("First flight", higher)
        self.assertNotIn("F4U Corsair", higher)
        self.assertNotIn("RC transmitter", higher)
        self.assertIn("No groups available", higher)
        self.assertEqual(dashboard.pilot_rate(0, 0), "—")
        self.assertEqual(dashboard.pilot_rate(0, 10), "0.0%")

    def test_dashboard_floor_boundaries_and_saved_snapshot_validation(self):
        self.assertEqual((dashboard.DEFAULT_FLOOR, dashboard.MIN_FLOOR), (22, 12))
        self.assertEqual((snapshot.DEFAULT_FLOOR, snapshot.MIN_FLOOR), (22, 12))
        self.fleet_day("2027-01-18", {"v0.7.0": {"f4u-corsair-250": 21}})
        data = snapshot.collect(self.config, NOW)
        self.assertEqual(data["floor"], 22)
        self.assertFalse(data["fleet_months"][0]["tables"])
        self.assertTrue(all(not report["tables"] for report in data["insights"]))
        self.fleet_day("2027-01-19", {"v0.7.0": {"f4u-corsair-250": 1}})
        data = snapshot.collect(self.config, NOW)
        self.assertIn("F4U Corsair", dashboard.render(data))
        for report in [data["fleet_months"][0], data["insights"][0]]:
            report["floor"] = 20
            with self.assertRaisesRegex(ValueError, "inconsistent disclosure floor"):
                dashboard.render(data)
            report["floor"] = 22
            row = report["tables"]["usage_vehicle"]["published"][0]
            row["sessions"] = 21
            with self.assertRaisesRegex(ValueError, "inconsistent disclosure floor"):
                dashboard.render(data)
            row["sessions"] = 22
        with self.assertRaisesRegex(ValueError, "fetch a new snapshot"):
            dashboard.render({**data, "floor": 11})
        with unittest.mock.patch.object(dashboard, "fetch") as fetch, self.assertRaises(SystemExit):
            dashboard.main(["fetch", "--ssh", "test", "--floor", "11", "--out", str(self.dir / "x.html")])
        fetch.assert_not_called()

    def test_report_and_month_start_on_disclosed_rows(self):
        self.fleet_day("2027-01-18", {"v0.7.0": {"f4u-corsair-250": 4}})
        self.fleet_day("2026-12-31", {"v0.7.0": {"jensen-das-ugly-stik-60": 25}})
        data = snapshot.collect(self.config, NOW, weeks=4)
        page = dashboard.render(data)
        self.assertIn('data-report="0" hidden', page)
        self.assertIn('data-report="1">', page)
        self.assertIn('data-month="0" hidden', page)
        self.assertIn('data-month="1">', page)
        self.assertIn('selected>2026-12 · v0.3.4–v0.7.x and v4.0.x', page)
        self.assertIn('no disclosed rows', page)
        overview = page.split('id="panel-overview"')[1].split('id="panel-players"')[0]
        self.assertIn("Ugly Stik", overview)
        self.assertNotIn("F4U Corsair", page)
        self.assertNotIn('Check private GitHub coverage', overview)
        self.assertNotIn('Website sessions', overview)
        self.assertNotIn('Repository views', overview)

    def test_receiver_and_overview_share_closed_days_and_coverage(self):
        data = snapshot.collect(self.config, NOW, days=15)
        for row in data["ingest"]:
            row.update(counts={"accepted": 4}, ingress_coverage="verified")
        data["ingest"][-1]["counts"]["accepted"] = 150
        rows = dashboard.ingest_rows(data)
        weekly = dashboard.accepted_activity(data, rows)[2]
        self.assertEqual((weekly.value, weekly.previous), (28, 28))
        self.assertIn("vs 28 the prior 7 days", dashboard.tiles(data, rows, []))
        data["ingest"][-2].update(counts={}, ingress_coverage="unknown")
        rows = dashboard.ingest_rows(data)
        html = dashboard.tiles(data, rows, [])
        self.assertIn("yesterday unknown", html)
        self.assertNotIn("the prior 7 days", html)
        for page in (html, dashboard.overview_section(data, rows, [])):
            self.assertIn("Partial coverage · 6/7 days observed", page)
            self.assertIn('<div class="tv">24</div>', page)

    def test_fleet_share_preserves_totals_and_labels_large_fleets(self):
        entry = {"published": [dict(dims=[f"<plane{i}>"], sessions=22, metrics={"active_seconds": 60})
                               for i in range(5)]}
        html = dashboard.fleet_share(entry, "Current")
        self.assertIn("20.0%", html)
        self.assertIn("&lt;plane4&gt;", html)
        self.assertIn("5 min", html)
        entry["published"] = entry["published"][:1]
        entry["published"][0]["metrics"]["active_seconds"] = 0
        self.assertIn("No active time", dashboard.fleet_share(entry, "Current"))

    def test_hardware_months_pool_compatible_mix_only_and_exclude_partial_days(self):
        planes = {"f4u-corsair-250": 10}
        self.fleet_day("2027-01-01", {"v0.3.0": planes, "v0.2.9": planes, "v4.0.2": planes})
        self.fleet_day("2027-01-11", {"v0.7.0": planes, "v0.7.1-rc.1": planes})
        self.agg.put_cells("2027-01-12", "v0.7.0", self.agg.get_cells("2027-01-11", "v0.7.0"), NOW)
        data = snapshot.collect(self.config, NOW, weeks=1, floor=20)
        months = data["hardware_months"]
        self.assertTrue(all(r["rolled_days"] == 2 and r["provisional"] for r in months))
        self.assertTrue(all("sessions_by_day" not in json.dumps(r) for r in months))
        mix, = [r for r in months if r["tables"]]
        self.assertEqual(mix["releases"], ["v0.3.0", "v0.7.0", "v4.0.2"])
        row, = mix["tables"]["mix_os"]["published"]
        self.assertEqual(row["dims"], ["windows", "x86_64"])
        self.assertEqual(dashboard.session_days(row), "≥20")
        legacy, = [r for r in months if r["series"] == "16:9"]
        self.assertIn("mix_display", legacy["withheld"])
        self.assertNotIn("flight_gpu", mix["tables"])
        self.assertIn("Pixel bands", dashboard.render(data))
        row["sessions"] -= 1
        with self.assertRaisesRegex(ValueError, "inconsistent disclosure floor"):
            dashboard.render(data)

    def test_hardware_details_and_automatic_cadence_respect_floor(self):
        self.assertEqual(set(dict(dashboard.HARDWARE_MIX)), set(insights.DETAIL_VALUES) |
                         (set(insights.MIX_TABLES) - {"mix_input"}))
        self.assertEqual(set(dict(dashboard.HARDWARE_FLIGHT)), set(insights.HARDWARE_FLIGHT_TABLES) |
                         (set(insights.FLIGHT_TABLES) - {"flight_vehicle"}))
        reports = {k: {"status": "suppressed", "rows": []} for k in ("vehicle", "gpu")}
        for day, count in enumerate((19, 1, 1), 1):
            payloads = []
            for i in range(count):
                hardware = dict.fromkeys(insights.HARDWARE, "unknown")
                hardware["vram_capacity"] = "7_8"
                workload = dict.fromkeys(insights.WORKLOAD, "unknown")
                workload.update(gpu_generation="rtx_30", gpu_model="rtx_3060", graphics_selection="automatic")
                obj = batch(i, events=[{"name": "session_started", "seq": 1, "hardware": hardware}, perf_event(2)])
                obj["schema_version"] = 4
                obj["context"]["workload"] = workload
                payloads.append(obj)
            cells = insights.encode_cells(insights.daily_cells(payloads))
            self.agg.put_rollup(f"2027-01-0{day}", {"v0.7.2": (reports, cells)}, NOW)
            data = snapshot.collect(self.config, NOW, floor=20)
            page = dashboard.render(data)
            self.assertIn('id="panel-hardware"', page)
            if day == 1:
                self.assertNotIn("RTX 3060", page)
                self.assertNotIn("rtx_3060", json.dumps(data))
                continue
            report, = [r for r in data["hardware_months"] if r["kind"] == "cadence"]
            row, = report["tables"]["flight_gpu_model"]["published"]
            self.assertEqual(row["sessions"], 18 + day)
            self.assertEqual(dashboard.cadence(row["metrics"])["fps"], 60)
            self.assertIn("Frame interval histogram", page)
            self.assertIn("7–8", page)
            self.assertIn("RTX 3060 / VSync or cap", page)
            del data["hardware_months"]
            self.assertIn("RTX 3060 / VSync or cap", dashboard.render(data))

    def test_monthly_fleet_pools_before_disclosure_and_keeps_days_private(self):
        stik, corsair = "jensen-das-ugly-stik-60", "f4u-corsair-250"
        self.fleet_day("2027-01-01", {"v0.6.15": {stik: 7}, "v0.7.0": {stik: 6}})
        data = snapshot.collect(self.config, NOW, days=1, weeks=1, floor=12)
        self.assertEqual(data["fleet_months"][0]["tables"], {})  # same-day overlap
        self.fleet_day("2027-01-02", {"v4.0.2": {stik: 5, corsair: 12}})
        data = snapshot.collect(self.config, NOW, days=1, weeks=1, floor=12)
        month, = data["fleet_months"]
        self.assertTrue(month["provisional"])
        self.assertEqual((month["rolled_days"], month["elapsed_days"]), (2, 19))
        self.assertEqual(set(month["tables"]), {"usage_vehicle", "flight_vehicle"})
        row = next(r for r in month["tables"]["usage_vehicle"]["published"] if r["dims"] == [stik])
        self.assertEqual((row["sessions"], row["metrics"]["summaries"]), (12, 18))
        self.assertTrue(row["sessions_lower_bound"])
        self.assertNotIn("sessions_by_day", json.dumps(data))
        page = dashboard.render(data)
        self.assertIn('id="panel-fleet"', page)
        self.assertIn("Ugly Stik", page)
        self.assertIn("60.0%", page)
        self.assertIn("F4U Corsair", page)
        self.assertIn("≥12", page)
        self.assertEqual(snapshot.collect(self.config, NOW)["fleet_months"][0]["tables"], {})
        with self.assertRaises(ContractError):
            snapshot.collect(self.config, NOW, floor=11)

    def test_fleet_excludes_partial_days_and_separates_months_and_incompatible_builds(self):
        planes = {"f4u-corsair-250": 8}
        self.fleet_day("2026-12-31", {"v0.7.0": planes})
        self.fleet_day("2027-01-01", {"v0.7.0": planes, "v0.3.3": planes,
                                     "v0.7.1-rc.1": planes, "v0.8.0": planes})
        self.agg.put_cells("2027-01-02", "v0.7.0", self.agg.get_cells("2027-01-01", "v0.7.0"), NOW)
        self.fleet_day("2027-01-20", {"v0.7.0": planes})
        data = snapshot.collect(self.config, NOW, floor=12)
        self.assertEqual([(r["month"], r["series"], r["tables"]) for r in data["fleet_months"]],
                         [("2027-01", "current", {}), ("2027-01", "legacy", {}),
                          ("2027-01", "schema4", {}), ("2026-12", "current", {})])
        del data["fleet_months"]
        self.assertIn("Fetch a new receiver snapshot", dashboard.render(data))

    def test_schema4_monthly_series_and_future_release_isolation(self):
        stik = "jensen-das-ugly-stik-60"
        self.fleet_day("2027-01-01", {"v0.7.2": {stik: 21}, "v0.8.1": {stik: 12}, "v0.9.0": {stik: 11},
                                     "v0.10.0": {stik: 21}, "v0.10.1": {stik: 22},
                                     "xr-hangar-03": {stik: 29}, "v0.9.1-rc.1": {stik: 29}})
        self.fleet_day("2027-01-02", {"v0.9.0": {stik: 10}})
        data = snapshot.collect(self.config, NOW, days=1, weeks=1)
        fleet = {r["series"]: r for r in data["fleet_months"]}
        self.assertEqual(set(fleet), {"current", "schema4", "v0.10.0", "v0.10.1"})
        self.assertEqual(fleet["schema4"]["releases"], ["v0.8.1", "v0.9.0"])
        self.assertFalse(fleet["current"]["tables"])
        self.assertFalse(fleet["v0.10.0"]["tables"])
        self.assertTrue(fleet["v0.10.1"]["tables"])
        usage, = fleet["schema4"]["tables"]["usage_vehicle"]["published"]
        self.assertEqual((usage["sessions"], usage["metrics"]["summaries"]), (22, 33))
        self.assertEqual(usage["metrics"]["active_seconds"], 1980)
        self.assertEqual(fleet["schema4"]["tables"]["flight_vehicle"]["published"][0]["sessions"], 22)
        mix, = [r for r in data["hardware_months"] if r["series"] == "schema4"]
        self.assertEqual(mix["tables"]["mix_os"]["published"][0]["sessions"], 22)
        cadence = [r for r in data["hardware_months"] if r["kind"] == "cadence" and r["tables"]]
        self.assertEqual([r["series"] for r in cadence], ["v0.10.1"])
        self.assertEqual({r["release_id"] for r in data["monthly_exclusions"]}, {"xr-hangar-03", "v0.9.1-rc.1"})
        page = dashboard.fleet_section(data)
        for label in ("selected>2027-01 · v0.8.x–v0.9.x", "v0.8.1, v0.9.0", "v0.10.0 · unreviewed",
                      "xr-hangar-03 · Preview or unsupported tag", "partial coverage",
                      "Vehicle activity · Below the disclosure floor", "33 summaries"):
            self.assertIn(label, page)
        self.assertNotIn("sessions_by_day", json.dumps(data))
        self.assertIn("v0.8.x–v0.9.x", dashboard.render(data))
        self.assertIn("Lab origin unverified", dashboard.render(data))

    def test_monthly_explains_absent_activity_and_incomplete_rollups(self):
        reports = {k: {"status": "no_data", "rows": []} for k in ("vehicle", "gpu")}
        self.agg.put_rollup("2027-01-01", {"v0.8.1": (reports, [])}, NOW)
        self.agg.put_cells("2027-01-02", "v0.9.0", [], NOW)
        data = snapshot.collect(self.config, NOW)
        self.assertFalse(data["fleet_months"])
        for section in (dashboard.fleet_section(data), dashboard.hardware_section(data)):
            self.assertIn("v0.8.1 · No data in completed rollups", section)
            self.assertIn("v0.9.0 · Incomplete rollup", section)
        self.pilot_day("2027-01-03")
        page = dashboard.fleet_section(snapshot.collect(self.config, NOW))
        self.assertIn("Vehicle activity · No data", page)
        self.assertIn("Flight frame cadence · No data", page)

    def test_monthly_fleet_combines_small_models_without_leaking_names(self):
        planes = {"f4u-corsair-250": 6, "p51d-mustang-120": 5}
        self.fleet_day("2027-01-01", {"v0.7.0": planes})
        self.assertEqual(snapshot.collect(self.config, NOW, floor=12)["fleet_months"][0]["tables"], {})
        self.fleet_day("2027-01-02", {"v0.7.1": planes})
        # A new month with different small models on disjoint days clears only the combined floor.
        self.fleet_day("2026-12-30", {"v0.7.0": {"big-gasser-123": 6}})
        self.fleet_day("2026-12-31", {"v0.7.1": {"moonrunner-x99": 6}})
        data = snapshot.collect(self.config, NOW, days=1, weeks=1, floor=12)
        previous = data["fleet_months"][-1]
        self.assertEqual(previous["tables"]["usage_vehicle"]["combined"]["sessions"], 12)
        self.assertNotIn("big-gasser", json.dumps(previous))
        self.assertNotIn("moonrunner", json.dumps(previous))
        self.assertIn("Other vehicles combined", dashboard.render(data))

    def test_fleet_rates_label_partial_classification_and_omit_unsupported_activity(self):
        metrics = dict(summaries=10, active_seconds=1800, classified_summaries=10,
                       aircraft_crashes=3, takeoffs=9, landings=1)
        entry = {"published": [dict(dims=["<plane>"], sessions=10, metrics=metrics)]}
        page = dashboard.fleet_usage(entry, False)
        self.assertIn("&lt;plane&gt;", page)
        self.assertIn("<td>6.00</td>", page)
        self.assertNotIn("<td>6.00</td>", dashboard.fleet_usage(entry, True))
        metrics["classified_summaries"] = 9
        self.assertIn("<td>6.00*</td>", dashboard.fleet_usage(entry, False))
        combined = {"published": [], "combined": entry["published"][0]}
        self.assertNotIn("6.00", dashboard.fleet_usage(combined, False))
        metrics.update(classified_summaries=0, active_seconds=0)
        self.assertIn("<td>—</td>", dashboard.fleet_usage(entry, False))

    def test_missing_database_is_refused(self):
        config = make_config(self.dir / "elsewhere")
        with self.assertRaises(FileNotFoundError):
            snapshot.collect(config, NOW, days=7, weeks=1)
        self.assertFalse((self.dir / "elsewhere" / "raw.sqlite").exists())

    def test_release_order_is_semantic(self):
        ordered = sorted(["v0.3.9", "v0.3.10", "v0.3.10-rc.1", "v0.2.7", "v0.3.10-beta2"],
                         key=snapshot.release_key, reverse=True)
        self.assertEqual(ordered, ["v0.3.10", "v0.3.10-rc.1", "v0.3.10-beta2", "v0.3.9", "v0.2.7"])

    def test_render_refuses_unknown_snapshot_version(self):
        with self.assertRaises(ValueError):
            dashboard.render({"snapshot_version": 99})

    def test_out_inside_repository_is_refused(self):
        with self.assertRaises(SystemExit):
            dashboard.main(["render", "--snapshot", "x.json", "--out", str(HERE / "page.html"), "--no-open"])

    def test_remote_command_quotes_and_filters_environment(self):
        command = dashboard.remote_command("404", "/opt/x y", "/etc/e", 30, 4, 20)
        self.assertTrue(command.startswith("pct exec 404 -- env -i "))
        self.assertIn("runuser -u telemetry", command)
        self.assertIn("OPENRC_TELEMETRY_", command)
        self.assertTrue(dashboard.remote_command("", "/opt/r", "/etc/e", 1, 1, 20).startswith("env -i "))

    def make_archive(self, directory):
        """A GitHub history archive written through tools/analytics/github_history.py's own storage functions."""
        import sqlite3
        directory.mkdir(parents=True, exist_ok=True)
        gh = downloads.github_history
        connection = sqlite3.connect(directory / gh.DATABASE_NAME, isolation_level=None)
        gh.initialize(connection, gh.DEFAULT_REPO, gh.DEFAULT_ASSET_GLOB)

        def assets(counts, stamp):
            return [{"asset_id": i, "release_id": i // 10, "tag": tag, "name": f"openrc-simulator-{tag}-{os_}.zip",
                     "count": n, "started": stamp, "finished": stamp}
                    for i, (tag, os_, n) in enumerate(counts, start=10)]
        base = [("v0.3.9", "windows-x86_64", 40), ("v0.3.9", "linux-x86_64", 5),
                ("v0.3.10", "windows-x86_64", 3), ("v0.3.10", "macos-universal", 2)]
        gh.save_assets(connection, assets(base, "2027-01-18T00:10:00Z"), "2027-01-18T00:10:00Z", "2027-01-18T00:10:05Z")
        later = [(t, o, n + 4) for t, o, n in base]
        gh.save_assets(connection, assets(later, "2027-01-19T00:10:00Z"), "2027-01-19T00:10:00Z", "2027-01-19T00:10:05Z")
        connection.execute("INSERT INTO attempts(kind, started_utc, finished_utc, success) VALUES "
                           "('release assets', '2027-01-19T00:10:00Z', '2027-01-19T00:10:05Z', 1)")
        days = [{"day": f"2027-01-{d:02d}", "views": 10 * d, "uniques": d, "status": "observed_after_day"}
                for d in range(10, 20)]
        gh.save_traffic(connection, days, "2027-01-19T00:10:00Z", "2027-01-19T00:10:01Z")
        gh.save_clones(connection, [{**d, "views": d["views"] * 3} for d in days], "2027-01-19T00:10:00Z",
                       "2027-01-19T00:10:01Z")
        gh.save_community(connection, {
            "counters": {"stars": 12, "forks": 3, "watchers": 2, "open_issues": 5},
            "referrers": [{"referrer": "reddit.com", "count": 30, "uniques": 20},
                          {"referrer": "<b>evil</b>", "count": 2, "uniques": 1}],
            "paths": [{"path": "/o/r/releases", "title": "Releases · o/r", "count": 9, "uniques": 6}],
            "releases": [{"tag": "v0.3.9", "published": "2027-01-12T15:00:00Z", "prerelease": False},
                         {"tag": "v0.3.10", "published": "2027-01-18T09:00:00Z", "prerelease": False}],
            "star_days": {"2026-12-01": 10, "2027-01-15": 2}},
            "2027-01-19T00:10:02Z", "2027-01-19T00:10:03Z")
        connection.close()

    def test_github_and_overview_tabs(self):
        archive = self.dir / "analytics"
        self.make_archive(archive)
        model = downloads.load(archive)
        self.assertEqual(model["counters"][-1]["stars"], 12)
        self.assertEqual(downloads.stars_cumulative(model, ["2027-01-14", "2027-01-15", "2027-01-16"]), [10, 12, 12])
        self.assertEqual(downloads.window_sum(model["traffic"], ["2027-01-18", "2027-01-19"]), 370)
        data = snapshot.collect(self.config, NOW, days=14, weeks=1, floor=20)
        data["github"] = model
        page = dashboard.render(data)
        for tab in ("overview", "players", "downloads", "github", "website", "receiver"):
            self.assertIn(f'id="panel-{tab}"', page)
        overview = page.split('id="panel-overview"')[1].split('id="panel-players"')[0]
        for text in ("Last 7 full days", "2027-01-13 to 2027-01-19", "Package downloads", "Repository views",
                     "New stars", "Recent releases", "<td>v0.3.10</td>", "Downloads by platform",
                     "Repository referrers, 14 days", "GitHub package downloads by collection day", "Interest per day",
                     "Website (GA4)</b> not connected", "Telemetry batches"):
            self.assertIn(text, overview)
        self.assertIn("Old snapshot.", page)  # the fixture is from 2027-01-20
        self.assertIn("&lt;b&gt;evil&lt;/b&gt;", page)  # referrer text is escaped
        self.assertNotIn("<b>evil</b>", page)
        self.assertIn("Release v0.3.10", page)  # release marker in a tooltip
        self.assertIn("G-4Z11DSB2BV", page)

    def test_website_tab_from_ga4(self):
        import test_ga4
        data = snapshot.collect(self.config, NOW, days=7, weeks=1, floor=20)
        data["github"] = None
        self.assertIn("Not connected", dashboard.render(data))  # older snapshots have no "website" key
        data["website"] = test_ga4.model()
        page = dashboard.render(data)
        website = page.split('id="panel-website"')[1].split('id="panel-receiver"')[0]
        for text in ("Active users, 7 days", "Download requests by platform", "windows", "Not registered in GA4",
                     "<code>download_source</code>", "Web Vitals ratings", "/OpenRCsimulator/ja.html",
                     "Etc/UTC", "Active users now", "property 123456789", "Download conversion", "8%",
                     "Phone hand-offs", "Property setup (WEB-17)", "missing: release_version",
                     "two months", "<td>github</td><td>10</td><td>9</td><td>90%</td>"):
            self.assertIn(text, website)
        self.assertIn("&lt;b&gt;evil&lt;/b&gt;", website)  # country text is escaped
        self.assertNotIn("<b>evil</b>", page)
        overview = page.split('id="panel-overview"')[1].split('id="panel-players"')[0]
        for text in ("Website sessions", "Website download requests", "8% of 7-day users request a download",
                     "Top countries", "Where people come from", "Website, 7 days", "<td>github</td>",
                     'aria-label="Website download requests per day"'):
            self.assertIn(text, overview)
        rows = dashboard.ingest_rows(data)
        self.assertNotIn("Website analytics failed", [t for _, t, _ in dashboard.alerts(data, rows, {})])
        data["website"] = test_ga4.model(fail={(("date",), "download_request")})
        overview, website = (dashboard.render(data).split('id="panel-website"')[i] for i in (0, 1))
        self.assertIn("download requests: report failed", overview)
        self.assertIn("latest 7 days incomplete", website)
        self.assertIn("Report failed:", website)
        data["website"] = {"error": "HTTP 403: <denied>", "collected_utc": "2027-01-20T09:00:00Z", "property": None}
        page = dashboard.render(data)
        self.assertIn("HTTP 403: &lt;denied&gt;", page)
        self.assertIn("Website analytics failed", [t for _, t, _ in dashboard.alerts(data, rows, {})])

    def test_week_over_week_delta(self):
        up = dashboard.delta_html(15, 10)
        down = dashboard.delta_html(15, 20)
        self.assertIn('class="delta delta-up"', up)
        self.assertIn('aria-hidden="true">↑</span><span class="vh">Up </span>50% (+5)', up)
        self.assertIn('class="delta delta-down"', down)
        self.assertIn('aria-hidden="true">↓</span><span class="vh">Down </span>25% (−5)', down)
        self.assertIn("No activity in either week", dashboard.delta_html(0, 0))
        self.assertIn("No change", dashboard.delta_html(3, 3))
        self.assertIn("New (+3)", dashboard.delta_html(3, 0))
        self.assertEqual(dashboard.delta_html(3, None), '<span class="delta">No comparison yet</span>')
        current, missing, previous = "2027-01-19", "2027-01-20", "2027-01-18"
        metric = dashboard.week_metric("Views", "github", "GitHub", "UTC", [current, missing], [previous],
                                       {current: 9, previous: 3}, "2027-01-20T01:19:52.987Z")
        card = dashboard.kpi_tiles([metric])
        self.assertIn('class="kpi-coverage kpi-partial"', card)
        self.assertIn("1/2 days observed", card)
        self.assertIn("Jan 19–20 · UTC", card)
        self.assertIn('<time datetime="2027-01-20T01:19:52.987Z"', card)
        self.assertIn("Jan 20, 01:19 UTC", card)
        self.assertNotIn("delta-up", card)
        self.assertNotIn("delta-down", card)

    def test_provisional_and_missing_observations_stay_distinct(self):
        days = ["2027-01-01", "2027-01-02", "2027-01-03", "2027-01-04"]
        html = dashboard.line_chart(days, [("Sessions", [0, None, 3, 4], "s1")], "Sessions",
                                    provisional={"Sessions": {days[-1]}})
        self.assertIn("0 (observed)", html)
        self.assertIn("Unavailable", html)
        self.assertIn("4 (provisional)", html)
        self.assertIn('class="provisional line-s1"', html)
        path = html.split('class="line line-s1" d="')[1].split('"')[0]
        self.assertEqual(path.count("M"), 2)
        self.assertNotIn("L", path)
        self.assertIn("<summary>Data table</summary>", html)
        metric = dashboard.week_metric("Sessions", "website", "GA4", "UTC", days[2:], days[:2],
                                       dict(zip(days, (0, 0, 3, 4))), "2027-01-04T06:00:00Z",
                                       uncertain={days[-1]})
        self.assertIsNone(metric.previous)
        self.assertEqual(metric.condition, "Partial coverage")

    def test_long_timeline_keeps_every_day_inspectable_with_one_tab_stop(self):
        days = [(MONDAY + timedelta(days=offset)).isoformat() for offset in range(90)]
        page = dashboard.line_chart(days, [("Views", list(range(90)), "s1")], "Views")
        self.assertEqual(page.count('class="hit"'), 90)
        self.assertEqual(page.count('tabindex="0"'), 1)
        self.assertIn(f'aria-label="{days[-1]} · Views: 89"', page)
        self.assertIn(f'<th scope="row">{days[0]}</th><td>0 (observed)</td>', page)
        self.assertEqual(page.count('class="tick date-tick'), 7)

    def test_stacked_release_bars_keep_exact_proportions_and_zero(self):
        counts = {"Windows": 199, "macOS": 1, "Linux": 0, "Other": 0}
        empty = dict.fromkeys(counts, 0)
        page = dashboard.release_chart([("v2", counts, 200), ("v1", empty, 0)])
        self.assertIn('class="fill-s1" style="flex-grow:199"', page)
        self.assertIn('class="fill-s2" style="flex-grow:1"', page)
        self.assertIn('aria-label="v2 · Total 200 · Windows: 199 · macOS: 1"', page)
        self.assertIn('aria-label="v1 · Total 0"', page)
        self.assertEqual(page.count('tabindex="0"'), 1)



    def test_download_columns_distinguish_observed_zero_and_missing_intervals(self):
        days = ["2027-01-01", "2027-01-02", "2027-01-03"]
        html = dashboard.download_collection_chart(days, {days[0]: 12, days[2]: 0},
                                                   {days[1]: "Long collection interval"}, "Package downloads")
        self.assertEqual(html.count('class="collection-bar '), 1)
        self.assertEqual(html.count('class="collection-gap"'), 1)
        self.assertEqual(html.count('class="collection-zero '), 1)
        self.assertIn('2027-01-02 · Matched counter increase: Unavailable · Long collection interval', html)
        self.assertIn('2027-01-03 · Matched counter increase: 0 (observed)', html)
        self.assertNotIn('class="line line-', html)
        self.assertEqual(html.count('tabindex="0"'), 1)

    def test_download_counter_gap_preserves_the_original_interval(self):
        intervals = [{"from_end": "2027-01-16T10:00:00Z", "to_end": "2027-01-19T10:00:00Z",
                      "increase": 30, "status": "matched_ids"}]
        with_archive = {"intervals": intervals, "assets": [], "pattern": "*.zip", "collected_utc": intervals[0]["to_end"]}
        values, notes = dashboard.download_daily(with_archive)
        self.assertEqual(values, {})
        self.assertEqual(notes["2027-01-19"], "Long collection interval")
        html = dashboard.downloads_section(with_archive, NOW, 7)
        self.assertIn("<summary>Collection intervals</summary>", html)
        self.assertIn("<td>2027-01-16T10:00:00Z</td><td>2027-01-19T10:00:00Z</td><td>30</td>", html)

    def test_github_public_counters_continue_when_credentials_fail(self):
        with unittest.mock.patch.dict(os.environ, {"GH_TOKEN": "fixture"}), unittest.mock.patch.object(
                dashboard.downloads, "collect", side_effect=[(False, "authentication failed"), (True, "collected")]
        ) as collect:
            self.assertEqual(dashboard.refresh_github(self.dir), "authentication failed; public counters refreshed")
        self.assertEqual(collect.call_args_list, [unittest.mock.call(self.dir, public_only=False),
                                                  unittest.mock.call(self.dir, public_only=True)])

    def test_release_cadence_requires_covered_and_equally_aged_cohorts(self):
        current = {"tag": "v0.3.2", "published": "2027-01-04T18:00:00Z"}
        previous = {"tag": "v0.3.1", "published": "2026-12-28T15:00:00Z"}
        metrics = {f"hist{i}": 0 for i in range(dashboard.HIST_LEN)}
        metrics.update(hist0=500, hist6=10, interval_sum_us=10_000_000, rendered_frames=510,
                       excluded_gap_count=2)

        def report(release, start, week):
            return {"release_id": release["tag"], "week": week, "week_closed": True,
                    "days": [{"day": (date.fromisoformat(start) + timedelta(days=offset)).isoformat(),
                              "status": "ready"} for offset in range(7)],
                    "tables": {"flight_pacing": {"published": [{"dims": ["unlimited"], "metrics": metrics,
                                                                 "sessions": 20}]}}}

        left = report(current, "2027-01-11", "2027-W02")
        right = report(previous, "2027-01-04", "2027-W01")
        data = {"insights": [left, right],
                "rollup_days": {day["day"]: "complete" for r in (left, right) for day in r["days"]}}
        self.assertNotIn("Release-age days 7–13", dashboard.release_cadence(data, current, previous))
        for r in data["insights"]:
            for day in r["days"]:
                day["ingress_coverage"] = "verified"
        self.assertIn("Release-age days 7–13", dashboard.release_cadence(data, current, previous))
        self.assertIn(">unlimited<", dashboard.release_cadence(data, current, previous))
        last = right["days"][-1]["day"]
        data["rollup_days"][last] = "partial"
        self.assertIn("Comparable data is unavailable", dashboard.release_cadence(data, current, previous))
        data["rollup_days"][last] = "complete"
        right["days"][-1]["status"] = "missing"
        self.assertIn("Comparable data is unavailable", dashboard.release_cadence(data, current, previous))

    def test_review_deduplicates_the_source_and_caps_actions(self):
        sample = {"generated_unix": NOW, "website": {"missing": {"vitals": []}}}
        alerts = [("critical", "Incomplete rollup", "retry before expiry"),
                  ("warning", "No batch in 24 h", "otherwise healthy"),
                  ("warning", "Download counters stale", "check collector")]
        html = dashboard.review_items(sample, alerts, [])
        self.assertEqual(html.count("<li>"), 3)
        self.assertIn('href="#receiver"', html)
        self.assertIn('href="#downloads"', html)
        self.assertNotIn("No batch in 24 h", html)

    def test_build_writes_page_and_health_atomically(self):
        import test_ga4
        data = snapshot.collect(self.config, NOW, days=7, weeks=1, floor=20)
        inbox, www, state = self.dir / "inbox.json", self.dir / "www", self.dir / "state"
        inbox.write_text(json.dumps(data), encoding="utf-8")
        args = ["build", "--receiver-snapshot", str(inbox), "--www", str(www), "--state-dir", str(state),
                "--downloads-dir", str(self.dir / "no-archive"), "--days", "7", "--ga4-property", "123"]
        fresh = NOW + 600
        with unittest.mock.patch.object(dashboard.ga4, "fetch", return_value=test_ga4.model()) as fetch, \
                unittest.mock.patch.object(dashboard.time, "time", return_value=fresh), \
                unittest.mock.patch("sys.stdout"):
            self.assertEqual(dashboard.main(args), 0)
        fetch.assert_called_once_with(7, "123", None)
        report = json.loads((www / "health.json").read_text(encoding="utf-8"))
        self.assertEqual((report["status"], report["receiver_age_s"], report["website_connected"]),
                         ("degraded", 600, True))
        self.assertEqual(report["sources"]["github_downloads"]["status"], "missing")
        self.assertIn("Active users, 7 days", (www / "index.html").read_text(encoding="utf-8"))
        self.assertTrue((state / "dashboard.snapshot.json").is_file())
        self.assertFalse((www / "dashboard.snapshot.json").exists())  # the combined snapshot is never served
        self.assertEqual(sorted(p.name for p in www.iterdir()), ["health.json", "index.html"])  # no temp files

        with unittest.mock.patch.object(dashboard.time, "time", return_value=NOW + 3 * 3600), \
                unittest.mock.patch("sys.stdout"):  # a receiver snapshot older than 2 h
            self.assertEqual(dashboard.main(args + ["--no-ga4"]), 0)
        self.assertEqual(json.loads((www / "health.json").read_text(encoding="utf-8"))["status"], "stale")

        page = (www / "index.html").read_text(encoding="utf-8")
        for invalid in ("{not json", "[]", '{"snapshot_version": 2}', '{"snapshot_version": 2, "generated_unix": NaN}'):
            with self.subTest(invalid=invalid), unittest.mock.patch("sys.stdout"):
                inbox.write_text(invalid, encoding="utf-8")
                self.assertEqual(dashboard.main(args + ["--no-ga4"]), 1)
                report = json.loads((www / "health.json").read_text(encoding="utf-8"))
                self.assertEqual(report["status"], "error")
                self.assertIn("receiver snapshot unreadable", report["problems"][0])
                self.assertEqual((www / "index.html").read_text(encoding="utf-8"), page)

    def test_health_tracks_partial_sources_and_persisted_errors(self):
        data = snapshot.collect(self.config, NOW, days=7, weeks=1, floor=20)
        stamp = dashboard.utc_stamp(NOW)
        kinds = ("release assets", "traffic", "clones", "community", "referrals", "star history")
        data["github"] = {"source_utc": dict.fromkeys(kinds, stamp), "collected_utc": stamp}
        data["website"] = {"collected_utc": stamp}
        self.assertEqual(dashboard.health(data, NOW, 7200, None, [])["status"], "ok")
        data["github"]["source_attempts"] = {"traffic": {"success": False}}
        data["website"]["missing"] = {"vitals": ["metric_name"]}
        data["status"]["retention_ok"] = False
        data["status"]["oldest_raw_age_h"] = 49
        result = dashboard.health(data, NOW, 7200, None, [])
        self.assertEqual(result["status"], "degraded")
        self.assertEqual(result["sources"]["github_views"]["status"], "error")
        self.assertEqual(result["sources"]["website"]["status"], "partial")
        self.assertIn("Raw row past 48 h", result["receiver_issues"])

    def test_receiver_warnings_reach_independent_monitor(self):
        stamp = dashboard.utc_stamp(NOW)
        now = datetime.fromtimestamp(NOW, timezone.utc)
        kinds = ("release assets", "traffic", "clones", "community", "referrals", "star history")
        baseline = snapshot.collect(self.config, NOW, days=7, weeks=1, floor=20)
        baseline["github"] = {"source_utc": dict.fromkeys(kinds, stamp), "collected_utc": stamp}
        baseline["website"] = {"collected_utc": stamp}
        day = "2027-01-19"

        for title, detail, status, counters in (
            (f"Rollup overdue for {day}", "within 13.5 h", {}, {"accepted": 8}),
            ("Raw retention near 48 h", "check the purge loop", {"oldest_raw_age_h": 47}, {}),
            ("Releases suspended", RELEASE, {"suspended_releases": [RELEASE]}, {}),
            ("Unapproved release batches", "OPENRC_TELEMETRY_RELEASES", {}, {"rejected:unapproved_release": 4}),
            ("Rate limiting", "OPENRC_TELEMETRY_TRUST_PROXY", {}, {"rate_limited": 3}),
            ("No batch in 24 h", "last accepted batch", {"last_accepted_age_s": 86401}, {}),
        ):
            with self.subTest(title=title):
                data = {**baseline, "status": {**baseline["status"], **status}, "ingest": [
                    {**entry, "counts": counters} if entry["day"] == day else entry for entry in baseline["ingest"]]}
                report = dashboard.health(data, NOW, 7200, None, [])
                self.assertEqual(report["status"], "degraded")
                self.assertEqual(report["receiver_issues"], [title])
                alert, = report["receiver_alerts"]
                self.assertEqual((alert["level"], alert["title"]), ("warning", title))
                failure = check_dashboard_health.check(report, now, 7200)
                self.assertIn(title, failure)
                self.assertIn(detail, failure)

        quiet = dashboard.health(baseline, NOW, 7200, None, [])
        self.assertEqual(quiet["receiver_alerts"], [])  # waiting for the first batch is informational
        self.assertIsNone(check_dashboard_health.check(quiet, now, 7200))
        rolled = {**baseline, "rollup_days": {day: "complete"}, "coverage": [
            {"day": day, "release_id": RELEASE, "table": table, "status": "suppressed"}
            for table in ("gpu", "vehicle", "cells")]}
        self.assertIsNone(check_dashboard_health.check(dashboard.health(rolled, NOW, 7200, None, []), now, 7200))
        baseline["website"]["error"] = "test upstream error"
        upstream_failure = dashboard.health(baseline, NOW, 7200, None, [])
        self.assertEqual(upstream_failure["receiver_alerts"], [])
        self.assertIn("website=error", check_dashboard_health.check(upstream_failure, now, 7200))

    def test_partial_rollup_is_visible_in_legacy_snapshot(self):
        data = snapshot.collect(self.config, NOW, days=7, weeks=1, floor=20)
        data.pop("rollup_days", None)
        day = "2027-01-19"
        data["coverage"] = [{"release_id": "v0.3.0", "day": day, "table": "gpu", "status": "ready"}]
        rows = dashboard.ingest_rows(data)
        _, cells, days = dashboard.coverage_model(data, rows)
        self.assertEqual(cells[("v0.3.0", day)][0], "partial")
        self.assertEqual(days[day], "partial")
        self.assertIn(("critical", "Incomplete rollup", f"retry within the 47 h window: {day}"),
                      dashboard.alerts(data, rows, days))

    def test_overview_compares_full_days_in_each_sources_timezone(self):
        from datetime import datetime

        data = snapshot.collect(self.config, NOW, days=14, weeks=1, floor=20)
        data["generated_unix"] = datetime.fromisoformat("2027-01-20T01:00:00+00:00").timestamp()
        axis = dashboard.window_days(data["generated_unix"], 16)
        data["website"] = {"time_zone": "America/Bogota", "collected_utc": dashboard.utc_stamp(data["generated_unix"]),
                           "days": axis[:-1], "daily": [{"day": d, "sessions": 1} for d in axis[:-2]] +
                           [{"day": "2027-01-19", "sessions": 99}]}
        overview = dashboard.overview_section(data, dashboard.ingest_rows(data), [])
        self.assertIn("Website days follow America/Bogota, 2027-01-12 to 2027-01-18", overview)
        self.assertIn('<div class="tl">Website sessions</div><div class="tv">7</div>', overview)
        self.assertIn("7/7 days observed", overview)
        data["generated_unix"] -= 5 * 86400
        delayed = dashboard.overview_section(data, dashboard.ingest_rows(data), [])
        self.assertIn("Website days follow America/Bogota, 2027-01-12 to 2027-01-18", delayed)

    def test_release_watch_refreshes_once_and_waits_for_complete_packages(self):
        data = snapshot.collect(self.config, NOW, days=7, weeks=1, floor=20)
        inbox, www, state = self.dir / "inbox.json", self.dir / "www", self.dir / "state"
        inbox.write_text(json.dumps(data), encoding="utf-8")
        args = ["build", "--receiver-snapshot", str(inbox), "--www", str(www), "--state-dir", str(state),
                "--downloads-dir", str(self.dir / "analytics"), "--no-ga4"]
        tag, name, stamp = "v0.3.2", "openrc-simulator-v0.3.2-linux-x86_64.zip", "2027-01-19T12:00:00Z"
        inventory = {tag: (dashboard.datetime.fromisoformat(stamp), False, {(name, 42)})}
        release = {"tag": tag, "published": stamp, "prerelease": False}
        archive = {"repo": "bultodepapas/OpenRCsimulator", "releases": [release], "pattern": "*.zip",
                   "collected_utc": stamp, "assets": [], "intervals": []}
        with unittest.mock.patch.object(dashboard.time, "time", return_value=NOW), \
                unittest.mock.patch.object(downloads, "public_release_inventory", return_value=inventory), \
                unittest.mock.patch.object(downloads, "collect", return_value=(True, "collected")) as collect, \
                unittest.mock.patch.object(dashboard, "load_downloads", return_value=archive) as load, \
                unittest.mock.patch("sys.stdout"), unittest.mock.patch("sys.stderr"):
            self.assertEqual(dashboard.main(args), 0)
            page, health = (www / "index.html").read_bytes(), (www / "health.json").read_bytes()
            self.assertEqual(dashboard.main(args + ["--github-on-release"]), 1)
            self.assertEqual((www / "index.html").read_bytes(), page)
            self.assertEqual((www / "health.json").read_bytes(), health)
            archive["assets"] = [{"id": 42, "tag": tag, "name": name, "platform": "Linux", "count": 0}]
            self.assertEqual(dashboard.main(args + ["--github-on-release"]), 0)
            self.assertIn(f"Latest release {tag}", (www / "index.html").read_text(encoding="utf-8"))
            (www / "index.html").write_bytes(page)  # Simulate interrupted publication after the state was saved.
            self.assertEqual(dashboard.main(args + ["--github-on-release"]), 0)
            self.assertIn(f"Latest release {tag}", (www / "index.html").read_text(encoding="utf-8"))
            self.assertEqual(dashboard.main(args + ["--github-on-release"]), 0)
            self.assertEqual(collect.call_count, 2)
            self.assertEqual(load.call_count, 4)

    def test_public_release_inventory_ignores_counters_and_drafts(self):
        api = downloads.github_history
        stamp, tag, name = "2027-01-18T10:00:00Z", "v0.3.2", "openrc-simulator-v0.3.2-linux.zip"
        rows = [{"draft": False, "published_at": stamp, "tag_name": tag, "prerelease": False,
                 "assets": [{"name": name, "state": "uploaded", "id": 3, "download_count": 999},
                            {"name": "SHA256SUMS", "state": "uploaded", "id": 4}]},
                {"draft": True, "tag_name": "draft"}]
        model = {"releases": [{"tag": tag, "published": stamp, "prerelease": False}],
                 "assets": [{"tag": tag, "id": 3, "name": name, "count": 0}]}
        with unittest.mock.patch.object(api, "public_github_json", return_value=rows) as request:
            inventory = downloads.public_release_inventory()
        request.assert_called_once_with(f"repos/{api.DEFAULT_REPO}/releases?per_page=100", paginated=True)
        self.assertEqual(set(inventory), {tag})
        self.assertFalse(downloads.release_inventory_changed(inventory, model))
        self.assertTrue(downloads.release_inventory_changed({}, model))
        model["assets"][0]["id"] = 2
        self.assertTrue(downloads.release_inventory_changed(inventory, model))

    def test_external_monitor_rejects_frozen_ok_and_source_failure(self):
        now = datetime.fromtimestamp(NOW, timezone.utc)
        stamp = dashboard.utc_stamp(NOW)
        report = {"built_utc": stamp, "status": "ok", "receiver_age_s": 300,
                  "sources": {key: {"status": "ok", "observed_utc": stamp}
                              for key in check_dashboard_health.SOURCE_MAX_AGE}}
        self.assertIsNone(check_dashboard_health.check(report, now, 7200))
        legacy = {**report, "receiver_issues": ["Incomplete rollup"]}
        self.assertIn("Incomplete rollup", check_dashboard_health.check(legacy, now, 7200))
        for difference in (-7201, 301):
            bad = {**report, "built_utc": dashboard.utc_stamp(NOW + difference)}
            self.assertIn("age", check_dashboard_health.check(bad, now, 7200))
        report["sources"]["github_downloads"]["status"] = "stale"
        self.assertIn("github_downloads=stale", check_dashboard_health.check(report, now, 7200))
        report["sources"]["website"]["observed_utc"] = dashboard.utc_stamp(NOW - 7201)
        self.assertIn("website=stale", check_dashboard_health.check(report, now, 7200))
        report["sources"].pop("website")
        with self.assertRaisesRegex(ValueError, "required source"):
            check_dashboard_health.check(report, now, 7200)

    def test_positive_traffic_in_every_day_cannot_hide_incomplete_coverage(self):
        data = snapshot.collect(self.config, NOW, days=15, weeks=1, floor=20)
        for row in data["ingest"]:
            row.update(counts={"accepted": 3}, ingress_coverage="verified")
        for row_index, expected in ((2, "Observed"), (10, "Partial coverage")):
            with self.subTest(day=row_index):
                data["ingest"][row_index]["ingress_coverage"] = "partial"
                with unittest.mock.patch.object(dashboard, "kpi_tiles", wraps=dashboard.kpi_tiles) as tiles:
                    dashboard.overview_section(data, dashboard.ingest_rows(data), [])
                metric = next(m for m in tiles.call_args.args[0] if m.title == "Telemetry batches")
                self.assertEqual((metric.value, metric.condition, metric.previous), (21, expected, None))
                data["ingest"][row_index]["ingress_coverage"] = "verified"

    def test_receiver_inbox_records_one_alert_and_recovery_while_website_is_partial(self):
        now = datetime.fromtimestamp(NOW, timezone.utc)
        fixture = {"built_utc": dashboard.utc_stamp(NOW), "receiver_age_s": 300, "status": "degraded",
                   "sources": {"website": {"status": "partial"}}, "receiver_issues": [], "receiver_alerts": []}
        self.assertEqual(check_dashboard_health.receiver_incidents(fixture, now, 7200), {})
        title = "Rollup overdue for 2027-01-18"
        fixture["receiver_alerts"] = [{"title": title, "level": "warning", "detail": "retry within 6 h"}]
        path = self.dir / "inbox.json"
        record = check_dashboard_health.receiver_incidents(fixture, now, 7200)
        check_dashboard_health.update_inbox(path, record, now)
        check_dashboard_health.update_inbox(path, {title: "retry within 5 h"}, now)
        check_dashboard_health.update_inbox(path, {}, now)
        result = json.loads(path.read_text())
        self.assertEqual([x["state"] for x in result["events"]], ["open", "resolved"])
        self.assertIn("6 h", result["events"][0]["detail"])
        self.assertEqual(datetime.fromisoformat(result["checked_utc"]), now)
        self.assertTrue(check_dashboard_health.receiver_incidents(fixture, now + timedelta(hours=3), 7200))

    def test_freshness_uses_build_clock_after_receiver_capture(self):
        stamp = dashboard.utc_stamp(NOW + 15 * 60)
        data = {"generated_unix": NOW, "github": {"collected_utc": stamp}}
        with unittest.mock.patch.object(dashboard.time, "time", return_value=NOW + 16 * 60):
            self.assertIn("<b>GitHub downloads</b> collected with this snapshot", dashboard.freshness_strip(data))

    def test_failed_health_publication_rolls_back_page(self):
        www = self.dir / "www"
        www.mkdir()
        index = www / "index.html"
        index.write_text("previous")
        write = dashboard.write_atomic

        def fail_health(path, value):
            if path.name == "health.json":
                raise OSError("cannot replace the report")
            write(path, value)

        with unittest.mock.patch.object(dashboard, "write_atomic", side_effect=fail_health):
            with self.assertRaisesRegex(OSError, "cannot replace"):
                dashboard.publish_page(www, "candidate", {"status": "ok"})
        self.assertEqual(index.read_text(), "previous")
        self.assertEqual(list(www.iterdir()), [index])

    def test_backup_requires_and_restores_archive(self):
        archive, copies = self.dir / "archive", self.dir / "copies"
        with unittest.mock.patch("sys.stdout"), unittest.mock.patch("sys.stderr"):
            self.assertEqual(backup_archive.main(archive, copies), 1)
            self.make_archive(archive)
            self.assertEqual(backup_archive.main(archive, copies), 0)
        (saved,) = copies.glob("*.sqlite3")
        saved.rename(copies / downloads.github_history.DATABASE_NAME)
        self.assertEqual(downloads.load(copies), downloads.load(archive))

    def test_build_refuses_directories_inside_the_repository(self):
        with self.assertRaises(SystemExit):
            dashboard.main(["build", "--receiver-snapshot", "x.json", "--www", str(HERE / "www"),
                            "--state-dir", str(self.dir)])

    def test_render_ga4_refreshes_the_saved_snapshot(self):
        import test_ga4
        data = snapshot.collect(self.config, NOW, days=7, weeks=1, floor=20)
        data["github"] = None
        path = self.dir / "dashboard.snapshot.json"
        path.write_text(json.dumps(data), encoding="utf-8")
        with unittest.mock.patch.object(dashboard.ga4, "fetch", return_value=test_ga4.model()) as fetch, \
                unittest.mock.patch("sys.stdout"):
            dashboard.main(["render", "--snapshot", str(path), "--ga4", "--no-open", "--out",
                            str(self.dir / "page.html")])
        fetch.assert_called_once_with(7)
        self.assertEqual(json.loads(path.read_text(encoding="utf-8"))["website"]["property"], test_ga4.PROPERTY)
        self.assertIn("Active users, 7 days", (self.dir / "page.html").read_text(encoding="utf-8"))

    def test_version_one_archive_loads_without_extras(self):
        import sqlite3
        archive = self.dir / "v1"
        self.make_archive(archive)
        connection = sqlite3.connect(archive / downloads.github_history.DATABASE_NAME)
        connection.execute("PRAGMA user_version = 1")
        connection.commit()
        connection.close()
        model = downloads.load(archive)
        self.assertEqual((model["clones"], model["counters"], model["star_days"]), ([], [], {}))
        self.assertTrue(model["traffic"])
        self.assertEqual(downloads.stars_cumulative(model, ["2027-01-01", "2027-01-02"]), [None, None])

    def test_path_labels_strip_the_repository_prefix(self):
        repo = "o/r"
        self.assertEqual(dashboard.path_label("/o/r", repo), "(repository home)")
        self.assertEqual(dashboard.path_label("/o/r/issues/12", repo), "issues/12")
        self.assertEqual(dashboard.path_label("/other/x", repo), "other/x")

    def test_downloads_section_and_alerts(self):
        archive = self.dir / "analytics"
        self.make_archive(archive)
        model = downloads.load(archive)
        releases = downloads.per_release(model)
        self.assertEqual([tag for tag, _, _ in releases], ["v0.3.10", "v0.3.9"])  # semantic, newest first
        self.assertEqual(releases[1][1]["Windows"], 44)
        self.assertEqual(releases[0][2], 13)
        self.assertEqual(downloads.per_day(model), {"2027-01-19": (16, False)})
        self.assertEqual(downloads.recent_increase(model, NOW), 16)
        self.assertEqual([(row["day"], row["counts"]) for row in model["platform_history"]], [
            ("2027-01-18", {"Windows": 43, "Linux": 5, "macOS": 2}),
            ("2027-01-19", {"Windows": 51, "Linux": 9, "macOS": 6}),
        ])

        data = snapshot.collect(self.config, NOW, days=7, weeks=1, floor=20)
        data["github"] = model
        page = dashboard.render(data)
        self.assertIn('id="panel-downloads"', page)
        self.assertIn("Latest release v0.3.10", page)
        tab = page.split('id="panel-downloads"', 1)[1].split('id="panel-github"', 1)[0]
        self.assertIn('aria-label="Download counters over time by platform"', tab)
        self.assertIn('aria-label="Download totals by release and platform"', tab)
        self.assertIn("2027-01-18 · Windows: 43 · macOS: 2 · Linux: 5", tab)
        self.assertIn("v0.3.10 · Windows: 7 · macOS: 6 · Linux: Unavailable", tab)
        self.assertLess(tab.index('>v0.3.9</th>'), tab.index('>v0.3.10</th>'))
        rows = dashboard.ingest_rows(data)
        data["github"]["collected_utc"] = dashboard.utc_stamp(NOW - 60)
        titles = [t for _, t, _ in dashboard.alerts(data, rows, dashboard.coverage_model(data, rows)[2])]
        self.assertNotIn("Download counters stale", titles)
        data["generated_unix"] = NOW + 3 * 86400
        titles = [t for _, t, _ in dashboard.alerts(data, rows, dashboard.coverage_model(data, rows)[2])]
        self.assertIn("Download counters stale", titles)
        data["github"]["collect_note"] = "gh: not logged in"
        self.assertIn("Download refresh failed", [t for _, t, _ in dashboard.alerts(data, rows, {})])

    def test_no_archive_renders_hint(self):
        self.assertIsNone(downloads.load(self.dir / "nothing"))
        data = snapshot.collect(self.config, NOW, days=7, weeks=1, floor=20)
        data["github"] = None
        self.assertIn("No GitHub history archive found", dashboard.render(data))

    def test_release_order_matches_between_modules(self):
        tags = ["v0.3.9", "v0.3.10", "v0.3.10-rc.1", "v0.1.0-rc8", "v0.1.0", "odd"]
        self.assertEqual(sorted(tags, key=snapshot.release_key), sorted(tags, key=downloads.release_key))

    def test_nice_ticks(self):
        self.assertEqual(dashboard.nice_ticks(0), [0, 1])
        self.assertEqual(dashboard.nice_ticks(183), [0, 50, 100, 150, 200])
        self.assertEqual(dashboard.nice_ticks(7), [0, 2, 4, 6, 8])


if __name__ == "__main__":
    unittest.main()
