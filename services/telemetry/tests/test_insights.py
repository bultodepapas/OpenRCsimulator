"""TELEM-16/17: unsuppressed daily cells, weekly per-cell disclosure and context tables; release prefixes."""
from __future__ import annotations

from datetime import date, timedelta
import hashlib
import io
import json
import unittest
from contextlib import redirect_stderr, redirect_stdout

from openrc_telemetry import insights
from openrc_telemetry.cli import main
from openrc_telemetry.config import Config, ReleasePatterns
from openrc_telemetry.contract import ContractError, load_contracts
from openrc_telemetry.rollup import gpu_report, run_rollup
from openrc_telemetry.storage import AggStore, RawStore

from .support import (CONTEXT, RELEASE, SCHEMA_DIR, TempDir, activity_event, batch, encode, perf_event, unix)

contracts = load_contracts(SCHEMA_DIR)
WEEK = "2027-W02"
MONDAY = date(2027, 1, 11)
AFTER_WEEK = unix("2027-01-20T00:00:00Z")  # Sunday + 47 h has passed
# A realistic small-cohort day: 60 sessions over six GPU families.
MIX = {"nvidia_rtx": 30, "amd_radeon": 12, "intel_integrated": 8, "apple_silicon": 6, "nvidia_gtx": 3, "software": 1}


class InsightsCase(unittest.TestCase):
    def setUp(self):
        self._tmp = TempDir()
        self.dir = self._tmp.__enter__()
        self.raw = RawStore(self.dir / "raw.sqlite")
        self.agg = AggStore(self.dir / "aggregates.sqlite")
        self.serial = 0
        self.session = 0

    def tearDown(self):
        self.raw.close()
        self.agg.close()
        self._tmp.__exit__()

    def put(self, payload, day, *, country="unknown"):
        body = encode(payload)
        receipt = unix(f"{day.isoformat()}T12:00:00Z")
        self.assertEqual(self.raw.ingest(payload["batch_id"], hashlib.sha256(body).hexdigest(),
                                         payload["session_id"], [e["seq"] for e in payload["events"]], body,
                                         receipt, country=country), "accepted")

    def day_of_sessions(self, day, mix=MIX, events=None, context=None):
        for gpu, count in mix.items():
            for _ in range(count):
                self.serial += 1
                self.session += 1  # a fresh temporary token per session and day
                payload = batch(self.session, batch_id=self.serial, events=events, gpu=gpu)
                if context:
                    payload["context"].update(context)
                self.put(payload, day)

    def roll(self, day, releases=frozenset({RELEASE})):
        now = unix(f"{day.isoformat()}T00:00:00Z") + 26 * 3600
        return run_rollup(contracts, self.raw, self.agg, day.isoformat(), now, releases)

    def week(self, floor=20):
        return insights.collect(self.agg, WEEK, RELEASE, floor, now=AFTER_WEEK)


class HardwareTests(InsightsCase):
    @staticmethod
    def sample(session, selection="automatic", seq=1):
        start = {"name": "session_started", "seq": seq,
                 "hardware": {**dict.fromkeys(insights.HARDWARE, "unknown"), "ram_detail": "17_24"},
                 "audience": {"ui_language": "es", "system_language": "pt"}}
        pilot = {"name": "pilot_progress", "seq": seq + 1, "vehicle_id": "jensen-das-ugly-stik-60",
                 "milestone": "ready"}
        data = batch(session, batch_id=session * 100 + seq, events=[start, pilot, perf_event(seq + 2)])
        data.update(schema_version=4, notice_version="2026-12-27-hw")
        data["context"]["workload"] = {**dict.fromkeys(insights.WORKLOAD, "unknown"),
                                       "graphics_selection": selection, "gpu_generation": "rtx_30",
                                       "gpu_model": "rtx_3060"}
        return data

    def test_first_start_only_and_workload_changes(self):
        early = self.sample(1)
        late = self.sample(1, "manual", 4)
        late["events"][0]["hardware"]["ram_detail"] = "25_32"
        missing = self.sample(2)
        missing["events"].pop(0)
        missing["context"]["resolution_class"] = "1440p"
        rows = insights.daily_cells([late, early, early, missing, batch(3)])
        self.assertEqual(set(insights.HARDWARE_TABLES), {"mix_" + field for field in insights.HARDWARE})
        self.assertEqual(set(insights.WORKLOAD_TABLES), {"mix_" + field for field in insights.WORKLOAD})
        self.assertEqual([r for r in rows if r[0] == "mix_ram_detail"], [("mix_ram_detail", ("17_24",), 1, {})])
        self.assertIn(("mix_graphics_selection", ("manual",), 1, {}), rows)
        self.assertIn(("mix_graphics_selection", ("automatic",), 2, {}), rows)
        self.assertIn(("mix_gpu_model", ("rtx_3060",), 2, {}), rows)
        self.assertIn(("audience_system", ("pt",), 1, {}), rows)
        cells = {(table, dims): metrics for table, dims, _, metrics in rows}
        self.assertEqual(cells["pilot_all", ("all",)]["ready"], 1)
        self.assertEqual(cells["flight_gpu_model", ("rtx_3060", "vsync_or_fps_cap")]["windows"], 1)
        self.assertEqual(cells["flight_gpu_1080", ("rtx_30", "vsync_or_fps_cap")]["windows"], 1)
        self.assertEqual(cells["flight_gpu", ("nvidia_rtx",)]["windows"], 4)
        for table in ("mix_ram_detail", "mix_gpu_model"):
            with self.assertRaises(ContractError):
                insights.validate_cell(table, ["private"], 20, {})
        with self.assertRaises(ContractError):
            insights.validate_cell("flight_gpu_model", ["rtx_3060", "off"], 20,
                                   cells["flight_gpu_model", ("rtx_3060", "vsync_or_fps_cap")])

    def test_automatic_flight_pacing_and_hardware_floor(self):
        for i in range(21):
            data = self.sample(i)
            data["events"][0]["hardware"]["physical_cores"] = "5_6" if i < 10 else "7_8"
            if i >= 19:
                data["context"].update(vsync="off", fps_cap_bucket="unlimited")
            self.put(data, MONDAY)
        self.roll(MONDAY)
        tables = self.week()["tables"]
        self.assertEqual(tables["mix_physical_cores"]["combined"]["sessions"], 21)
        self.assertEqual(tables["mix_ram_detail"]["published"][0]["sessions"], 21)
        self.assertNotIn("flight_gpu_model", tables)
        self.assertIn("## Hardware at start", insights.render(self.week()))
        for i in (21, 22):
            day = MONDAY + timedelta(days=i - 20)
            self.put(self.sample(i), day)
            self.roll(day)
            table = self.week()["tables"]["flight_gpu_model"]
            self.assertEqual(table["published"], [])
            self.assertEqual(table["combined"]["sessions"], i - 1)
            self.assertTrue(table["combined"]["sessions_lower_bound"])
            self.assertEqual(table["combined"]["metrics"]["windows"], i + 1)
            self.assertIn("## Automatic graphics flight cadence", insights.render(self.week()))


class DisclosureTests(InsightsCase):
    def test_small_cohort_day_folds_unproven_gpu_cells_into_a_safe_row(self):
        day = MONDAY
        self.day_of_sessions(day)
        self.roll(day)
        # Before (daily whole-table rule): one small family suppresses everything.
        self.assertEqual(self.agg.get_day(day.isoformat(), RELEASE, "gpu"), ("suppressed", []))
        # The stored GPU marginals do not prove that different families had distinct sessions.
        # The five small cells only prove 12 session-days. Fold in the eligible 30-session cell.
        table = self.week()["tables"]["flight_gpu"]
        self.assertEqual(table["published"], [])
        self.assertEqual(table["combined"]["sessions"], 30)
        self.assertTrue(table["combined"]["sessions_lower_bound"])
        self.assertEqual(table["combined"]["metrics"]["windows"], 60)

    def test_a_week_pools_days_and_never_leaves_a_withheld_remainder(self):
        for offset in range(7):
            day = MONDAY + timedelta(days=offset)
            self.day_of_sessions(day)
            self.roll(day)
        data = self.week()
        table = data["tables"]["flight_gpu"]
        published = {row["dims"][0]: row["sessions"] for row in table["published"]}
        # The lone small cell (software, 7) is never shown alone or omitted. The smallest eligible cell
        # (nvidia_gtx, 21) joins it. The combined window count includes both cells, even if sessions overlap.
        self.assertEqual(published, {"nvidia_rtx": 210, "amd_radeon": 84, "intel_integrated": 56,
                                     "apple_silicon": 42})
        self.assertEqual(table["combined"]["sessions"], 21)
        self.assertTrue(table["combined"]["sessions_lower_bound"])
        self.assertEqual(table["combined"]["metrics"]["windows"], 28)
        self.assertTrue(all("sessions_by_day" not in row for row in table["published"]))
        self.assertEqual(sum(1 for d in data["days"] if d["status"] == "ready"), 7)
        self.assertEqual(data["insights_version"], 2)
        body = insights.render(data)
        self.assertIn("openrc-telemetry:insights-v2/", body)
        self.assertIn("| nvidia_rtx | 210 |", body)
        self.assertIn("| combined small cells | ≥ 21 |", body)
        self.assertNotIn("software", body)
        self.assertNotIn("nvidia_gtx", body)
        self.assertIn("Operator-only report: do not publish", body)

    def test_ten_sessions_in_two_vehicle_cells_do_not_clear_the_floor(self):
        events = [activity_event(1), activity_event(2, vehicle="jensen-das-ugly-stik-60")]
        self.day_of_sessions(MONDAY, {"nvidia_rtx": 10}, events=events)
        self.roll(MONDAY)
        data = self.week()
        self.assertNotIn("usage_vehicle", data["tables"])
        self.assertNotIn("usage_backend", data["tables"])
        eligible = self.week(floor=10)["tables"]["usage_vehicle"]
        self.assertIsNone(eligible["combined"])
        self.assertEqual([row["sessions"] for row in eligible["published"]], [10, 10])
        self.assertEqual([row["metrics"]["summaries"] for row in eligible["published"]], [10, 10])

    def test_gpu_marginals_can_overlap_across_batches(self):
        for session in range(1, 11):
            self.put(batch(session, batch_id=2 * session, gpu="nvidia_rtx"), MONDAY)
            self.put(batch(session, batch_id=2 * session + 1, gpu="amd_radeon", events=[perf_event(2)]), MONDAY)
        self.roll(MONDAY)
        data = self.week()
        self.assertNotIn("mix_gpu", data["tables"])
        self.assertNotIn("flight_gpu", data["tables"])

    def test_cells_from_different_days_have_an_exact_combined_count(self):
        self.day_of_sessions(MONDAY, {"nvidia_rtx": 11})
        self.roll(MONDAY)
        tuesday = MONDAY + timedelta(days=1)
        self.day_of_sessions(tuesday, {"amd_radeon": 9})
        self.roll(tuesday)
        table = self.week()["tables"]["flight_gpu"]
        self.assertEqual(table["published"], [])
        self.assertEqual(table["combined"]["sessions"], 20)
        self.assertNotIn("sessions_lower_bound", table["combined"])

    def test_daily_maxima_prove_more_sessions_than_weekly_maximum(self):
        aircraft = "jensen-das-ugly-stik-60"
        tuesday = MONDAY + timedelta(days=1)
        self.day_of_sessions(MONDAY, {"nvidia_rtx": 11}, events=[activity_event(1)])
        self.day_of_sessions(MONDAY, {"nvidia_rtx": 1}, events=[activity_event(1, vehicle=aircraft)])
        self.roll(MONDAY)
        self.day_of_sessions(tuesday, {"nvidia_rtx": 1}, events=[activity_event(1)])
        self.day_of_sessions(tuesday, {"nvidia_rtx": 9}, events=[activity_event(1, vehicle=aircraft)])
        self.roll(tuesday)
        table = self.week()["tables"]["usage_vehicle"]
        self.assertEqual(table["published"], [])
        self.assertEqual(table["combined"]["sessions"], 20)
        self.assertTrue(table["combined"]["sessions_lower_bound"])
        self.assertEqual(table["combined"]["metrics"]["summaries"], 22)
        self.assertNotIn("usage_vehicle", self.week(floor=21)["tables"])

    def test_one_forged_odd_batch_no_longer_hides_the_day(self):
        self.day_of_sessions(MONDAY, {"nvidia_rtx": 25})
        self.day_of_sessions(MONDAY, {"software": 1})  # e.g. a single forged batch
        self.roll(MONDAY)
        table = self.week()["tables"]["flight_gpu"]
        # The day is not hidden; the odd cell cannot be isolated: everything is shown as one combined row.
        self.assertEqual(table["published"], [])
        self.assertEqual(table["combined"]["sessions"], 25)
        self.assertTrue(table["combined"]["sessions_lower_bound"])
        self.assertEqual(table["combined"]["metrics"]["windows"], 26)

    def test_floor_bounds_and_private_label(self):
        self.day_of_sessions(MONDAY)
        self.roll(MONDAY)
        with self.assertRaises(ContractError):
            insights.collect(self.agg, WEEK, RELEASE, 9, now=AFTER_WEEK)
        data = self.week(floor=10)
        published = {row["dims"][0] for row in data["tables"]["flight_gpu"]["published"]}
        self.assertEqual(published, {"nvidia_rtx"})
        self.assertIn("Private floor 10", insights.render(data))
        self.assertNotIn("Private floor", insights.render(self.week()))


class AudienceTests(InsightsCase):
    def start(self, session, ui="es", system="en", *, seq=1):
        event = {"name": "session_started", "seq": seq}
        if ui is not None:
            event["audience"] = {"ui_language": ui, "system_language": system}
        body = batch(session, batch_id=1000 * session + seq, events=[event])
        body.update(schema_version=3, notice_version="2026-12-27")
        return body

    def test_first_start_only_with_optional_audience_and_no_cross_tabs(self):
        first = self.start(1, "fr", "other")
        late = self.start(1, seq=2)
        no_start_audience = self.start(2, seq=2)
        legacy = batch(4, events=[{"name": "session_started", "seq": 1}])
        countries = {first["batch_id"]: "co", late["batch_id"]: "de", no_start_audience["batch_id"]: "jp",
                     legacy["batch_id"]: "us"}
        rows = insights.daily_cells([late, first, first, no_start_audience, self.start(2, None),
                                     self.start(3, "unknown", "other"), legacy], countries=countries)
        self.assertNotIn("country", first["events"][0]["audience"])
        self.assertEqual([(table, dims, count, values) for table, dims, count, values in rows
                          if table.startswith("audience_")], [
                              ("audience_country", ("co",), 1, {}),
                              ("audience_country", ("unknown",), 1, {}),
                              ("audience_system", ("other",), 2, {}),
                              ("audience_ui", ("fr",), 1, {}),
                              ("audience_ui", ("unknown",), 1, {}),
                          ])
        self.assertEqual(next(count for table, _, count, _ in rows if table == "pilot_all"), 3)
        self.assertNotIn(first["session_id"], json.dumps(insights.encode_cells(rows)))

    def test_country_estimate_never_comes_from_client_or_malformed_metadata(self):
        payload = self.start(1)
        payload["events"][0]["audience"]["country"] = "us"
        with self.assertRaises(ContractError):
            contracts.validate_body(encode(payload))
        for code in ("zz", "CO", "192.0.2.1", None, [], "unknown"):
            with self.subTest(code=code):
                rows = insights.daily_cells([payload], countries={payload["batch_id"]: code})
                self.assertIn(("audience_country", ("unknown",), 1, {}), rows)

    def test_exclusive_small_groups_clear_floor_without_hiding_major_country(self):
        for i, country in enumerate(["co"] * 22 + ["br"] * 8 + ["us"] * 7 + ["de"] * 7, 1):
            self.put(self.start(i, ui="es" if i <= 22 else "pt", system="unknown"), MONDAY, country=country)
        self.roll(MONDAY)
        data = self.week(floor=22)
        country = data["tables"]["audience_country"]
        self.assertEqual(country["published"], [{"dims": ["co"], "sessions": 22, "metrics": {}}])
        self.assertEqual(country["combined"], {"dims": ["combined small cells"], "sessions": 22, "metrics": {}})
        self.assertEqual(data["tables"]["audience_system"]["published"],
                         [{"dims": ["unknown"], "sessions": 44, "metrics": {}}])
        self.assertEqual([r["dims"] for r in data["tables"]["audience_ui"]["published"]], [["es"], ["pt"]])
        self.assertNotIn("sessions_by_day", json.dumps(data))
        text = insights.render(data)
        self.assertIn("## Audience", text)
        self.assertIn("connection IP", text)
        self.assertIn("| co | 22 |", text)
        self.assertIn("| combined small cells | 22 |", text)
        self.assertNotIn("| br |", text)
        self.assertNotIn("## Audience", insights.render(self.week(floor=45)))
        self.assertEqual(self.agg.get_day(MONDAY.isoformat(), RELEASE, "vehicle"), ("no_data", []))

    def test_lone_country_protected_and_same_token_on_another_day_counted_again(self):
        for i in range(1, 23):
            self.put(self.start(i), MONDAY, country="co")
        self.put(self.start(1, seq=2), MONDAY + timedelta(days=1))
        self.roll(MONDAY)
        self.roll(MONDAY + timedelta(days=1))
        table = self.week(floor=22)["tables"]["audience_country"]
        self.assertEqual(table["published"], [])
        self.assertEqual(table["combined"]["sessions"], 23)

    def test_closed_stored_dimensions_and_duplicate_marginals(self):
        for table, dims in [("audience_country", ["zz"]), ("audience_country", ["CO"]),
                            ("audience_country", ["combined"]), ("audience_ui", ["pt_br"]),
                            ("audience_system", ["us"]), ("audience_ui", ["es", "en"])]:
            with self.subTest(table=table, dims=dims), self.assertRaises(ContractError):
                insights.validate_cell(table, dims, 22, {})
        insights.validate_cell("audience_country", ["combined"], 22, {}, combined=True)
        with self.assertRaises(ContractError):
            insights.validate_cell("audience_country", ["co"], 22, {"language": 9})
        with self.assertRaises(ContractError):
            insights._pool({str(MONDAY): [("audience_country", '["co"]', 11, "{}"),
                                          ("audience_country", '[ "co" ]', 11, "{}")]})


class PilotProgressTests(InsightsCase):
    STIK = "jensen-das-ugly-stik-60"
    CORSAIR = "f4u-corsair-250"

    def payload(self, session, *stages, seq=1, vehicle=STIK, device="rc", release=RELEASE):
        events = [{"name": "session_started", "seq": i} if stage == "start" else
                  {"name": "pilot_progress", "seq": i, "vehicle_id": vehicle, "milestone": stage}
                  for i, stage in enumerate(stages, start=seq)]
        data = batch(session, batch_id=1000 * session + seq, events=events, release=release)
        data.update(schema_version=3, notice_version="2026-12-27")
        data["context"]["input_class"] = device
        return data

    def cells(self, *payloads):
        cells = insights.daily_cells(payloads)
        insights.encode_cells(cells)  # exercise the storage bounds too
        return {(t, d[0]): (sessions, m) for t, d, sessions, m in cells if t in insights.PILOT_TABLES}

    def test_ordered_first_aircraft_and_ready_input_across_batches(self):
        start = self.payload(1, "start", device="keyboard")
        ready = self.payload(1, "ready", "chosen", "takeoff_60_179", seq=2)
        later = self.payload(1, "airborne_30", "airborne_120", "landed", "again", seq=6, device="gamepad")
        other = self.payload(1, "ready", "takeoff_ge180", "airborne_30", seq=10, vehicle=self.CORSAIR)
        cells = self.cells(other, later, ready, start, ready, self.payload(2, "start"), self.payload(3, "ready"))
        self.assertEqual(set(cells), {("pilot_all", "all"), ("pilot_vehicle", self.STIK), ("pilot_input", "rc")})
        count, metrics = cells["pilot_all", "all"]
        self.assertEqual(count, 2)
        self.assertEqual(cells["pilot_vehicle", self.STIK], (1, metrics))
        self.assertEqual(cells["pilot_input", "rc"], (1, metrics))
        self.assertEqual({k for k, v in metrics.items() if v},
                         {"ready", "chosen", "takeoff_60_179", "airborne_30", "airborne_120",
                          "landed", "again", "landed_120", "again_120"})
        with self.assertRaisesRegex(ContractError, "conflicting_event"):
            self.cells(start, ready, self.payload(1, "chosen", seq=2))

    def test_missing_and_out_of_order_stages_cannot_complete_a_long_flight(self):
        no_start = self.payload(1, "ready", "takeoff_lt60")
        old = batch(2, events=[{"seq": 1, "name": "session_started"}])
        self.assertFalse(self.cells(old, no_start, self.payload(2, "ready", seq=2)))
        wrong_plane = self.payload(3, "takeoff_lt60", seq=3, vehicle=self.CORSAIR)
        cells = self.cells(self.payload(1, "ready", "start", "takeoff_ge180"),
                           self.payload(2, "start", "ready", "airborne_120", "landed", "again"),
                           self.payload(3, "start", "ready"), wrong_plane,
                           self.payload(4, "start", "ready", "takeoff_lt60", "takeoff_ge180", "landed",
                                        "airborne_30", "airborne_120", "crash_ground", "again"),
                           self.payload(5, "start", "start", "ready", "takeoff_ge180", "airborne_120", "landed"))
        count, m = cells["pilot_all", "all"]
        self.assertEqual(count, 5)
        self.assertEqual({k: v for k, v in m.items() if v},
                         {"ready": 4, "takeoff_lt60": 1, "takeoff_ge180": 1, "landed": 2, "again": 1})

    def test_crash_ends_flight_and_only_one_response_counts(self):
        cases = [
            ("crash_ground", "reset_after_crash", "home_after_crash", "takeoff_lt60"),
            ("takeoff_60_179", "crash_lt30", "airborne_30", "landed", "home_after_crash"),
            ("takeoff_ge180", "airborne_30", "crash_later", "crash_lt30", "airborne_120"),
            ("home_after_crash", "crash_lt30", "takeoff_lt60", "crash_ground", "crash_later"),
        ]
        cells = self.cells(*(self.payload(i, "start", "ready", *case) for i, case in enumerate(cases)))
        _, m = cells["pilot_all", "all"]
        self.assertEqual({k: v for k, v in m.items() if v},
                         {"ready": 4, "takeoff_lt60": 1, "takeoff_60_179": 1, "takeoff_ge180": 1, "airborne_30": 1,
                          "crash_ground": 1, "crash_lt30": 1, "crash_later": 1, "reset_after_crash": 1,
                          "home_after_crash": 1})

    def test_rollup_keeps_pilot_days_and_releases_separate_and_private(self):
        for session in range(1, 24):
            self.put(self.payload(session, "start", "ready", "takeoff_lt60",
                                  vehicle=self.STIK if session <= 22 else self.CORSAIR), MONDAY)
            self.put(self.payload(session, "airborne_30", seq=4, release="v0.2.8"), MONDAY)
            self.put(self.payload(session, "airborne_30", seq=5), MONDAY + timedelta(days=1))
        self.roll(MONDAY)
        self.roll(MONDAY + timedelta(days=1))
        self.assertEqual(self.agg.get_day(MONDAY.isoformat(), RELEASE, "vehicle"), ("no_data", []))
        self.assertNotIn("pilot_all", self.week(floor=24)["tables"])
        self.assertNotIn("pilot_vehicle", self.week(floor=23)["tables"])
        data = self.week(floor=22)
        row = data["tables"]["pilot_vehicle"]["combined"]
        self.assertEqual((row["sessions"], row["metrics"]["ready"], row["metrics"]["airborne_30"]), (22, 23, 0))
        self.assertTrue(row["sessions_lower_bound"])
        insights.validate_cell("pilot_vehicle", ["combined"], row["sessions"], row["metrics"])
        text = insights.render(data)
        self.assertIn("## Pilot experience", text)
        self.assertIn("| all | 23 | 23 | 0 | 23 / 0 / 0 | 0 / 0 |", text)
        for private in (self.CORSAIR, self.STIK, batch(1)["session_id"], "sessions_by_day"):
            self.assertNotIn(private, text + json.dumps(data))
        other = insights.collect(self.agg, WEEK, "v0.2.8", 22, now=AFTER_WEEK)
        self.assertNotIn("pilot_all", other["tables"])
        self.assertNotIn("Pilot experience", insights.render(other))

    def test_corrupt_funnel_totals_are_refused(self):
        m = dict.fromkeys(insights.PILOT_METRICS, 0)
        m.update(ready=2, takeoff_lt60=1, landed=1)
        for field in ("ready", "airborne_120", "landed_120", "again_120", "crash_lt30", "home_after_crash"):
            with self.subTest(field=field), self.assertRaises(ContractError):
                insights.validate_cell("pilot_all", ("all",), 2, {**m, field: m[field] + 1})


class ContextTablesTest(InsightsCase):
    def test_context_dimensions_usage_and_errors(self):
        events = [perf_event(1), activity_event(2, seconds=300),
                  {"name": "error_count", "seq": 3, "category": "asset_load_failed", "count": 2}]
        self.day_of_sessions(MONDAY, {"nvidia_rtx": 20}, events=events,
                             context={"vsync": "off", "fps_cap_bucket": "unlimited", "resolution_class": "1440p"})
        self.day_of_sessions(MONDAY, {"nvidia_rtx": 20}, events=[perf_event(1, mode="home", vehicle="none")])
        self.roll(MONDAY)
        tables = self.week()["tables"]
        rows = lambda t: {tuple(r["dims"]): r for r in tables[t]["published"]}  # noqa: E731
        self.assertEqual(rows("flight_pacing")[("unlimited",)]["sessions"], 20)
        self.assertEqual(insights.cap_class({"vsync": "on", "fps_cap_bucket": "unlimited"}), "vsync_or_fps_cap")
        self.assertEqual(insights.cap_class({"vsync": "off", "fps_cap_bucket": "121_plus"}), "vsync_or_fps_cap")
        self.assertEqual(insights.cap_class({"vsync": "unknown", "fps_cap_bucket": "unlimited"}), "unknown")
        self.assertEqual(rows("flight_resolution")[("1440p",)]["metrics"]["windows"], 20)
        self.assertIn(("windows", "opengl3"), rows("flight_platform"))
        self.assertEqual(rows("menus")[("home",)]["sessions"], 20)
        usage = rows("usage_vehicle")[("f4u-corsair-250",)]["metrics"]
        self.assertEqual((usage["summaries"], usage["active_seconds"], usage["takeoffs"]), (20, 6000, 20))
        self.assertEqual(rows("errors")[("asset_load_failed",)]["metrics"]["count"], 40)
        # v1 activity summaries carry no physics backend: they count as "unknown" in the v2 backend table.
        self.assertEqual(rows("usage_backend")[("f4u-corsair-250", "unknown")]["metrics"]["summaries"], 20)
        # Session mix counts every session once per cell, whatever events it sent.
        self.assertEqual(rows("mix_gpu")[("nvidia_rtx",)]["sessions"], 40)
        self.assertEqual(rows("mix_input")[(CONTEXT["input_class"],)]["sessions"], 40)
        body = insights.render(self.week())
        for heading in ("Flight frame cadence", "Vehicle usage", "Software errors", "Hardware and settings mix"):
            self.assertIn(heading, body)

    def test_v2_physics_backend_table(self):
        """Schema v2: one usage_backend cell per (vehicle, backend), capped per session like usage_vehicle."""
        def payload(session, backend):
            body = batch(session, events=[{**activity_event(1), "physics_backend": backend}])
            body.update(schema_version=2, notice_version="2026-11-20")
            return body
        payloads = [payload(i, "native") for i in range(1, 4)] + [payload(9, "reference_stale")]
        cells = {(t, d): (sessions, m) for t, d, sessions, m in insights.daily_cells(payloads)}
        self.assertEqual(cells[("usage_backend", ("f4u-corsair-250", "native"))][0], 3)
        self.assertEqual(cells[("usage_backend", ("f4u-corsair-250", "reference_stale"))][1]["summaries"], 1)
        self.assertEqual(cells[("usage_vehicle", ("f4u-corsair-250",))][1]["summaries"], 4)
        for (table, dims), (sessions, metrics) in cells.items():
            insights.validate_cell(table, dims, sessions, metrics)

    def test_cells_hold_no_identifiers_and_rollup_is_idempotent(self):
        self.day_of_sessions(MONDAY, {"nvidia_rtx": 20})
        self.roll(MONDAY)
        first = self.agg.get_cells(MONDAY.isoformat(), RELEASE)
        self.roll(MONDAY)
        self.assertEqual(self.agg.get_cells(MONDAY.isoformat(), RELEASE), first)
        with self.agg.connection() as conn:
            dump = "\n".join(conn.iterdump())
        self.assertNotIn(batch(1)["session_id"], dump)
        self.assertNotIn(batch(1, batch_id=1)["batch_id"], dump)

    def test_corrupt_stored_cells_are_refused(self):
        self.day_of_sessions(MONDAY, {"nvidia_rtx": 20})
        self.roll(MONDAY)
        with self.agg.transaction() as conn:
            conn.execute("UPDATE daily_cells SET dims='[\"Robert; DROP\"]' WHERE tbl='mix_gpu'")
        with self.assertRaises(ContractError):
            self.week()

    def test_gpu_report_public_daily_form_is_unchanged(self):
        # The daily whole-table form stays the conservative public form and keeps reference equivalence.
        self.day_of_sessions(MONDAY, {"nvidia_rtx": 20})
        self.roll(MONDAY)
        self.assertEqual(self.agg.get_day(MONDAY.isoformat(), RELEASE, "gpu")[0], "ready")
        self.assertTrue(callable(gpu_report))

    def test_cli_json_and_markdown(self):
        self.day_of_sessions(MONDAY, {"nvidia_rtx": 20})
        self.roll(MONDAY)
        env = {"OPENRC_TELEMETRY_DATA_DIR": str(self.dir), "OPENRC_TELEMETRY_SCHEMA_DIR": str(SCHEMA_DIR)}
        import os
        saved = {k: os.environ.get(k) for k in env}
        os.environ.update(env)
        try:
            out, err = io.StringIO(), io.StringIO()
            with redirect_stdout(out), redirect_stderr(err):
                code = main(["insights", "--week", WEEK, "--release", RELEASE, "--format", "json"])
            self.assertEqual(code, 0)
            payload = json.loads(out.getvalue())
            self.assertEqual(payload["data"]["tables"]["flight_gpu"]["published"][0]["sessions"], 20)
            self.assertEqual(len(payload["digest"]), 64)
        finally:
            for key, value in saved.items():
                if value is None:
                    os.environ.pop(key, None)
                else:
                    os.environ[key] = value


class ReleasePatternTests(unittest.TestCase):
    def test_prefixes_match_a_series_only(self):
        allowed = ReleasePatterns({"v0.3.*", "v0.2.9"})
        for tag in ("v0.3.0", "v0.3.12", "v0.3.0-beta.1", "v0.2.9"):
            self.assertIn(tag, allowed)
        for tag in ("v0.4.0", "v0.2.10", "v0.30.0", None):
            self.assertNotIn(tag, allowed)
        self.assertIn("v0.3.1", allowed | ReleasePatterns())
        self.assertIn("v0.3.1", frozenset() | allowed)  # reflected union keeps prefixes

    def test_bad_patterns_refuse_to_start(self):
        for value in ("*", "v*", "v0.3*", "0.3.*", "v0.3.1.*"):
            with self.assertRaises(SystemExit):
                Config.from_env({"OPENRC_TELEMETRY_RELEASES": value})
        config = Config.from_env({"OPENRC_TELEMETRY_RELEASES": "v0.3.*, v0.2.9"})
        self.assertIn("v0.3.7", config.releases)

    def test_ingest_and_check_release_honour_prefixes(self):
        from starlette.testclient import TestClient
        from openrc_telemetry.cli import check_release_tag
        from openrc_telemetry.ingress import create_app
        from .support import FIXTURE, make_config
        with TempDir() as directory:
            config = make_config(directory, releases=ReleasePatterns({"v0.2.*"}))
            client = TestClient(create_app(config))
            response = client.post("/v1/batches", content=encode(batch(1, release="v0.2.7")),
                                   headers={"Content-Type": "application/json"})
            self.assertEqual(response.status_code, 202)
            response = client.post("/v1/batches", content=encode(batch(2, release="v0.3.0")),
                                   headers={"Content-Type": "application/json"})
            self.assertEqual(response.status_code, 422)
            self.assertEqual(check_release_tag(config, "v0.2.11", FIXTURE)[0], True)
            self.assertEqual(check_release_tag(config, "v0.3.0", FIXTURE)[0], False)


if __name__ == "__main__":
    unittest.main()
