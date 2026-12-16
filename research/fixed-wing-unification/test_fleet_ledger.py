"""FWU-02 fleet ledger check: presence, waivers, exit codes, and the real tree."""
import contextlib
import copy
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location("fleet_ledger", HERE / "fleet_ledger.py")
LEDGER = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(LEDGER)


def airplane(propeller=True, tail=True, keys=()):
    """Tiny synthetic openrc-aircraft v2 file; `keys` are extra dotted mechanism paths."""
    data = {"format": "openrc-aircraft v2", "reference": {}, "aero": {"surfaces": {}}, "propulsion": {}}
    if tail:
        data["aero"]["surfaces"]["horizontal"] = {}
    if propeller:
        data["propulsion"]["propeller"] = {}
    for dotted in keys:
        cursor = data
        parts = dotted.split(".")
        for part in parts[:-1]:
            cursor = cursor.setdefault(part, {})
        cursor[parts[-1]] = {"value": 1}
    return data


ALL_TIER0 = [path for code, _, path in LEDGER.MECHANISMS if code in LEDGER.TIER0]


class LedgerCase(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="fwu-ledger-")
        self.addCleanup(self._tmp.cleanup)
        self.dir = Path(self._tmp.name)
        self.data = self.dir / "aircraft"
        self.data.mkdir()
        self.profile = self.dir / "profile.json"

    def put(self, stem, data):
        (self.data / f"{stem}.json").write_text(json.dumps(data))

    def drop(self, stem):
        (self.data / f"{stem}.json").unlink()

    def run_cli(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = LEDGER.main(["--data", str(self.data), *args])
        return code, out.getvalue(), err.getvalue()

    def write(self):
        code, _, _ = self.run_cli("--write-profile", str(self.profile))
        self.assertEqual(code, 0)

    def check(self, *extra):
        return self.run_cli("--check", str(self.profile), *extra)

    def load(self):
        return json.loads(self.profile.read_text())

    def save(self, profile):
        self.profile.write_text(json.dumps(profile))


class CheckTests(LedgerCase):
    def setUp(self):
        super().setUp()
        self.put("a", airplane(keys=ALL_TIER0))
        self.put("b", airplane(propeller=False, tail=False))

    def test_clean_pass(self):
        self.write()
        code, out, _ = self.check()
        self.assertEqual(code, 0, out)
        self.assertIn("2 aircraft", out)
        self.assertIn("clean", out)

    def test_not_applicable_mechanisms_need_no_waiver(self):
        self.write()
        waivers = self.load()["aircraft"]["b"]["waivers"]
        for code in ("DW", "TA", "NF", "PF", "SS"):
            self.assertNotIn(code, waivers)
        self.assertEqual(set(waivers), {"GE", "BCY", "XF", "WBL", "RT"})

    def test_added_key(self):
        self.write()
        self.put("a", airplane(keys=ALL_TIER0 + ["aero.ground_effect.extra", "aero.wing_polar"]))
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        self.assertIn("a: mechanisms changed (added: POL", out)
        self.assertIn("update the profile in the same change", out)

    def test_removed_key(self):
        self.write()
        self.put("a", airplane(keys=[p for p in ALL_TIER0 if p != "aero.ground_effect"]))
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        self.assertIn("removed: GE", out)

    def test_new_aircraft_file(self):
        self.write()
        self.put("c", airplane())
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        self.assertIn("c: new aircraft file not in the profile", out)

    def test_removed_aircraft_file(self):
        self.write()
        self.drop("b")
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        self.assertIn("b: profile lists an aircraft file that no longer exists", out)

    def test_missing_waiver(self):
        self.write()
        profile = self.load()
        del profile["aircraft"]["b"]["waivers"]["GE"]
        self.save(profile)
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        self.assertIn("b: tier-0 mechanism GE (all) is absent without a valid waiver", out)

    def test_waiver_without_reason_is_invalid(self):
        self.write()
        profile = self.load()
        profile["aircraft"]["b"]["waivers"]["GE"] = {"status": "waived", "reason": ""}
        self.save(profile)
        self.assertEqual(self.check()[0], 1)

    def test_stale_waiver(self):
        self.write()
        profile = self.load()
        profile["aircraft"]["a"]["waivers"]["GE"] = {"status": "gap", "reason": "x"}
        self.save(profile)
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        self.assertIn("a: waiver for GE is stale", out)

    def test_report_only_prints_findings_and_exits_zero(self):
        self.write()
        self.put("c", airplane())
        code, out, _ = self.check("--report-only")
        self.assertEqual(code, 0)
        self.assertIn("FAIL c: new aircraft file", out)

    def test_summary_counts_statuses(self):
        self.write()
        profile = self.load()
        profile["aircraft"]["b"]["waivers"]["GE"] = {"status": "waived", "reason": "decision"}
        profile["aircraft"]["b"]["waivers"]["RT"] = {"status": "not_applicable", "reason": "physical"}
        self.save(profile)
        code, out, _ = self.check()
        self.assertEqual(code, 0, out)
        self.assertIn("3 open gaps, 1 waived, 1 not applicable", out)


class WriteProfileTests(LedgerCase):
    def test_waiver_preserved(self):
        self.put("b", airplane(propeller=False, tail=False))
        self.write()
        profile = self.load()
        profile["aircraft"]["b"]["waivers"]["GE"] = {"status": "waived", "reason": "decision 7"}
        self.save(profile)
        self.put("b", airplane(propeller=False, tail=False, keys=["aero.surfaces.body_cy_beta"]))
        self.write()
        after = self.load()["aircraft"]["b"]
        self.assertEqual(after["waivers"]["GE"], {"status": "waived", "reason": "decision 7"})
        self.assertIn("BCY", after["present"])
        self.assertNotIn("BCY", after["waivers"])
        self.assertEqual(self.check()[0], 0)

    def test_waiver_dropped_when_present(self):
        self.put("b", airplane(propeller=False, tail=False))
        self.write()
        profile = self.load()
        profile["aircraft"]["b"]["waivers"]["GE"] = {"status": "waived", "reason": "decision 7"}
        self.save(profile)
        self.put("b", airplane(propeller=False, tail=False, keys=["aero.ground_effect"]))
        self.write()
        entry = self.load()["aircraft"]["b"]
        self.assertNotIn("GE", entry["waivers"])
        self.assertIn("GE", entry["present"])

    def test_gap_default_and_descriptive_never_required(self):
        self.put("b", airplane(keys=["propulsion.engine.shaft"]))
        self.write()
        entry = self.load()["aircraft"]["b"]
        self.assertEqual(entry["waivers"]["GE"], {"status": "gap", "reason": LEDGER.GAP_REASON})
        self.assertIn("SH", entry["present"])
        for code in LEDGER.DESCRIPTIVE:
            self.assertNotIn(code, entry["waivers"])


class RobustnessTests(LedgerCase):
    def test_malformed_json_names_file(self):
        (self.data / "broken.json").write_text("{not json")
        for args in ((), ("--check", str(self.profile))):
            code, _, err = self.run_cli(*args)
            self.assertEqual(code, 2)
            self.assertIn("broken.json", err)

    def test_missing_keys_in_table_mode_name_file(self):
        self.put("thin", airplane())
        code, _, err = self.run_cli()
        self.assertEqual(code, 2)
        self.assertIn("thin.json", err)
        self.assertNotIn("Traceback", err)

    def test_check_works_without_numbers_keys(self):
        self.put("thin", airplane())
        self.write()
        self.assertEqual(self.check()[0], 0)

    def test_bad_profile(self):
        self.put("a", airplane())
        self.profile.write_text("[]")
        code, _, err = self.check()
        self.assertEqual(code, 2)
        self.assertIn("profile.json", err)


class RealTreeTests(unittest.TestCase):
    def test_repository_profile_passes(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = LEDGER.main(["--check"])
        self.assertEqual(code, 0, out.getvalue())


if __name__ == "__main__":
    unittest.main()
