"""Exercise independent-oracle and receipt-binding checks on temporary archive copies.

python verification/challenge_receipts.py --root EXTRACTED/campaign [--archive attempt-01.zip]
The command prints a compact JSON report. The supplied files are opened read-only.
"""

import argparse
import hashlib
import json
from pathlib import Path
import runpy
import shutil
from tempfile import TemporaryDirectory


PROBE = Path(__file__).resolve().parents[1]
ARCHIVE_SHA256 = "0872b162c195d623bd73068c2040e7f606a4967128d928237b46c26f4e5f5ef9"


def digest(data):
    return hashlib.sha256(data).hexdigest()


def run_check(function, *args):
    try:
        function(*args)
    except ValueError as error:
        return {"accepted": False, "reason": str(error).split(": expected")[0]}
    return {"accepted": True}


def rewrite_cohort(campaign, size, change):
    """Give all nine controls/candidates the same content and rebind all checksum layers."""
    reports = {json.loads(p.read_bytes())["label"]: p for p in (campaign / "checks").glob("*/report.json")}
    for block in range(1, 4):
        for role in ("A1", "A2", "B"):
            label = f"b{block}-n{size}-{role}"
            result_path = campaign / (label + ".json")
            previous = digest(result_path.read_bytes())
            result = json.loads(result_path.read_bytes())
            change(result)
            result_path.write_text(json.dumps(result, indent=2) + "\n")
            report_path = reports[label]
            log_path = report_path.parent / "engine.log"
            marker = b"STATISTICS_RECEIPT_SHA256 "
            old_marker = marker + previous.encode()
            log = log_path.read_bytes()
            if log.count(old_marker) != 1:
                raise ValueError("source log does not contain exactly one matching receipt binding")
            log = log.replace(old_marker, marker + digest(result_path.read_bytes()).encode())
            log_path.write_bytes(log)
            report = json.loads(report_path.read_bytes())
            report.update(log_sha256=digest(log), log_bytes=len(log))
            report_path.write_text(json.dumps(report))


def challenge(campaign, independent, cases, analyzer):
    controls = []

    def change_page(receipt):
        rows = independent["DictionaryArray"](independent["make_flight"](i) for i in range(99, 49, -1))
        rows[0]["metadata"]["events"][0]["sample"] = 999
        value = independent["encoded_identity"](rows)[1]
        receipt["first_page_sha256"] = value
        receipt["rows"][0]["actual_sha256"]["first_page"] = value

    def change_home(receipt):
        values = list(receipt["home_values"])
        values[1] += 25
        value = independent["encoded_identity"](values)[1]
        receipt.update(home_values=values, home_sha256=value)
        receipt["rows"][0]["actual_sha256"].update(home=value, home_warm=value)

    def change_empty_type(receipt):
        value = independent["encoded_identity"]([])[1]
        receipt["first_page_sha256"] = value
        receipt["rows"][0]["actual_sha256"]["first_page"] = value

    def change_overview(receipt):
        receipt["overview_sha256"] = "1" * 64
        receipt["rows"][0]["actual_sha256"]["overview"] = "1" * 64

    for name, size, change, failed_field in [
        ("shared nested page value", 100, change_page, "first_page_sha256"),
        ("shared wrong selected-aircraft count", 1000, change_home, "home_values"),
        ("shared typed-empty page replaced by untyped array", 0, change_empty_type, "first_page_sha256"),
        ("shared forged decorated overview", 10000, change_overview, "overview_sha256"),
    ]:
        with TemporaryDirectory() as directory:
            copy = Path(directory) / "campaign"
            shutil.copytree(campaign, copy)
            rewrite_cohort(copy, size, change)
            audit = run_check(analyzer, copy)
            independent_audit = run_check(independent["verify"], copy, cases)
            if not audit["accepted"] or independent_audit.get("reason") != f"b1-n{size}-A1.json {failed_field}":
                raise ValueError(f"unexpected semantic control outcome: {name} {audit} {independent_audit}")
            controls.append({"change": name, "cohort": size, "relational_analyzer": audit,
                             "external_model": independent_audit})

    def unbound_time(copy):
        result_path = copy / "b1-n100-B.json"
        result = json.loads(result_path.read_bytes())
        result["rows"][0]["home_cold_us"] += 1
        result_path.write_text(json.dumps(result))

    def missing_counter(copy):
        rewrite_cohort(copy, 100, lambda r: r["active_cache_negative"].pop("live_pilot_airborne_seconds"))

    def shuffle_schedule(copy):
        path = copy / "schedule.json"
        rows = json.loads(path.read_bytes())
        rows[0], rows[1] = rows[1], rows[0]
        path.write_text(json.dumps(rows))

    def impossible_page_time(copy):
        rewrite_cohort(copy, 0, lambda r: r["rows"][0].update(second_page_us=1))

    for name, change, reason in [
        ("unbound reported duration", unbound_time, "result/log binding"),
        ("removed fourth active-cache measure", missing_counter, "lost active-state counterexample"),
        ("shuffled process schedule", shuffle_schedule, "unexpected schedule/order/count"),
        ("positive duration for an absent page", impossible_page_time, "unexpected absent-page timing"),
    ]:
        with TemporaryDirectory() as directory:
            copy = Path(directory) / "campaign"
            shutil.copytree(campaign, copy)
            change(copy)
            audit = run_check(analyzer, copy)
            if audit != {"accepted": False, "reason": reason}:
                raise ValueError(f"unexpected structural control outcome: {name} {audit}")
            controls.append({"change": name, "relational_analyzer": audit})

    with TemporaryDirectory() as directory:
        copy = Path(directory) / "campaign"
        shutil.copytree(campaign, copy)
        (copy / "b3-n10000-A2.json").unlink()
        outcome = run_check(independent["verify"], copy, cases)
        if outcome != {"accepted": False, "reason": "canonical receipt roster differs"}:
            raise ValueError(f"missing receipt was not detected: {outcome}")
        controls.append({"change": "one missing process receipt", "external_model": outcome})
    return controls


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", required=True, type=Path, help="extracted campaign directory")
    parser.add_argument("--archive", type=Path, help="original GitHub artifact ZIP")
    args = parser.parse_args()
    independent = runpy.run_path(str(PROBE / "independent_verify.py"))
    cases = {n: independent["expected_case"](n) for n in independent["SIZES"]}
    analyzer = runpy.run_path(str(PROBE / "analyze_receipts.py"))["reduce"]
    original = runpy.run_path(str(PROBE / "reduce.py"))["reduce"]
    originals = {
        "frozen_ci_reducer": run_check(original, args.root),
        "corrected_analyzer": run_check(analyzer, args.root),
        "external_model": run_check(independent["verify"], args.root, cases),
    }
    if originals != {"frozen_ci_reducer": {"accepted": False, "reason": "lost active-state counterexample"},
                     "corrected_analyzer": {"accepted": True}, "external_model": {"accepted": True}}:
        raise ValueError(f"unaltered campaign differs from the documented outcomes: {originals}")
    result = {"format": "openrc-statistics-adverse-controls-v1", "input": originals}
    if args.archive is not None:
        archive_hash = digest(args.archive.read_bytes())
        if archive_hash != ARCHIVE_SHA256:
            raise ValueError("unexpected source archive SHA-256")
        result["archive_sha256"] = archive_hash
    result["controls"] = challenge(args.root, independent, cases, analyzer)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
