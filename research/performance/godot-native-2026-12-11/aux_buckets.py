"""Write an additional NK-10 bucket map to stdout. Never edit the canonical map."""
import json
from pathlib import Path

path = Path(__file__).resolve().parents[2] / "native-kernel/ledger/buckets.json"
table = json.loads(path.read_text(encoding="utf-8"))
table["scope"] = "NK-10 flight auxiliary projection experiment at f30afb01"
rows = table["buckets"]
owner, = [r for r in rows if r["id"] == "flight_session._kernel_pre_step"]
owner.setdefault("kernel_methods", []).append("set_flight_tick")
for module, function in [("liquid_fuel_flight", "aux"), ("flight_session", "_coupled_aux"),
                         ("flight_session", "_turbine_aux")]:
    key = module + "." + function
    if any(row["id"] == key for row in rows):
        raise ValueError("Recheck the upstream ledger before adding " + key)
    rows.append(dict(id=key, group="callback", file="app/sim/" + module + ".gd", function=function))
print(json.dumps(table, indent=2))
