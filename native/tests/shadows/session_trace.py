"""Replay the fixed ONE-4d comparison profile through the C++ handoff."""
import copy
import json
from pathlib import Path
import re
import subprocess
import sys

# Kind, session return, fault, publication, expected callback order.
AIR = [
    ("initialize", True, False, True, []),
    ("step", True, False, True, ["kernel"]),
    ("step", False, False, False, []),
    ("step", True, False, True, ["kernel"]),
    ("restore", False, False, False, []),
    ("restore", True, False, True, []),
    ("step", True, False, True, ["kernel"]),
    ("step", False, True, True, ["kernel"]),
    ("reset", True, False, True, ["kernel"]),
]
GROUND = [
    ("initialize", True, False, True, []),
    ("step", True, False, False, []),
    ("step", True, False, True, ["kernel", "family"]),
    ("intervention", True, False, True, ["manual_recovery"]),
    ("step", True, False, False, []),
    ("step", False, True, False, ["kernel", "interruption", "fault"]),
]
KINDS = ("initialize", "step", "intervention", "restore", "reset")
FIELDS = ("pose", "continuous", "previous", "aux", "inputs", "loads")


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def project(report):
    lines = []
    for family, profile in (("airplane", AIR), ("ground", GROUND)):
        data = report[family]
        rows = data["rows"]
        require(data["backend"]["backend"] == "native" and data["installation"], "missing owner")
        require(len(rows) == len(profile), "incomplete trace")
        states = []
        run, branch, operation, tick, packet = 1, 1, 0, 0, 0
        for row, (kind, returned, faulted, publish, order) in zip(rows, profile):
            calls = row["callbacks"]
            require(row["kind"] == kind and row["returned"] is returned and row["faulted"] is faulted
                    and row["published"] is publish and [c["kind"] for c in calls] == order,
                    "session outcome")
            require(row["before"] == tick, "prior tick")
            if kind == "step":
                packet += 1
            require(row["input_id"] == (packet if kind == "step" else 0), "input sequence")
            state = tuple(row[k] for k in FIELDS)
            require(all(re.fullmatch("[0-9a-f]{64}", digest) for digest in (*state, row["input"])),
                    "bad state digest")
            if publish:
                operation += 1
                if kind == "step":
                    tick += 1
                    require(row["previous"] == states[-1][0], "state discontinuity")
                elif kind == "restore":
                    branch += 1
                    tick = 1
                elif kind == "reset":
                    run, branch, tick = run + 1, 1, 0
                if order and order[0] == "kernel":
                    require(calls[0]["tick"] == tick and all(calls[0][k] == row[k]
                            for k in ("pose", "inputs", "loads", "aux")), "kernel mismatch")
            else:
                require(state == states[-1], "rejected state leaked")
                if faulted:
                    require(calls[0]["tick"] == tick+1 and calls[0]["pose"] != row["pose"]
                            and calls[1]["count"] == 3 and calls[1]["reason"] == calls[2]["reason"],
                            "missing late rejection")
            require([row[k] for k in ("run", "branch", "tick", "operation")] ==
                    [run, branch, tick, operation], "wrong key")
            states.append(state)
            lines.append(f"{KINDS.index(kind)} {run} {branch} {tick} {operation} "
                         f"{int(publish)} {states.index(state)+1}")
        if family == "airplane":
            require(states[1] == states[5] and states[3] == states[6] and states[0] == states[8]
                    and rows[3]["input"] == rows[6]["input"], "rewind mismatch")
    return "\n".join(lines) + "\n"


def main():
    executable, path = sys.argv[1:]
    report = json.loads(Path(path).read_text(encoding="utf-8"))
    stream = project(report)
    subprocess.run([executable], text=True, input=stream, check=True)
    for family, index, key, value in [
        ("ground", -1, "published", True),
        ("ground", -1, "pose", report["ground"]["rows"][-1]["callbacks"][0]["pose"]),
        ("airplane", 5, "branch", 1),
        ("airplane", 7, "published", False),
        ("airplane", 8, "callbacks", []),
    ]:
        altered = copy.deepcopy(report)
        altered[family]["rows"][index][key] = value
        try:
            project(altered)
        except ValueError:
            continue
        raise RuntimeError(f"accepted altered {family} {index} {key}")


if __name__ == "__main__":
    main()
