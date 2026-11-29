import json
import math
import statistics as stats
import sys
from pathlib import Path

data = json.loads(Path(sys.argv[1] if len(sys.argv) > 1 else "raw.json").read_text())
runs = data["runs"]
assert len(runs) == 5 and [r["run"] for r in runs] == list(range(5))
def percentile(values, q):
    return sorted(values)[math.ceil(q * len(values)) - 1]
def span(values):
    return dict(min=min(values), median=stats.median(values), max=max(values))
summary = {"fork_exec_ready_us": span([r["fork_exec_ready_ns"]/1000 for r in runs]),
           "stop_reap_us": span([r["stop_reap_ns"]/1000 for r in runs]), "roundtrip_us": {}}
for size in ("64","1024","16384","65536"):
    blocks = [[v/1000 for v in r["samples_ns"][size]] for r in runs]
    assert all(len(b) == 200 and min(b) > 0 for b in blocks)
    summary["roundtrip_us"][size] = {
        "run_medians": span([stats.median(b) for b in blocks]),
        "run_p95": span([percentile(b,0.95) for b in blocks]),
        "run_p99": span([percentile(b,0.99) for b in blocks]),
        "worst_observed": max(map(max,blocks))}
print(json.dumps(summary, indent=2))
