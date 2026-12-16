"""Flatten the probe reports into the committed CSV evidence."""
import csv, glob, json, math, statistics as st, sys
from analyze import load, p95

out_dir = sys.argv[1]
runs, samples = [], []
for path in sorted(glob.glob("out/base-*.json")):
    d, rows = load(path)
    b = d.get("bench", {})
    variant = path.split("/")[-1].split("-")[1]
    run = "%s/%s" % ("standard" if d["renderer"] == "gl_compatibility" else "high", variant)
    if any(r[0] == run for r in runs):
        run += "-b"
    draws = [r["draw"] for r in rows]
    hits = [r["draw"] for r in rows if r["hit"]]
    miss = [r["draw"] for r in rows if not r["hit"]]
    peak_video = max((r["video"] for r in rows), default=0)
    peak_static = max((r["static"] for r in rows), default=0)
    runs.append([run, d["renderer"], variant, d["dwell_msec"], b.get("model_limit"), b.get("lookahead"), b.get("shader_cache_seeded", False),
                 round(d["first_home_usec"] / 1000), len(draws), len(hits), round(st.median(draws)), round(p95(draws)), round(max(draws)),
                 round(st.median(hits)) if hits else "", round(st.median(miss)) if miss else "", round(p95(miss)) if miss else "",
                 round(sum(draws) / 1000, 2), round(peak_static), round(peak_video), round(b.get("static_peak", 0) / 2**20),
                 d["complete"], path.split("/")[-1]])
    for r in rows:
        c = r["cols"]
        samples.append([run, r["seq"], r["action"], r["vehicle"], r["skin"], int(r["hit"]), round(r["draw"], 1), round(r["fb"], 1), round(r["gap"], 1),
                        *[round(x, 1) for x in c], r["pipes"], round(r["static"]), round(r["video"]), r["roots"]])
with open(out_dir + "/runs.csv", "w", newline="") as f:
    w = csv.writer(f)
    w.writerow("run renderer schedule dwell_ms model_limit lookahead shader_cache_seeded first_home_ms inputs hits median_ms p95_ms max_ms hit_median_ms miss_median_ms miss_p95_ms sum_s peak_static_mib peak_video_mib process_static_peak_mib complete report".split())
    w.writerows(runs)
with open(out_dir + "/samples.csv", "w", newline="") as f:
    w = csv.writer(f)
    w.writerow("run seq action vehicle skin model_hit draw_ms feedback_ms max_gap_ms handler_wait_ms resource_ms build_ms pose_ms geometry_ms commit_ms first_draw_ms pipelines static_mib video_mib cached_roots".split())
    w.writerows(samples)
with open(out_dir + "/assets.csv", "w", newline="") as f:
    w = csv.writer(f)
    w.writerow("pace vehicle source_mb load_ms load_frames reload_subthreads_ms reload_plain_ms instantiate_ms build1_ms build2_ms build3_ms describe_ms vertices meshes surfaces materials textures texture_megapixels".split())
    for path in sorted(glob.glob("out/assets-*.json")):
        d = json.load(open(path))
        for r in d["rows"]:
            s = r.get("stats", {})
            desc = r.get("describe_ms", [])
            w.writerow([d.get("pace", "vsync30"), r["id"], round(r.get("source_bytes", 0) / 1e6, 1), round(r.get("load_ms", 0)), r.get("load_frames", ""),
                        round(r.get("reload_sub_ms", 0)), round(r.get("reload_plain_ms", 0)), round(r.get("instantiate_ms", 0), 1),
                        *[round(x) for x in r["build_ms"]], round(st.median(desc)) if desc else "", s.get("vertices"), s.get("meshes"), s.get("surfaces"),
                        s.get("materials"), s.get("textures"), round(s.get("texture_megapixels", 0), 1)])
for r in runs:
    print(r[:-1])
