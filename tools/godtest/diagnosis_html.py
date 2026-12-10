"""Standalone HTML. Render escaped data only, with native disclosure controls."""
from html import escape
import json

from frame_phases import LABELS


def _e(value):
    return escape(str(value))


def _num(value, suffix="", scale=1):
    return f"{value/scale:,.2f}{suffix}" if type(value) in (int, float) else "—"


def _table(labels, rows):
    head = "".join(f"<th>{_e(label)}</th>" for label in labels)
    return f"<div class='scroll'><table><thead><tr>{head}</tr></thead><tbody>{''.join(rows)}</tbody></table></div>"


def _row(*values):
    return "<tr>" + "".join(f"<td>{_e(value)}</td>" for value in values) + "</tr>"


def _frames(rows):
    peak = max(row["excess_ms"] for row in rows)
    body = []
    for row in rows:
        worst, contrast = row["worst_burst"], row["contrast"]
        bracket = contrast["leader"]
        split = LABELS[bracket] if bracket else contrast["status"].replace("_", " ")
        means = contrast.get("slow_mean_ms", {})
        components = " / ".join(_num(means.get(key)) for key in ("physics", "render"))
        overlaps = ", ".join(str(v["incident_position"]) for v in row["watch_overlap"]) or "—"
        meter = f"<meter min='0' max='{peak}' value='{row['excess_ms']}'></meter>"
        body.append(f"<tr><td>{_e(row['phase_id'])}</td><td>{meter}{_num(row['excess_ms'])}</td>"
                    f"<td>{row['over_budget']} / {row['frames']}</td><td>{_num(row['callback_fps'])}</td>"
                    f"<td>{_num(row['p95_ms'])} / {_num(row['p99_ms'])}</td>"
                    f"<td>{worst['first_frame']}–{worst['last_frame']} · {_num(worst['peak_usec'], ' ms', 1000)}</td>"
                    f"<td>{components}</td><td>{_e(split)}</td><td>{overlaps}</td></tr>")
    return _table(["Phase", "Excess ms", "Over / total", "FPS", "P95 / P99 ms", "Worst burst · peak",
                   "Slow physics / render ms", "Largest increase", "Watch incident #"], body)


def _case(case, slot):
    title = case.get("scenario", case["directory"])
    body = [f"<article><header><small>CASE {slot:02d} · {_e(case['data'])} · "
            f"{_e(case.get('coverage', 'unknown'))}</small><h2>{_e(title)}</h2>"
            f"<p>{_e(case.get('aircraft', ''))} · {_e(case.get('performance', 'unavailable'))} · "
            f"{_e(case['directory'])}</p></header>"]
    for index, item in enumerate(case["findings"]):
        body.append(f"<details {'open' if index < 2 else ''}><summary><code>{_e(item['code'])}</code> "
                    f"{_e(item['phase_id'] or '')} · {_e(item['summary'])}</summary>"
                    f"<p>{_e(item['next_step'])}</p><small>{_e(item['source'])}</small></details>")
    if case["finding_count"] > len(case["findings"]):
        body.append(f"<p>Showing the first {len(case['findings'])} of {case['finding_count']} leads.</p>")
    body.append("<h3>Callback intervals</h3>")
    if case["hotspots"]:
        body.append(_frames(case["hotspots"]))
        body.append(f"<p>Showing {len(case['hotspots'])} of {case['hotspot_count']} affected requested phases. "
                    "Bars compare total time beyond budget within this case. The bracket compares slow and within-budget "
                    "intervals in the same phase. It can include waits. Short phases are exploratory.</p>")
    elif case["callback_budget"] == "observed":
        body.append("<p>No requested interval exceeded this budget.</p>")
    else:
        body.append("<p>Unavailable. Check the input, draw evidence and collection status.</p>")
    if case["loading"]:
        body.append("<h3>Startup and loading</h3>")
        rows = []
        for row in case["loading"]:
            product = row["product"]
            work = max(product.get("stages", []), key=lambda s: s["work_usec"], default=None)
            label = "—" if row["name"] == "startup" else product["status"]
            if work:
                label = f"{work['stage']} · {_num(work['work_usec'], ' ms', 1000)}"
            rows.append(_row(row["phase_id"], _num(row["seconds"], " s"),
                             {True: "Within", False: "Miss", None: "Unavailable"}[row["screen_target_met"]],
                             _num(product.get("work_usec"), " ms", 1000),
                             _num(product.get("checkpoint_wait_usec"), " ms", 1000), label))
        body.append(_table(["Phase", "Elapsed", "Screen", "Stage work", "Checkpoints", "Largest work stage"], rows))
    if "hardware" in case:
        hw = case["hardware"]
        cpu = hw["process"]
        body.append("<h3>Host observations</h3>")
        body.append("<p>" + ("Complete sampling windows" if hw["complete"] else "Partial or unavailable sampling")
                    + " · process " + _e(cpu["status"]) + " · GPU " + _e(hw["gpu_status"]) + "</p>")
        if cpu["cpu_percent_mean"] is not None or cpu["rss_peak_bytes"] is not None:
            body.append(_table(["CPU mean", "CPU peak", "Peak interval", "RSS peak", "RSS change", "Threads peak"],
                           [_row(_num(cpu["cpu_percent_mean"], "%"), _num(cpu["cpu_percent_peak"], "%"),
                                 _num(cpu["cpu_peak_window_seconds"], " s"), _num(cpu["rss_peak_bytes"], " MiB", 1048576),
                                 _num(cpu["rss_delta_bytes"], " MiB", 1048576), cpu["threads_peak"] or "—")]))
        if hw["devices"]:
            rows = []
            for device in hw["devices"]:
                metrics = device["metrics"]
                temp = metrics["temperature_c"]
                rows.append(_row(device["device"], _num(metrics["gpu_utilization_pct"]["mean"], "%"),
                                 _num(metrics["gpu_utilization_pct"]["max"], "%"), _num(temp["max"], " °C"),
                                 f"{temp['count']} / {device['samples']}"))
            body.append(_table(["Device", "Mean activity", "Peak activity", "Max temperature", "Temperature samples"], rows))
        watch = case["watch"]
        if watch["status"] == "complete":
            body.append(f"<p>Frame watch · {watch['incidents']} retained incidents · "
                        f"{watch['hangs']} retained freezes. See frame-watch/report.html in the original case.</p>")
    body.append("<details><summary>Inspect evidence and exact timestamps</summary><pre>" +
                _e(json.dumps(case, indent=2)) + "</pre></details></article>")
    return "".join(body)


STYLE = """
:root{color-scheme:dark;font:16px/1.5 system-ui;background:#0c161f;color:#eef5f5}
body{max-width:76rem;margin:auto;padding:3vw}h1,h2,h3,p{margin:.5em 0}h1{font-size:clamp(2rem,5vw,3.1rem)}
small,code,a{color:#7fe6cd}small{font:600 .83rem monospace;letter-spacing:.06em}
h3{margin-top:1.6em}p,th{color:#bdcdd9}article{margin:2rem 0;background:#122331;padding:clamp(1rem,3vw,2rem);
border:1px solid #2d4656;border-radius:.8rem;overflow-wrap:anywhere}header{margin-bottom:1.4rem}
details{margin:.6rem 0;border-left:3px solid #eeb86c;background:#0e1c27;padding:.9rem}
summary{cursor:pointer}details:last-child{border-color:#436075}pre,.scroll{overflow:auto}
table{width:100%;border-collapse:collapse;font-size:.9rem;font-variant-numeric:tabular-nums}
th,td{text-align:left;border-bottom:1px solid #345162;padding:.65rem;min-width:5rem}
td:first-child{min-width:7rem}td:nth-child(7){min-width:7rem}
meter{display:block;width:7rem}a:focus,summary:focus{outline:2px solid #7fe6cd}
"""


def render(value):
    cases = value["cases"]
    issues = "".join(f"<p>{_e(issue)}</p>" for issue in value["issues"])
    sections = "".join(_case(case, slot) for slot, case in enumerate(cases, 1))
    return f"""<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<title>GOD TEST · {_e(value['input'])}</title><style>{STYLE}</style>
<body><small>OPEN RC SIMULATOR / GOD TEST</small><h1>Run diagnosis</h1>
<p>{_e(value['input'])} · {len(cases)} cases · {value['fps']} FPS · {value['budget_ms']:.3f} ms budget
 · <a href="diagnosis.json">Agent JSON</a></p>
<p>{_e(value['scope'])} Dashes indicate unavailable measurements.</p>{issues}{sections}</body></html>"""
