"""Synthetic records only. Run with python3 -B -m unittest test_paired_cost."""

import csv
import io
import json
import unittest
from contextlib import redirect_stderr, redirect_stdout
from unittest.mock import patch

from paired_cost import analyze, main


HEADER = "round,arm,workload,variant,sample,sample_id,gpu_ms"
DELTA = "candidate_minus_control_ms"


def records(samples=2, rounds=3):
    return [
        [str(r), arm, "day-1080p", variant, str(i), f"pose-{i}", duration]
        for r in range(1, rounds + 1)
        for arm, variant, duration in (("control", "off", "4"), ("candidate", "full", "4.1"))
        for i in range(1, samples + 1)
    ]


def stream(rows):
    return io.StringIO(HEADER + "\n" + "".join(",".join(row) + "\n" for row in rows))


class PairedCostTest(unittest.TestCase):
    def test_pair_before_ranking_and_keep_rounds_separate(self):
        rows = records(100)
        for row in rows:
            i = int(row[4])
            if row[0] == "1":
                # Both arms have p95 14. Their slow frames never coincide.
                if row[1] == "control":
                    row[-1] = "14" if i <= 10 else "4"
                else:
                    row[-1] = "100" if i == 100 else ("14" if i > 90 else "4")
            elif row[1] == "candidate":
                row[-1] = "3" if row[0] == "2" else "6"
        # Preserve control order but reverse candidate order.
        rows.sort(key=lambda row: int(row[4]) * (1 if row[1] == "control" else -1))
        report = analyze(stream(rows), 100)
        first, second, third = report["rounds"]
        self.assertEqual(first["control_ms"]["p95"], 14)
        self.assertEqual(first["candidate_ms"]["p95"], 14)
        self.assertEqual(first[DELTA], {
            "min": -10, "p50": 0, "p95": 10, "p99": 10, "max": 96, "max_sample": 100,
        })
        self.assertEqual(second[DELTA]["p95"], -1)
        self.assertEqual(third[DELTA]["p95"], 2)
        self.assertEqual(report["p95_range_across_rounds"][DELTA], [-1, 10])

    def test_nearest_rank_and_additional_round(self):
        rows = records(20, 4)
        rows[-1][-1] = "400"
        result = analyze(stream(rows), 20, 4)["rounds"][-1]
        self.assertEqual(result["round"], 4)
        self.assertEqual(float(result[DELTA]["p95"]), 0.1)
        self.assertEqual(result[DELTA]["p99"], 396)

    def test_missing_single_pair_symmetric_drop_or_whole_round(self):
        rows = records()
        for incomplete in (rows[:-1], rows[:-4], rows[::2], []):
            with self.assertRaisesRegex(ValueError, "missing"):
                analyze(stream(incomplete), 2)
        for samples, rounds in ((0, 3), (2, 2)):
            with self.assertRaises(ValueError):
                analyze(stream(records(samples, rounds)), samples, rounds)

    def test_duplicate_even_if_total_count_matches(self):
        rows = records()
        rows[-1] = rows[-2]
        with self.assertRaisesRegex(ValueError, "duplicate"):
            analyze(stream(rows), 2)

    def test_invalid_or_mismatched_field(self):
        for field, values in enumerate((
            ("4", "0", "03"), ("candidate2",), ("night",), ("off", "changed"),
            ("3", "-1", "2.0"), ("wrong-pose", "  ", ""),
            ("", "0", "-1", "nan", "Inf", "1e400", "1e-400", "1_0", "12ms"),
        )):
            for value in values:
                with self.subTest(field=field, value=value), self.assertRaises(ValueError):
                    rows = records()
                    rows[-1][field] = value
                    analyze(stream(rows), 2)

    def test_duplicate_sample_identity_across_slots(self):
        rows = records()
        for row in rows:
            row[5] = "same-frame"
        with self.assertRaisesRegex(ValueError, "duplicate sample_id"):
            analyze(stream(rows), 2)

    def test_same_variant_in_both_arms(self):
        rows = records()
        for row in rows:
            row[3] = "off"
        with self.assertRaisesRegex(ValueError, "distinct variant"):
            analyze(stream(rows), 2)

    def test_malformed_csv(self):
        for extra in ('"unfinished', "short,row", "1,control,w,v,1,id,2,extra", ""):
            with self.assertRaises((ValueError, csv.Error)):
                analyze(io.StringIO(stream(records()).getvalue() + extra + "\n"), 2)
        with self.assertRaisesRegex(ValueError, "header"):
            analyze(io.StringIO(HEADER.replace("gpu_ms", "cpu_ms")), 2)

    def test_cli_json_or_error_without_partial_report(self):
        for valid in (True, False):
            output, errors = io.StringIO(), io.StringIO()
            rows = records() if valid else records()[:-1]
            with patch("sys.argv", ["paired_cost.py", "data.csv", "--samples", "2"]), \
                    patch("builtins.open", return_value=stream(rows)), \
                    redirect_stdout(output), redirect_stderr(errors):
                if valid:
                    main()
                    result = json.loads(output.getvalue())
                    self.assertEqual(result["p95_range_across_rounds"][DELTA], [0.1, 0.1])
                else:
                    with self.assertRaises(SystemExit) as error:
                        main()
                    self.assertEqual(error.exception.code, 2)
                    self.assertIn("missing", errors.getvalue())
                    self.assertEqual(output.getvalue(), "")


if __name__ == "__main__":
    unittest.main()
