from pathlib import Path
import tempfile
import unittest

import case_log


class CaseLogTests(unittest.TestCase):
    def test_real_linux_inventory_and_fail_closed_mutations(self):
        app = Path(__file__).resolve().parents[2] / "app"
        cases = case_log.expected_cases(app, "integration", 0, 1)
        self.assertIn(("section", "parse check: excluding-units", "0"), cases)
        self.assertIn(("expected", "unknown-aircraft", "1"), cases)
        self.assertIn(("section", "Mass trace contract mutations", "0"), cases)
        good = [f"{kind}\t{name}\t1\t2\t{status}\n" for kind, name, status in cases]
        with tempfile.TemporaryDirectory() as temp:
            log = Path(temp) / "cases.tsv"
            log.write_text("".join(good), encoding="utf-8")
            case_log.check(cases, [log])
            for logs in ([], [log, log]):
                with self.assertRaises(ValueError):
                    case_log.check(cases, logs)
            for broken in (good[:-1], good[1:], good + good, good[::-1],
                           [good[0][:-2] + "9\n", *good[1:]]):
                log.write_text("".join(broken), encoding="utf-8")
                with self.assertRaises(ValueError):
                    case_log.check(cases, [log])
