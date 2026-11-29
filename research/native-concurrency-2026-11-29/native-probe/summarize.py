import json
import math
import statistics
from collections import defaultdict, Counter
from pathlib import Path

root = Path(__file__).parent
data = json.loads((root / "raw.json").read_text())
groups = defaultdict(list)
for block, cell, active, ns in data["samples_block_cell_active_ns"]:
    groups[tuple(data["cells_n_workers_chunk"][cell])].append((block, active, ns))

def nearest_rank(values, fraction):
    return sorted(values)[math.ceil(len(values) * fraction) - 1]

summary = []
for (n, workers, chunk), rows in sorted(groups.items()):
    assert [r[0] for r in rows] == list(range(200))
    wall = [r[2] for r in rows]
    active = [r[1] for r in rows]
    matches = groups[n,0,0]
    summary.append(dict(n=n, workers=workers, chunk=chunk,
                        median_ns=statistics.median(wall), p95_ns=nearest_rank(wall,.95),
                        p99_ns=nearest_rank(wall,.99), active_hist=dict(sorted(Counter(active).items())),
                        faster_than_paired_serial=sum(t[2]<s[2] for t,s in zip(rows,matches))))
(root / "summary.json").write_text(json.dumps(summary, separators=(",",":")) + "\n")
for v in summary:
    print(v["n"],v["workers"],v["chunk"],*[round(v[col]/1000,2) for col in ("median_ns","p95_ns","p99_ns")],v["faster_than_paired_serial"],v["active_hist"])
print({k:v for k,v in data.items() if not isinstance(v,list)})
