"""Check the hosted Linux shell inventory independently of Godot JUnit."""
import argparse
import csv
import html
import os
from pathlib import Path
import re
import sys

from phase_roster import checkout_roster, shard_selection


def expected_cases(app, part, shard, shards):
    if part == "units":
        names = shard_selection(checkout_roster(app, "units"), part, shard, shards)
        return [("unit", name, "0") for name in names]
    script = (app / "test.sh").read_text(encoding="utf-8")
    labels = re.findall(r'^section "([^"\n]+)"; section_body\(\) \{', script, re.M)
    if not labels or len(labels) != script.count("\nsection ") or len(labels) != len(set(labels)):
        raise ValueError("unrecognized or duplicate integration section")
    if "Mass trace contract mutations" not in labels:
        raise ValueError("mass trace mutation gate absent")
    sections = [("section", name.replace("$PARSE_COVERAGE", "excluding-units"), "0") for name in labels]
    negatives = re.findall(r"^expected_failure ([\w-]+) (\d+) ", script, re.M)
    return sections + [("expected", label, code) for label, code in negatives]


def check(expected, logs):
    if len(logs) != 1:
        raise ValueError(f"expected one fresh case log, found {len(logs)}")
    with logs[0].open(encoding="utf-8", newline="") as stream:
        rows = list(csv.reader(stream, delimiter="\t", quoting=csv.QUOTE_NONE))
    actual, negatives = [], []
    for kind, name, start, end, status in rows:
        row = (kind, name, status)
        if kind == "expected":
            negatives.append(row)
        elif status != "0":
            raise ValueError(f"{name} failed with exit {status}")
        else:
            actual.append(row)
    actual.extend(negatives)
    if actual != expected:
        for index, case in enumerate(expected):
            if index >= len(actual) or actual[index] != case:
                raise ValueError(f"missing or out of order at case {index + 1}, expected {case}")
        raise ValueError("unexpected extra cases")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--status", required=True)
    args = parser.parse_args()
    part = os.environ["OPENRC_TEST_PART"]
    shard, count = int(os.environ["OPENRC_UNIT_SHARD"]), int(os.environ["OPENRC_UNIT_SHARDS"])
    try:
        expected = expected_cases(Path("app"), part, shard, count)
        check(expected, list(args.out.glob(f"cases-{part}-{shard}-*.tsv")))
        if args.status != "success":
            raise ValueError(f"shell gate {args.status} even with a complete case log")
    except (ValueError, OSError, csv.Error) as exc:
        command = (f"OPENRC_TEST_PART=units OPENRC_UNIT_SHARD={shard} OPENRC_UNIT_SHARDS={count}"
                   if part == "units" else "OPENRC_TEST_PART=integration OPENRC_KEEP_GOING=1")
        message = (f"### App {part} {shard} incomplete ({args.status})\n\n"
                   f"<pre>{html.escape(str(exc))}</pre>\n\n"
                   f"Reproduce with <code>{command} app/test.sh</code>. "
                   f"See godot-diagnostics-{part}-{shard}. JUnit covers engine invocations only.")
        print(message, file=sys.stderr)
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            print(message, file=summary)
        return 1
    print(f"Validated {len(expected)} ordered {part} cases including expected exits.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
