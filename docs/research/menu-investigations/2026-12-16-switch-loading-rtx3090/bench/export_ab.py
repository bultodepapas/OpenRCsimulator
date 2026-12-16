"""Flatten the A/B switch reports into the committed CSV evidence."""
import csv, glob, statistics as st, sys
from analyze import load, p95

out_dir = sys.argv[1]
runs, samples = [], []
for path in sorted(glob.glob("out/*.json")):
    name = path.split("/")[-1]
    arm, variant = name.split("-")[0], name.split("-")[1]
    session = "returning" if variant.endswith("seed") and arm == "cand" else "first"
    schedule = variant.replace("seed", "")
    d, rows = load(path)
    draws = [r["draw"] for r in rows]
    hits = [r for r in rows if r["hit"]]
    b = d.get("bench", {})
    run = "%s/%s/%s" % ("baseline" if arm == "base" else "candidate", schedule, session)
    runs.append([run, "4c02e3438" if arm == "base" else "4c02e3438+S1-S4,S9", schedule, session, d["dwell_msec"], b.get("model_limit"),
                 round(d["first_home_usec"] / 1000), d.get("startup_warmup", {}).get("ready_models"), len(draws), len(hits),
                 round(st.median(draws)), round(p95(draws)), round(max(draws)), round(sum(draws) / 1000, 2),
                 sum(1 for x in draws if x > 100), round(max(r["gap"] for r in rows)),
                 round(max(r["static"] for r in rows)), round(max(r["video"] for r in rows)), d["complete"], name])
    for r in rows:
        samples.append([run, r["seq"], r["action"], r["vehicle"], r["skin"], int(r["hit"]), round(r["draw"], 1), round(r["fb"], 1),
                        round(r["gap"], 1), *[round(x, 1) for x in r["cols"]], r["pipes"], round(r["static"]), round(r["video"]), r["roots"]])
with open(out_dir + "/ab-runs.csv", "w", newline="") as f:
    w = csv.writer(f)
    w.writerow("run source schedule session dwell_ms model_limit first_home_ms staged_models inputs hits median_ms p95_ms max_ms sum_s over_100ms max_gap_ms peak_static_mib peak_video_mib complete report".split())
    w.writerows(runs)
with open(out_dir + "/ab-samples.csv", "w", newline="") as f:
    w = csv.writer(f)
    w.writerow("run seq action vehicle skin model_hit draw_ms feedback_ms max_gap_ms handler_wait_ms resource_ms build_ms pose_ms geometry_ms commit_ms first_draw_ms pipelines static_mib video_mib cached_roots".split())
    w.writerows(samples)
for r in runs: print(r[:-1])
