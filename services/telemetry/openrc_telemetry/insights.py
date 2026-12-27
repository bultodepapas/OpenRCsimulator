"""TELEM-16/17: ID-free daily cells for several context dimensions and a weekly operator report.

Rollup stores every daily cell with its distinct-session count in the operator-only aggregate database (no session
or batch identifier, no free text). Disclosure control happens when a week is reported: cells are pooled over the
closed days of the week and each cell is published only if it reaches the floor (default 20 session-day
observations). Cells below the floor are folded into one combined row when its proven session-day count reaches
the floor. The weekly computation uses a lower bound for combined cells that may share session-days.

Counts are session-day observations: a temporary session token is counted once per UTC day and cell.

Operator-only: tables share sessions (nested dimensions can still be differenced) and the weekly floor counts
session-days, not machines. Public summaries use the conservative report.py form, never both for one week.
"""
from __future__ import annotations

from datetime import datetime, timezone
from hashlib import sha256
import json
import re

from .audience import COUNTRIES, HARDWARE, LANGUAGES, WORKLOAD
from .contract import HISTOGRAM_UPPER_US, ContractError
from .report import (FIRST_ABOVE_33_MS, FIRST_ABOVE_50_MS, FIRST_ABOVE_100_MS, check_release, parse_week,
                     week_closed)
from .rollup import MIN_TOKENS, WINDOW_CAP, unique_events

PRIVATE_MIN_FLOOR = 10  # operator-only reports may go down to 10; anything published publicly uses MIN_TOKENS
HIST_LEN = len(HISTOGRAM_UPPER_US)
VALUE_RE = re.compile(r"^[a-z0-9][a-z0-9_.:-]{0,47}$")
MAX_REPORT_BYTES = 48 * 1024


def cap_class(context):
    """Whether frame pacing is limited by VSync or an FPS cap (a refresh band alone leaves the limit
    unknown); `unlimited` only when VSync is off and no cap is set."""
    vsync, cap = context["vsync"], context["fps_cap_bucket"]
    if vsync in ("on", "adaptive", "mailbox") or cap in ("le30", "31_60", "61_120", "121_plus"):
        return "vsync_or_fps_cap"
    if vsync == "off" and cap == "unlimited":
        return "unlimited"
    return "unknown"


# Cadence tables: complete steady windows with observed draw counts.
FLIGHT_TABLES = {
    "flight_gpu": ("GPU family", lambda c, e: (c["gpu_family"],)),
    "flight_pacing": ("Frame pacing limit", lambda c, e: (cap_class(c),)),
    "flight_resolution": ("Resolution class", lambda c, e: (c["resolution_class"],)),
    "flight_platform": ("OS / graphics driver", lambda c, e: (c["os_family"], c["driver"])),
    "flight_vehicle": ("Vehicle", lambda c, e: (e["vehicle_id"],)),
}
MENU_TABLE = ("menus", "Screen", lambda c, e: (e["mode"],))
# Session mix tables: every session seen that day, once per cell.
MIX_TABLES = {
    "mix_os": ("OS", lambda c: (c["os_family"], c["architecture"])),
    "mix_cpu": ("CPU family / threads", lambda c: (c["cpu_family"], c["logical_threads_bucket"])),
    "mix_ram": ("RAM (GiB)", lambda c: (c["ram_gib_bucket"],)),
    "mix_gpu": ("GPU family", lambda c: (c["gpu_family"],)),
    "mix_renderer": ("Renderer / driver", lambda c: (c["renderer"], c["driver"])),
    "mix_display": ("Resolution class", lambda c: (c["resolution_class"],)),
    "mix_pacing": ("Frame pacing limit", lambda c: (cap_class(c),)),
    "mix_graphics": ("Graphics settings", lambda c: (c["graphics_profile"],)),
    "mix_input": ("Input", lambda c: (c["input_class"],)),
}
# TELEM-29: start-only hardware categories are exclusive within a release and receipt day.
# Workload can change within a session. Give each field its own marginal, never a PC profile.
HARDWARE_TABLES = {
    "mix_cpu_series": "CPU series", "mix_physical_cores": "Physical cores", "mix_ram_detail": "Usable RAM (GiB)",
    "mix_gpu_type": "Graphics adapter type", "mix_vram_capacity": "Dedicated VRAM (GiB) or memory type",
    "mix_os_series": "OS series", "mix_form_factor": "Computer type",
}
WORKLOAD_TABLES = {
    "mix_gpu_generation": "GPU generation", "mix_gpu_model": "GPU model", "mix_window_size": "Window size",
    "mix_display_class": "Display pixel class", "mix_render_class": "3D render pixel class",
    "mix_refresh_hz": "Refresh rate (Hz)", "mix_window_mode": "Window mode", "mix_scaling": "Scaling method",
    "mix_render_scale": "Render scale (%)", "mix_scene_detail": "Scene detail", "mix_shadows": "Shadows",
    "mix_msaa": "MSAA", "mix_graphics_selection": "Graphics selection",
}
HARDWARE_FLIGHT_TABLES = {
    "flight_gpu_1080": "Automatic 1080p window class by GPU generation and frame pacing",
    "flight_gpu_model": "Automatic 1080p window class by GPU model and frame pacing",
}
DETAIL_VALUES = {f"mix_{k}": v for k, v in {**HARDWARE, **WORKLOAD}.items()}
FLIGHT_GPU_FIELDS = {"flight_gpu_1080": "gpu_generation", "flight_gpu_model": "gpu_model"}

# TELEM-28: separate partitions for the receiver's country estimate and two client language categories.
AUDIENCE_TABLES = {
    "audience_country": ("Country", "country", COUNTRIES | {"unknown"}),
    "audience_ui": ("Interface language", "ui_language", LANGUAGES),
    "audience_system": ("System language", "system_language", LANGUAGES),
}
USAGE_TABLE, ERROR_TABLE = "usage_vehicle", "errors"
# Schema v2 (2026-11-20): which physics backend each activity ran; v1 summaries count as "unknown".
BACKEND_TABLE = "usage_backend"
CADENCE_METRICS = ("windows", "interval_sum_us", "rendered_frames", "interval_count", "excluded_gap_count")
USAGE_METRICS = ("summaries", "complete_summaries", "active_seconds", "simulated_seconds", "classified_summaries",
                 "takeoffs", "landings", "aircraft_crashes")
PILOT_TABLES = {"pilot_all": "Admitted sessions", "pilot_vehicle": "First aircraft", "pilot_input": "Initial input"}
TAKEOFFS = ("takeoff_lt60", "takeoff_60_179", "takeoff_ge180")
CRASHES = ("crash_ground", "crash_lt30", "crash_later")
AFTER_CRASH = ("reset_after_crash", "home_after_crash")
PILOT_METRICS = ("ready", "chosen", *TAKEOFFS, "airborne_30", "airborne_120", "landed", "again",
                 "landed_120", "again_120", *CRASHES, *AFTER_CRASH)
TITLES = {**{k: v[0] for k, v in FLIGHT_TABLES.items()}, MENU_TABLE[0]: MENU_TABLE[1],
          **{k: v[0] for k, v in AUDIENCE_TABLES.items()},
          **{k: v[0] for k, v in MIX_TABLES.items()}, USAGE_TABLE: "Vehicle",
          BACKEND_TABLE: "Vehicle / physics backend", ERROR_TABLE: "Error category", **PILOT_TABLES,
          **HARDWARE_TABLES, **WORKLOAD_TABLES, **HARDWARE_FLIGHT_TABLES}
KINDS = {**{k: "cadence" for k in FLIGHT_TABLES}, MENU_TABLE[0]: "cadence", **{k: "mix" for k in MIX_TABLES},
         **{k: "mix" for k in AUDIENCE_TABLES}, **{k: "mix" for k in DETAIL_VALUES},
         **{k: "cadence" for k in HARDWARE_FLIGHT_TABLES},
         USAGE_TABLE: "usage", BACKEND_TABLE: "usage", ERROR_TABLE: "errors", **{k: "pilot" for k in PILOT_TABLES}}


def _metric_names(table):
    kind = KINDS[table]
    if kind == "cadence":
        return CADENCE_METRICS + tuple(f"hist{i}" for i in range(HIST_LEN))
    if kind == "usage":
        return USAGE_METRICS
    if kind == "pilot":
        return PILOT_METRICS
    if kind == "errors":
        return ("count",)
    return ()


def _pilot_progress(first, start_seq):
    """Reach each stage at most once, in client sequence order. Missing receipts never imply a later stage."""
    if "ready" not in first or first["ready"][0] <= start_seq:
        return set()
    ready_seq, aircraft, _ = first["ready"]
    reached = {"ready"}
    flying = crashed = False
    for stage, (seq, vehicle, _) in sorted(first.items(), key=lambda item: item[1][0]):
        if seq <= ready_seq or vehicle != aircraft:
            continue
        if crashed:
            if stage in AFTER_CRASH:
                reached.add(stage)
                break
        elif "landed" in reached:
            if stage == "again":
                reached.add(stage)
                if "landed_120" in reached:
                    reached.add("again_120")
                break
        elif stage == "chosen" and not flying:
            reached.add(stage)
        elif stage in TAKEOFFS and not flying:
            reached.add(stage)
            flying = True
        elif stage == "airborne_30" and flying:
            reached.add(stage)
        elif stage == "airborne_120" and "airborne_30" in reached:
            reached.add(stage)
        elif stage == "landed" and flying:
            reached.add(stage)
            if "airborne_120" in reached:
                reached.add("landed_120")
        elif ((stage == "crash_ground" and not flying)
              or (stage == "crash_lt30" and flying and "airborne_30" not in reached)
              or (stage == "crash_later" and "airborne_30" in reached)):
            reached.add(stage)
            crashed = True
    return reached


def daily_cells(payloads, *, countries=None):
    """Cells for one closed day and release. The optional batch ID to country map comes from the receiver."""
    cells = {}
    countries = countries or {}

    def cell(table, dims):
        key = (table, dims)
        if key not in cells:
            cells[key] = {"sessions": set(), "metrics": dict.fromkeys(_metric_names(table), 0), "per_session": {}}
        return cells[key]

    for payload in payloads:
        context, session = payload["context"], payload["session_id"]
        for table, (_title, dims_of) in MIX_TABLES.items():
            cell(table, dims_of(context))["sessions"].add(session)
        if payload["schema_version"] == 4:
            for key, value in context["workload"].items():
                cell(f"mix_{key}", (value,))["sessions"].add(session)
    starts, pilots = {}, {}
    for payload, event in unique_events(payloads):
        context, session, name = payload["context"], payload["session_id"], event["name"]
        if payload["schema_version"] in (3, 4) and name == "session_started":
            # Uploads may arrive out of order. Never use a later start to fill missing audience data.
            if session not in starts or event["seq"] < starts[session][0]:
                audience = event.get("audience")
                if audience is not None:
                    country = countries.get(payload["batch_id"])
                    if not isinstance(country, str) or country not in COUNTRIES:
                        country = "unknown"
                    audience = {**audience, "country": country}
                starts[session] = (event["seq"], audience, event.get("hardware"))
        elif payload["schema_version"] in (3, 4) and name == "pilot_progress":
            # Keep one small tuple per closed milestone, even for a client sending many repeated claims.
            first = pilots.setdefault(session, {})
            stage = event["milestone"]
            if stage not in first or event["seq"] < first[stage][0]:
                first[stage] = (event["seq"], event["vehicle_id"], context["input_class"])
        elif name == "performance_window":
            if (event["phase"] != "steady" or not event["window_complete"]
                    or event["draw_counter_status"] != "observed"):
                continue
            if event["mode"] == "flight":
                targets = [(t, dims_of(context, event)) for t, (_title, dims_of) in FLIGHT_TABLES.items()]
                workload = context.get("workload", {})
                if context["resolution_class"] == "1080p" and workload.get("graphics_selection") == "automatic":
                    targets.extend((table, (workload[field], cap_class(context)))
                                   for table, field in FLIGHT_GPU_FIELDS.items())
            else:
                targets = [(MENU_TABLE[0], MENU_TABLE[2](context, event))]
            for table, dims in targets:
                entry = cell(table, dims)
                seen = entry["per_session"].get(session, 0)
                if seen >= WINDOW_CAP:
                    continue
                entry["per_session"][session] = seen + 1
                entry["sessions"].add(session)
                m = entry["metrics"]
                m["windows"] += 1
                m["interval_sum_us"] += int(event["interval_sum_us"])
                m["rendered_frames"] += int(event["rendered_frames"])
                m["interval_count"] += int(event["interval_count"])
                m["excluded_gap_count"] += int(event["excluded_gap_count"])
                for i, count in enumerate(event["interval_histogram"]):
                    m[f"hist{i}"] += int(count)
        elif name == "activity_summary":
            backend = event.get("physics_backend", "unknown")
            for table, dims in ((USAGE_TABLE, (event["vehicle_id"],)), (BACKEND_TABLE, (event["vehicle_id"], backend))):
                entry = cell(table, dims)
                seen = entry["per_session"].get(session, 0)
                if seen >= WINDOW_CAP:
                    continue
                entry["per_session"][session] = seen + 1
                entry["sessions"].add(session)
                m = entry["metrics"]
                m["summaries"] += 1
                m["complete_summaries"] += 1 if event["complete_observation"] else 0
                m["active_seconds"] += int(event["active_seconds"])
                m["simulated_seconds"] += int(event["simulated_seconds"])
                if event["classification"] == "accepted_fixed_wing":
                    m["classified_summaries"] += 1
                    for field in ("takeoffs", "landings", "aircraft_crashes"):
                        m[field] += int(event[field] or 0)
        elif name == "error_count":
            entry = cell(ERROR_TABLE, (event["category"],))
            entry["sessions"].add(session)
            entry["metrics"]["count"] += int(event["count"])
    for session, (start_seq, audience, hardware) in starts.items():
        if hardware is not None:
            for key, value in hardware.items():
                cell(f"mix_{key}", (value,))["sessions"].add(session)
        if audience is not None:
            for table, (_, key, _) in AUDIENCE_TABLES.items():
                cell(table, (audience[key],))["sessions"].add(session)
        first = pilots.get(session, {})
        reached = _pilot_progress(first, start_seq)
        targets = [("pilot_all", ("all",))]
        if reached:
            _, vehicle, input_class = first["ready"]
            targets.extend([("pilot_vehicle", (vehicle,)), ("pilot_input", (input_class,))])
        for table, dims in targets:
            entry = cell(table, dims)
            entry["sessions"].add(session)
            for stage in reached:
                entry["metrics"][stage] += 1
    return [(table, dims, len(entry["sessions"]), entry["metrics"])
            for (table, dims), entry in sorted(cells.items()) if entry["sessions"]]


def validate_cell(table, dims, sessions, metrics, *, combined=False):
    """Bounds for a stored cell; a corrupt or foreign row is refused instead of reported."""
    if table not in KINDS or type(sessions) is not int or not 1 <= sessions <= 10**9:
        raise ContractError("insight_cell")
    if (not isinstance(dims, (list, tuple)) or not 1 <= len(dims) <= 3
            or not all(isinstance(v, str) and VALUE_RE.fullmatch(v) for v in dims)):
        raise ContractError("insight_cell")
    names = _metric_names(table)
    if not isinstance(metrics, dict) or set(metrics) != set(names):
        raise ContractError("insight_cell")
    if any(type(metrics[n]) is not int or not 0 <= metrics[n] <= 10**15 for n in names):
        raise ContractError("insight_cell")
    if table in AUDIENCE_TABLES:
        allowed = {"combined"} if combined else AUDIENCE_TABLES[table][2]
        if len(dims) != 1 or dims[0] not in allowed:
            raise ContractError("insight_cell")
    if table in DETAIL_VALUES or table in FLIGHT_GPU_FIELDS:
        if combined:
            valid = tuple(dims) == ("combined",)
        elif table in DETAIL_VALUES:
            valid = len(dims) == 1 and dims[0] in DETAIL_VALUES[table]
        else:
            valid = (len(dims) == 2 and dims[0] in WORKLOAD[FLIGHT_GPU_FIELDS[table]]
                     and dims[1] in {"vsync_or_fps_cap", "unlimited", "unknown"})
        if not valid:
            raise ContractError("insight_cell")
    if KINDS[table] == "cadence":
        hist = sum(metrics[f"hist{i}"] for i in range(HIST_LEN))
        if hist != metrics["interval_count"] or metrics["windows"] < 1 or metrics["interval_sum_us"] < 1:
            raise ContractError("insight_cell")
    if KINDS[table] == "pilot":
        m = metrics
        takeoffs = sum(m[k] for k in TAKEOFFS)
        # A conservative combined row can prove fewer sessions than its ready count.
        folded = dims[0] == "combined"
        if (len(dims) != 1 or (table == "pilot_all") != (dims[0] == "all")
                or (table != "pilot_all" and m["ready"] < sessions)
                or (not folded and m["ready"] > sessions)
                or m["chosen"] > m["ready"]
                or takeoffs + m["crash_ground"] > m["ready"]
                or not m["airborne_120"] <= m["airborne_30"] <= takeoffs - m["crash_lt30"]
                or not m["again"] <= m["landed"] <= takeoffs - m["crash_lt30"] - m["crash_later"]
                or not m["again_120"] <= m["landed_120"] <= m["airborne_120"]
                or not 0 <= m["again"] - m["again_120"] <= m["landed"] - m["landed_120"] <= takeoffs - m["airborne_120"]
                or m["crash_later"] + m["landed_120"] > m["airborne_30"]
                or sum(m[k] for k in AFTER_CRASH) > sum(m[k] for k in CRASHES)):
            raise ContractError("insight_cell")


def encode_cells(cells):
    """Storage form: [(table, dims_json, sessions, metrics_json)]."""
    out = []
    for table, dims, sessions, metrics in cells:
        validate_cell(table, list(dims), sessions, metrics)
        out.append((table, json.dumps(list(dims), separators=(",", ":")), sessions,
                    json.dumps(metrics, sort_keys=True, separators=(",", ":"))))
    return out


def _pool(daily_rows):
    """Pool each cell over receipt days while keeping daily counts for disclosure."""
    pooled = {}
    for day, rows in daily_rows.items():
        for table, dims_json, sessions, metrics_json in rows:
            dims, metrics = json.loads(dims_json), json.loads(metrics_json)
            validate_cell(table, dims, sessions, metrics)
            entry = pooled.setdefault(table, {}).setdefault(tuple(dims), {
                "sessions": 0, "sessions_by_day": {}, "metrics": dict.fromkeys(_metric_names(table), 0)})
            if table in AUDIENCE_TABLES and day in entry["sessions_by_day"]:
                raise ContractError("insight_cell")
            entry["sessions"] += sessions
            entry["sessions_by_day"][day] = sessions
            for name, value in metrics.items():
                entry["metrics"][name] += value
    return pooled


def _combined_session_floor(rows, exclusive=False):
    if exclusive:
        # Only for a single release with exactly one value per token and receipt day in this table.
        return sum(row["sessions"] for row in rows)
    # A token can appear in several cells on one day, even for context fields from different batches.
    # Each day's union contains at least its largest cell. Different days contribute separate session-days.
    largest = {}
    for row in rows:
        for day, count in row["sessions_by_day"].items():
            largest[day] = max(largest.get(day, 0), count)
    return sum(largest.values())


def _disclose(cells, floor, *, exclusive=False):
    """Disclose a complete set of cells, with small cells folded together, or withhold the table."""
    rows = sorted(({"dims": list(dims), **entry} for dims, entry in cells.items()),
                  key=lambda row: (row["sessions"], row["dims"]))
    published = [row for row in rows if row["sessions"] >= floor]
    small = [row for row in rows if row["sessions"] < floor]
    combined = None
    if small:
        sessions = _combined_session_floor(small, exclusive)
        if sessions < floor or len(small) < 2:
            if not published:
                return [], None
            small.append(published.pop(0))  # one already eligible row is enough to clear the floor
            sessions = _combined_session_floor(small, exclusive)
        metrics = dict.fromkeys(small[0]["metrics"], 0)
        for row in small:
            for name, value in row["metrics"].items():
                metrics[name] += value
        combined = {"dims": ["combined small cells"], "sessions": sessions, "metrics": metrics}
        if sessions < sum(row["sessions"] for row in small):
            combined["sessions_lower_bound"] = True
    # Day-level marginals stay internal. Published named cells contain their exact per-cell counts.
    for row in published:
        del row["sessions_by_day"]
    return sorted(published, key=lambda row: row["dims"]), combined


def collect(agg, week, release_id, floor=MIN_TOKENS, *, now=None):
    if type(floor) is not int or floor < PRIVATE_MIN_FLOOR:
        raise ContractError("cohort_floor")
    days = [d.isoformat() for d in parse_week(week)]
    check_release(release_id)
    stamp = now if now is not None else datetime.now(timezone.utc).timestamp()
    today = datetime.fromtimestamp(stamp, timezone.utc).date().isoformat()
    rows, covered = {}, []
    for day in days:
        status = agg.cells_status(day, release_id)
        covered.append({"day": day, "status": status or "missing",
                        "ingress_coverage": "pending" if day >= today else agg.ingress_coverage(day)})
        if status == "ready":
            rows[day] = agg.get_cells(day, release_id)
    tables = {}
    for table, cells in _pool(rows).items():
        published, combined = _disclose(cells, floor, exclusive=table in AUDIENCE_TABLES or table in HARDWARE_TABLES)
        if published or combined:
            tables[table] = {"published": published, "combined": combined}
    return {"insights_version": 2, "week": week, "release_id": release_id, "floor": floor,
            "week_closed": week_closed(week, stamp),
            "days": covered, "tables": tables}


def _cadence_columns(m):
    total = sum(m[f"hist{i}"] for i in range(HIST_LEN)) or 1
    over = lambda first: sum(m[f"hist{i}"] for i in range(first, HIST_LEN))  # noqa: E731
    fps = m["rendered_frames"] * 1_000_000 / m["interval_sum_us"]
    hitches = over(FIRST_ABOVE_100_MS) * 60_000_000 / m["interval_sum_us"]
    minutes = m["interval_sum_us"] / 60_000_000
    return (f"{minutes:.0f}", f"{fps:.1f}", f"{100 * over(FIRST_ABOVE_33_MS) / total:.1f}%",
            f"{100 * over(FIRST_ABOVE_50_MS) / total:.1f}%", f"{hitches:.2f}")


def _row_cells(kind, row):
    m, label = row["metrics"], " / ".join(row["dims"])
    sessions = str(row["sessions"])
    if row.get("sessions_lower_bound"):
        sessions = f"≥ {sessions}"
    if kind == "cadence":
        return [label, sessions, *_cadence_columns(m)]
    if kind == "usage":
        hours = m["active_seconds"] / 3600
        rates = "-"
        if m["classified_summaries"]:
            rates = f"{m['takeoffs']} / {m['landings']} / {m['aircraft_crashes']}"
        return [label, sessions, str(m["summaries"]), f"{hours:.1f}", rates]
    if kind == "errors":
        return [label, sessions, str(m["count"])]
    if kind == "pilot":
        def counts(*keys):
            return " / ".join(str(m[k]) for k in keys)
        return [label, sessions, str(m["ready"]), str(m["chosen"]), counts(*TAKEOFFS),
                counts("airborne_30", "airborne_120"), counts("landed", "again"), counts("landed_120", "again_120"),
                counts(*CRASHES), counts(*AFTER_CRASH)]
    return [label, sessions]


HEADERS = {
    "cadence": ["{title}", "Session-days", "Observed minutes", "FPS estimate", "Intervals > 33.3 ms",
                "Intervals > 50 ms", "Intervals > 100 ms per minute"],
    "usage": ["{title}", "Session-days", "Activity summaries", "Active hours", "Takeoffs / landings / crashes"],
    "errors": ["{title}", "Session-days", "Occurrences"],
    "mix": ["{title}", "Session-days"],
    "pilot": ["{title}", "Session-days", "Ready", "Chosen", "Takeoff <60 / 60–179 / ≥180 s",
              "Airborne 30 / 120 s", "Landed / flew again", "Landed / flew again after 120 s",
              "Crash ground / <30 s / later", "Reset / Home after crash"],
}
SECTIONS = [
    ("Flight frame cadence", list(FLIGHT_TABLES)),
    ("Menu and workshop frame cadence", [MENU_TABLE[0]]),
    ("Vehicle usage", [USAGE_TABLE, BACKEND_TABLE]),
    ("Software errors", [ERROR_TABLE]),
    ("Hardware and settings mix", list(MIX_TABLES)),
]


def render(data):
    ready = sum(1 for d in data["days"] if d["status"] == "ready")
    lines = [
        f"<!-- openrc-telemetry:insights-v{data['insights_version']}/{data['week']}/{data['release_id']} -->",
        "# OpenRC telemetry weekly insights",
        "",
        f"ISO week: {data['week']} · Release: {data['release_id']} · Rolled-up days: {ready} of 7"
        f"{'' if data['week_closed'] else ' · week still open (figures can change)'} · Cell floor: {data['floor']}",
        "",
        "**Operator-only report: do not publish.** Its tables share the same sessions, so comparing tables can "
        "reveal small groups, and the floor counts session-days (a new temporary session starts at each launch, "
        "every UTC day and every four hours), so one very active player can fill a cell. Public summaries use the "
        "conservative weekly report instead, never both for the same week.",
        "",
        "Counts are session-day observations, not players or machines; observations cover consenting sessions only "
        f"and are not representative. A cell is shown with at least {data['floor']} session-days; smaller cells, "
        "with the smallest shown cell when needed, form one combined row, and a table below the floor is not shown. "
        "A combined count marked ≥ is a lower bound. Individual cells can share session-days. "
        "FPS is an engine render-cadence estimate; intervals over 5 s are excluded, so these figures understate "
        "freezes. VSync or an FPS cap limits cadence by design: compare rows within the same frame-pacing class.",
    ]
    if data["floor"] < MIN_TOKENS:
        lines += ["", f"**Private floor {data['floor']} (below the public floor of {MIN_TOKENS}): do not publish "
                  "this report outside the operations repository.**"]
    lines += ["", "## Day coverage", "", "| UTC day | Cells | Receiver coverage |", "| --- | --- | --- |"]
    lines += [f"| {d['day']} | {d['status']} | {d.get('ingress_coverage', 'unknown')} |" for d in data["days"]]
    sections = SECTIONS
    if PILOT_TABLES.keys() & data["tables"].keys():  # Preserve the body and digest of older reports.
        sections = [*sections, ("Pilot experience", list(PILOT_TABLES))]
    if AUDIENCE_TABLES.keys() & data["tables"].keys():
        sections = [*sections, ("Audience", list(AUDIENCE_TABLES))]
    for heading, entries in (("Hardware at start", HARDWARE_TABLES), ("Graphics workload", WORKLOAD_TABLES),
                             ("Automatic graphics flight cadence", HARDWARE_FLIGHT_TABLES)):
        if entries.keys() & data["tables"].keys():
            sections = [*sections, (heading, list(entries))]
    for heading, tables in sections:
        lines += ["", f"## {heading}"]
        if tables[0] in PILOT_TABLES:
            lines += ["", "Schema 3 or 4 starts only. Ready counts the first stock fixed-wing runway activity in the first 10 minutes. "
                      "Aircraft and input use that activity as their denominator. Takeoff time starts at consent. "
                      "The 120 s landing and repeat counts require both airborne milestones on the first flight. "
                      "Missing receipts or crossing a UTC receipt day can hide progress. No exit is inferred."]
        if tables[0] in AUDIENCE_TABLES:
            lines += ["", "Each table counts the first schema 3 or 4 start per token and UTC receipt day when it includes "
                      "audience data. Country estimates use the connection IP at receipt and can reflect a VPN or proxy. "
                      "An unavailable estimate counts as unknown. "
                      "Combined rows sum mutually exclusive categories within a table. Do not add the tables together.",
                      "", "[IP Geolocation by DB-IP](https://db-ip.com/) · Country Lite · CC BY 4.0"]
        for table in tables:
            kind, title = KINDS[table], TITLES[table]
            entry = data["tables"].get(table)
            lines += ["", f"### {title}" if len(tables) > 1 else f"_{title}_", ""]
            rows = [] if entry is None else entry["published"] + ([entry["combined"]] if entry["combined"] else [])
            if not rows:
                lines.append("Nothing to show at this floor this week.")
                continue
            header = [h.format(title=title) for h in HEADERS[kind]]
            lines += ["| " + " | ".join(header) + " |",
                      "| --- | " + " | ".join("---:" for _ in header[1:]) + " |"]
            lines += ["| " + " | ".join(_row_cells(kind, row)) + " |" for row in rows]
    content = "\n".join(lines) + "\n"
    if len(content.encode("utf-8")) > MAX_REPORT_BYTES:
        raise ContractError("report_too_large")
    return content


def material(agg, week, release_id, floor=MIN_TOKENS, *, now=None):
    """(title, body, digest, data)."""
    data = collect(agg, week, release_id, floor, now=now)
    title = f"OpenRC telemetry insights: {week} / {release_id}"
    body = render(data)
    artifact = json.dumps({"title": title, "body": body}, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return title, body, sha256(artifact.encode("utf-8")).hexdigest(), data
