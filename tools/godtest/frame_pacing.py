"""GOD-16. Offline callback timing, with bounded evidence per requested phase."""
from __future__ import annotations

from bisect import bisect_left, insort
from collections import deque
from html import escape
from statistics import median

from catalog import PILOT_PHASES
from frame_phases import DURATIONS, LABELS

SPLITS = tuple(f"phase_{key}_usec" for key in DURATIONS)
COUNTS = ("over_33ms", "stutter_frames", "stall_frames", "episodes")
MAX_PEAKS = 12
BINS = 96


def rates(ordered):
    """Sorted, positive microseconds. Preserve the original slow-tail convention."""
    n = len(ordered)
    rank = (99 * n + 99) // 100
    row = dict(frames=n, fps_mean=n * 1_000_000 / sum(ordered),
               fps_min=1_000_000 / ordered[-1], fps_max=1_000_000 / ordered[0],
               fps_99_floor=1_000_000 / ordered[rank-1], fps_p99=1_000_000 / ordered[-rank],
               p99_ms=ordered[rank-1] / 1000, max_ms=ordered[-1] / 1000)
    for suffix, size in (("1pct", 100), ("01pct", 1000)):
        tail = max(1, n // size)
        row[f"fps_{suffix}_low"] = tail * 1_000_000 / sum(ordered[-tail:])
        row[f"low_{suffix}_frames"] = tail
        row[f"low_{suffix}_status"] = "available" if n >= size else "short_sample"
    row["low_method"] = "reciprocal of mean slowest tail; floor(N*fraction), at least one sample"
    return row


def owned(phase):
    start, end = phase.get("start_usec"), phase.get("end_usec")
    samples = phase["pacing"]
    return (type(start) is int and type(end) is int and 0 <= start < end
            and start <= samples.get("first_end_usec", -1) <= samples.get("last_end_usec", -1) <= end)


def partition(metrics, offset, wall):
    if "phase_valid" not in metrics or metrics["phase_valid"][offset] != 1 or any(k not in metrics for k in SPLITS):
        return None
    values = [metrics[k][offset] for k in SPLITS]
    if any(v < 0 or v != int(v) for v in values) or sum(values) != wall:
        return None
    return tuple(map(int, values))


def _contrast(split, history):
    if not split:
        return {"status": "unavailable"}
    parts = dict(zip(DURATIONS, (v / 1000 for v in split)))
    valid = [previous for _, previous in history if previous]
    result = dict(status="measured", parts_ms=parts, baseline_frames=len(valid))
    if len(valid) >= 8:
        increases = [v - median(column) for v, column in zip(split, zip(*valid))]
        delta = max(increases)
        if delta > 0 and increases.count(delta) == 1:
            result.update(increase_ms=delta / 1000, component=DURATIONS[increases.index(delta)])
    return result


class Collector:
    """Keep history across chunks. Only verified, phase-bound rows can leave summary()."""
    def __init__(self, phases=()):
        self.starts = {p["index"]: p["start_usec"] for p in phases
                       if type(p.get("index")) is int and type(p.get("start_usec")) is int}
        self.phases = {}
        self.index = None
        self.history = deque(maxlen=60)
        self.ordered = []
        self.samples = {}

    def add(self, index, frame, wall, end, metrics, offset):
        boundary = index != self.index
        if boundary:
            self.index = index
            self.history.clear()
            self.ordered.clear()
            self.current = None
            self.phases[index] = dict.fromkeys(COUNTS, 0)
            self.phases[index].update(peaks=[], first_frame=frame)
            start = self.starts.get(index, 0)
            if end - wall < start:
                # Preserve the whole interval separately. Its component times
                # cannot be attributed to the new phase alone.
                transition = dict(frame=frame, ms=wall / 1000,
                                  after_start_ms=(end - start) / 1000)
                split = partition(metrics, offset, wall)
                if split:
                    transition["parts_ms"] = dict(zip(DURATIONS, (v / 1000 for v in split)))
                    if "phase_ticks" in metrics and metrics["phase_ticks"][offset] >= 0:
                        transition["ticks"] = int(metrics["phase_ticks"][offset])
                self.phases[index].update(transition_usec=wall, transition=transition, first_frame=frame + 1)
                return
        row = self.phases[index]
        split = None if boundary else partition(metrics, offset, wall)
        n = len(self.history)
        baseline = self.ordered[n // 2] if n >= 8 else None
        stutter = baseline is not None and wall * 2 > 3 * baseline and wall - baseline > 4000
        stall = wall > 50_000
        row["over_33ms"] += wall > 33_333
        row["stutter_frames"] += stutter
        row["stall_frames"] += stall
        if stutter or stall:
            if self.current is None:
                row["episodes"] += 1
                self.current = dict(first_frame=frame, peak_ms=0)
            event = self.current
            event["last_frame"] = frame
            if wall / 1000 > event["peak_ms"]:
                event.update(peak_frame=frame, peak_ms=wall / 1000, end_usec=end,
                             baseline_ms=baseline / 1000 if baseline else None,
                             stutter=stutter, stall=stall, split=_contrast(split, self.history))
                for key in ("sim_tick", "phase_ticks", "draw_calls", "render_frames_drawn", "render_interval_draws"):
                    event.pop(key, None)
                    if key in metrics and metrics[key][offset] >= 0:
                        event[key] = metrics[key][offset]
                peaks = row["peaks"]
                if event not in peaks:
                    peaks.append(event)
                peaks.sort(key=lambda item: -item["peak_ms"])
                del peaks[MAX_PEAKS:]
        else:
            self.current = None
        if n == self.history.maxlen:
            self.ordered.pop(bisect_left(self.ordered, self.history[0][0]))
        insort(self.ordered, wall)
        self.history.append((wall, split))

    def before_sort(self, index, values):
        # Reference the reducer's duration array. Preserve peaks before the in-place sort.
        self.samples[index] = values
        row = self.phases[index]
        skip = int("transition_usec" in row)
        n = len(values) - skip
        bins = min(n, BINS)
        row["timeline"] = []
        for i in range(bins):
            peak = max(range(skip + i*n//bins, skip + (i+1)*n//bins), key=values.__getitem__)
            row["timeline"].append([row["first_frame"] + peak - skip, values[peak] / 1000])

    def summary(self, result, probe=None):
        if result["data"] != "valid" or not result["rendered"]:
            return {"status": "unavailable"}
        rows, active, excluded, transitions = [], [], [], []
        for phase in result["phases"]:
            if not phase["requested"]:
                continue
            label = str(phase.get("id") or phase.get("name"))
            if not owned(phase) or phase["status"] != "complete":
                excluded.append(label)
                continue
            index = phase["index"]
            pilot = phase["name"] in PILOT_PHASES
            row = dict(self.phases[index], active=pilot, phase=label)
            values = self.samples[index]
            if "transition_usec" in row:
                # The legacy reducer assigns intervals at their end. For the FPS
                # breakdown keep only complete intervals inside the phase.
                wall = row.pop("transition_usec")
                transitions.append(dict(row.pop("transition"), phase=label, pilot=pilot))
                values = values.copy()
                values.pop(bisect_left(values, wall))
                if not values:
                    excluded.append(label)
                    continue
            row.update(rates(values))
            for event in row["peaks"]:
                event["at_s"] = (event["end_usec"] - phase["start_usec"]) / 1e6
            if phase["name"] == "club_pass" and result.get("club", {}).get("visual") == "review_required":
                _match_captures(row, phase["club_views"]["samples"], probe)
            rows.append(row)
            if pilot:
                active.append(values)
        pooled = None
        if active:
            values = active[0] if len(active) == 1 else sorted(v for part in active for v in part)
            pooled = rates(values)
            pooled.update({k: sum(row[k] for row in rows if row["active"]) for k in COUNTS})
        longest = max((t for t in transitions if t["pilot"]), key=lambda t: t["ms"], default=None)
        return dict(status="partial" if excluded else "available", clock="callback_interval", pilot_transition=longest,
                    excluded=excluded, transitions=transitions, active=pooled, phases=rows)


def _match_captures(row, samples, probe):
    # club_problem has already verified the complete set of receipts, if present.
    if samples and "capture" in samples[0]:
        timings = [s["capture"] for s in samples]
        row["captures"] = dict(count=len(samples), async_count=sum(t["method"] == "rd_worker" for t in timings),
                               bytes=sum(t["bytes"] for t in timings))
        for key, values in (("submit", [t["submit_usec"] for t in timings]),
                            ("ready", [t["ready_usec"] - t["start_usec"] for t in timings]),
                            ("encode", [t["encode_usec"] for t in timings]),
                            ("store", [t["store_usec"] for t in timings])):
            row["captures"][key] = dict(median_ms=median(values)/1000, max_ms=max(values)/1000)

    if (not isinstance(probe, dict) or probe.get("render_thread_source") != "rendering_server_main_thread"
            or probe.get("separate_render_thread") is not False):
        return
    # Club capture requests run in frame_post_draw. Match the engine draw counter,
    # never the stream ordinal, and skip callbacks spanning multiple draws.
    shots = {s["frame"]: s["shot"] for s in samples}
    for event in row["peaks"]:
        if event.get("render_interval_draws") == 1 and event["split"]["status"] == "measured":
            shot = shots.get(event.get("render_frames_drawn", -1) - 1)
            if shot:
                event["after_capture"] = shot
            # The callback can coincide with a later peak. Keep timing
            # association distinct from the request draw and causation.
            for sample in samples:
                t = sample.get("capture")
                if t and t["method"] == "rd_worker" and 0 <= event["end_usec"] - t["ready_usec"] < round(event["peak_ms"] * 1000):
                    event.setdefault("readback_ready", []).append(sample["shot"])
    row["after_capture_peaks"] = sum("after_capture" in event for event in row["peaks"])


def _capture_cost(t):
    parts = [f"{t['count']} JPEGs · {t['async_count']} async readbacks · ms median / max",
             *(f"{key} {t[key]['median_ms']:.2f} / {t[key]['max_ms']:.2f}"
               for key in ("submit", "ready", "encode", "store"))]
    return " · ".join(parts) + ". Only submit measures time in the draw callback."


def _capture_note(row):
    return (f"{row['after_capture_peaks']} of {len(row['peaks'])} recorded peaks immediately follow club capture requests. "
            "Repeat with a fixed camera and no captures to check the readback and encoding cost.")


def compact(data):
    def worst(active, count):
        peaks = [dict(event, phase=row["phase"]) for row in data.get("phases", [])
                 if row["active"] == active for event in row["peaks"]]
        return sorted(peaks, key=lambda item: -item["peak_ms"])[:count]
    return dict(status=data.get("status", "unavailable"), clock=data.get("clock"), active=data.get("active"),
                pilot_transition=data.get("pilot_transition"),
                peaks=worst(True, 3), other_peaks=worst(False, 1),
                **({"cadence": data["cadence"]} if "cadence" in data else {}))


COLUMNS = ("Frames", "Min", "Mean", "Max", "99% floor", "P99 FPS", "1% low", "0.1% low",
           "P99 ms", "Max ms", ">33.333 ms", "Stutters", ">50 ms", "Episodes")
NOTE = ("Callback FPS. 99% floor = 1000 / P99 ms. P99 FPS is the fast end. "
        "* Short tail (<100 or <1000 frames). Stutters exceed both 1.5× and +4 ms over the recent median. "
        "Episodes group adjacent stutters or stalls (>50 ms). Counts can overlap.")


def _cells(row):
    def low(key):
        star = "*" if row[f"low_{key}_status"] == "short_sample" else ""
        return f"{row[f'fps_{key}_low']:.2f}{star}"
    return [str(row["frames"]), *(f"{row[k]:.2f}" for k in ("fps_min", "fps_mean", "fps_max", "fps_99_floor", "fps_p99")),
            low("1pct"), low("01pct"), f"{row['p99_ms']:.2f}", f"{row['max_ms']:.2f}", *(str(row[k]) for k in COUNTS)]


def peak_text(event):
    split = event["split"]
    if "component" in split:
        key = split["component"]
        detail = f"{key} +{split['increase_ms']:.2f} ms ({LABELS[key]})"
    elif "parts_ms" in split:
        key = max(split["parts_ms"], key=split["parts_ms"].get)
        detail = f"largest block {key} {split['parts_ms'][key]:.2f} ms"
    else:
        detail = "timing split unavailable"
    kind = "stutter + stall" if event["stall"] and event["stutter"] else "stall" if event["stall"] else "stutter"
    base = f" vs {event['baseline_ms']:.2f} ms" if event["baseline_ms"] else ""
    if event.get("after_capture"):
        detail += f" · after club request ({event['after_capture']})"
    if event.get("readback_ready"):
        detail += " · club pixels received (" + ", ".join(event["readback_ready"]) + ")"
    frames = f"#{event['peak_frame']}"
    if event["first_frame"] != event["last_frame"]:
        frames = f"#{event['first_frame']}–{event['last_frame']} · peak {frames}"
    return f"{kind} {frames} at +{event['at_s']:.3f} s · {event['peak_ms']:.2f} ms{base} · {detail}"


def _cadence_text(info):
    target = info["target_fps"]
    mode = f"{target} FPS target" if target else "off"
    status = info["status"].replace("_", ", ")
    text = f"DRS      {mode} · {status}"
    if info["ceiling_pct"] is not None:
        text += f" · {info['ceiling_pct']}% ceiling"
    if "physics_backend" in info:
        text += " · physics " + info["physics_backend"]
    if "recommended_fps" in info:
        recommended = info["recommended_fps"]
        text += " · auto recommends " + (f"{recommended} FPS" if recommended else "off")
    if info["status"] == "verified":
        text += (f" · viewport min/end {info['min_pct']}%/{info['final_pct']}%"
                 f" · scale changes {info['changes']}")
        if "last_trial" in info:
            text += " · last trial " + info["last_trial"].removeprefix("trial_").replace("_", " ")
    if window := info.get("insufficient_window"):
        text += f" · insufficient window ({window['accepted']} accepted, {window['discarded']} discarded)"
        if "discarded_time_pct" in window:
            text += f" · {window['discarded_time_pct']}% of time discarded"
    return text


def _transition_text(t):
    text = (f"{t['ms']:.2f} ms crossing {t['phase']} #{t['frame']} · "
            f"{t['after_start_ms']:.2f} ms after phase start · excluded from active FPS")
    if "parts_ms" in t:
        parts = t["parts_ms"]
        ticks = f" ({t['ticks']} ticks)" if "ticks" in t else ""
        text += f" · whole interval physics {parts['physics']:.2f} ms{ticks}, render and waits {parts['render']:.2f} ms"
    return text


def lines(data, detailed=False):
    if "cadence" in data:
        yield _cadence_text(data["cadence"])
    active = data.get("active")
    transition = data.get("pilot_transition")
    if transition and (detailed or transition["ms"] > 33.333):
        yield "PILOT IN " + _transition_text(transition)
    if not detailed:
        if active:
            v = _cells(active)
            yield (f"ACTIVE   {v[0]} frames · callback FPS min/mean/max {v[1]}/{v[2]}/{v[3]} · 99% floor {v[4]} · "
                   f"P99 FPS {v[5]} · 1%/0.1% low {v[6]}/{v[7]} · {v[11]} stutters · {v[12]} stalls · {v[13]} episodes"
                   + (" · * short sample" if "*" in "".join(v) else "")
                   + (" · partial" if data["status"] == "partial" else ""))
        return
    if not data.get("phases"):
        yield "Callback FPS unavailable"
        return
    rows = ([("ACTIVE", active)] if active else []) + [(r["phase"], r) for r in data["phases"]]
    for label, values in [("Phase", COLUMNS)] + [(name, _cells(row)) for name, row in rows]:
        yield f"{label:<23} " + " ".join(f"{v:>{max(6, len(k))}}" for k, v in zip(COLUMNS, values))
    yield NOTE
    if data["transitions"]:
        yield f"Excluded {len(data['transitions'])} intervals crossing phase starts. Budget tables retain endpoint assignment."
    if data["excluded"]:
        yield "Excluded phases · " + ", ".join(data["excluded"])
    for row in sorted(data["phases"], key=lambda r: not r["active"]):
        if "captures" in row:
            yield "  " + _capture_cost(row["captures"])
        show = row["peaks"][:2]
        if row.get("after_capture_peaks"):
            yield "  " + _capture_note(row)
            other = next((p for p in row["peaks"] if "after_capture" not in p), None)
            if other and other not in show:
                show.append(other)
        for event in show:
            yield f"  {row['phase']}  {peak_text(event)}"


def _chart(row):
    bars = []
    for i, (frame, ms) in enumerate(row["timeline"]):
        height = max(1, 54 * ms / row["max_ms"])
        color = "#ff876d" if ms > 50 else "#f5bd67" if ms > 33.333 else "#69cfc9"
        bars.append(f'<rect x="{i*6}" y="{56-height:.2f}" width="5" height="{height:.2f}" fill="{color}">'
                    f'<title>#{frame} · {ms:.3f} ms</title></rect>')
    return (f'<svg viewBox="0 0 {6*len(bars)} 58" preserveAspectRatio="none" width="100%" height="62" '
            f'role="img" aria-label="Frame peaks up to {row["max_ms"]:.2f} ms">{"".join(bars)}</svg>')


def section(data):
    cadence = f"<p>{escape(_cadence_text(data['cadence']))}</p>" if "cadence" in data else ""
    if data.get("pilot_transition"):
        cadence += "<p>Longest pilot transition · " + escape(_transition_text(data["pilot_transition"])) + "</p>"
    if not data.get("phases"):
        return cadence + "<p>Callback FPS unavailable for this case.</p>"
    def tr(label, row):
        return f"<tr><th>{escape(label)}</th>" + "".join(f"<td>{v}</td>" for v in _cells(row)) + "</tr>"
    body = [cadence, "<section><h3>Callback FPS &amp; frame pacing</h3><div style='overflow:auto'><table><thead><tr><th>Phase</th>",
            *(f"<th>{escape(k)}</th>" for k in COLUMNS), "</tr></thead><tbody>"]
    if data["active"]:
        body.append(tr("Active", data["active"]))
    body.extend(tr(row["phase"], row) for row in data["phases"])
    body.append(f"</tbody></table></div><p>{escape(NOTE)}</p>")
    if data["transitions"]:
        body.append("<details><summary>Excluded intervals crossing phase starts · "
                    f"{len(data['transitions'])}</summary><p>Budget tables retain endpoint assignment.</p>")
        body.extend(f"<div>{escape(t['phase'])} · #{t['frame']} · {t['ms']:.2f} ms</div>" for t in data["transitions"])
        body.append("</details>")
    if data["excluded"]:
        body.append("<p>Incomplete or unbound phases excluded · " + escape(", ".join(data["excluded"])) + "</p>")
    body.append("<p>Active pools measured pilot intervals. Each chart shows peak ms per frame group, scaled to its own maximum. "
                "Hover for stream frame numbers. Up to twelve worst episodes per phase. Times from phase start. "
                "Increases compare with preceding samples and can include waits. They do not establish a GPU or CPU cause.</p>")
    for row in sorted(data["phases"], key=lambda r: not r["active"]):
        body.append(f"<details{' open' if row['active'] and row['episodes'] else ''}><summary>{escape(row['phase'])} · "
                    f"{row['episodes']} episodes · peak {row['max_ms']:.2f} ms</summary>{_chart(row)}")
        if "captures" in row:
            body.append(f"<p>{_capture_cost(row['captures'])}</p>")
        if row.get("after_capture_peaks"):
            body.append(f"<p>{_capture_note(row)}</p>")
        for event in row["peaks"]:
            body.append(f"<details><summary>{escape(peak_text(event))}</summary>")
            context = " · ".join(f"{k} {event[k]}" for k in ("sim_tick", "phase_ticks", "draw_calls") if k in event)
            body.append(f"<p>Engine clock {event['end_usec']} µs · {context}</p>")
            for k, value in event["split"].get("parts_ms", {}).items():
                body.append(f"<div><strong>{k} {value:.3f} ms</strong> · {escape(LABELS[k])}</div>")
            body.append("</details>")
        body.append("</details>")
    return "".join(body) + "</section>"
