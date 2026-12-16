import json, sys, statistics as st
SHORT = lambda v: v.replace("jensen-das-","").replace("sebart-","").replace("-research","")[:22]
def load(path):
    d = json.load(open(path))
    ev = {}
    for e in d["events"]:
        ev.setdefault(e["generation"], []).append(e)
    rows = []
    for s in d["samples"]:
        if s["action"] == "setup" or s["outcome"] != "drawn":
            continue
        t0 = s["dispatch_us"]
        stages = [(e["stage"], e["usec"] - t0) for e in ev.get(s["generation"], []) if e["usec"] >= t0 - 1000]
        seg = {}
        for i, (name, at) in enumerate(stages):
            end = stages[i + 1][1] if i + 1 < len(stages) else s["draw_us"] - t0
            seg[name] = seg.get(name, 0) + (end - at)
        g = {k: v / 1000 for k, v in seg.items()}
        cols = [g.get("preview_loading", 0) + g.get("feedback_wait", 0), g.get("resource_wait", 0) + g.get("resource_lookup", 0), g.get("build", 0) + g.get("worker_wait", 0),
                g.get("pose", 0) + g.get("after_build_wait", 0) + g.get("after_pose_wait", 0), g.get("geometry", 0) + g.get("night_fit", 0),
                g.get("commit", 0) + g.get("repaint_commit", 0) + g.get("retained_commit", 0) + g.get("resource_ready", 0) + g.get("repaint", 0), g.get("preview_ready", 0)]
        pd = {k: s["pipelines_at_draw"][k] - s["pipelines_at_dispatch"][k] for k in s["pipelines_at_draw"]}
        rows.append(dict(seq=s["seq"], action=s["action"], vehicle=s["vehicle"], skin=s["skin"], hit=s["model_cache_hit"],
            draw=(s["draw_us"] - t0) / 1000, fb=(s.get("feedback_draw_us", t0) - t0) / 1000, gap=s["max_draw_gap_us"] / 1000,
            seg={k: v / 1000 for k, v in seg.items()}, pipes=sum(pd.values()), static=s["static_bytes"] / 2**20, video=s["video_bytes"] / 2**20,
            cols=cols, route=s.get("descriptor_route"), roots=s.get("cached_roots"), follow=[g / 1000 for g in s["following_draw_gaps_us"]]))
    return d, rows
def p95(v):
    v = sorted(v); import math
    return v[max(0, math.ceil(0.95 * len(v)) - 1)] if v else float("nan")
if __name__ == "__main__":
    for path in sys.argv[1:]:
        d, rows = load(path)
        print("==", path.split("/")[-1], d["renderer"], "first_home %.0f ms" % (d["first_home_usec"] / 1000), d.get("startup_warmup"))
        keys = ["feedback_wait", "resource_lookup", "resource_wait", "resource_ready", "worker_wait", "build", "after_build_wait", "pose", "after_pose_wait", "geometry", "night_fit", "commit", "repaint", "repaint_commit", "retained_commit"]
        print("%3s %-5s %-24s %-14s %3s %7s %5s %6s | %s | pipes MiB(static/video) route" % ("seq", "act", "vehicle", "skin", "hit", "draw", "fb", "gap", " ".join(k[:6].rjust(6) for k in ["wait", "resrc", "build", "pose", "geom", "commit", "1stdrw"])))
        for r in rows:
            g = r["seg"]
            cols = r["cols"]
            print("%3d %-5s %-24s %-14s %3s %7.0f %5.0f %6.0f | %s | %3d %5.0f/%5.0f %s" % (r["seq"], r["action"], SHORT(r["vehicle"]), r["skin"][:14], "HIT" if r["hit"] else "", r["draw"], r["fb"], r["gap"], " ".join("%6.0f" % c for c in cols), r["pipes"], r["static"], r["video"], r["route"]))
        for label, sel in (("all", rows), ("hits", [r for r in rows if r["hit"]]), ("misses", [r for r in rows if not r["hit"]])):
            v = [r["draw"] for r in sel]
            if v: print("  %-7s n=%2d median %.0f p95 %.0f max %.0f sum %.2f s" % (label, len(v), st.median(v), p95(v), max(v), sum(v) / 1000))
