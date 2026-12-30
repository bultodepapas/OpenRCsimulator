"""FWU-02/50 fleet ledger checks, profile refresh and negative controls."""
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
    data = {"format": "openrc-aircraft v2", "reference": {}, "aero": {"surfaces": {}},
            "capabilities": {}, "propulsion": {}}
    if tail:
        data["aero"]["surfaces"]["horizontal"] = {}
    else:
        data["capabilities"]["airframe_layout"] = "tailless"
    if propeller:
        data["propulsion"] = {"kind": "electric_prop", "motor": {"id": "drive"},
                              "propeller": {"rotating_inertia": {"value": 1}}}
    else:
        data["capabilities"]["energy"] = "finite_liquid_fuel"
        data["fuel_system"] = {"tanks": ["tank"]}
        data["propulsion"] = {"kind": "turbine", "fuel_consumption": {"value": 1}}
    for dotted in keys:
        cursor = data
        parts = dotted.split(".")
        for part in parts[:-1]:
            cursor = cursor.setdefault(part, {})
        value = {"normal_force": [[0, 1]], "pfactor_moment": [[0, 1]], "wash_factor": [1, 1]}
        cursor[parts[-1]] = {"value": value.get(parts[-1], 1)}
    return data


ALL_TIER0 = [path for code, _, path in LEDGER.MECHANISMS if code in LEDGER.TIER0 and isinstance(path, str)]
COMMON = [path for code, _, path in LEDGER.MECHANISMS if LEDGER.TIER0.get(code) == "all"]


class LedgerCase(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="fwu-ledger-")
        self.addCleanup(self._tmp.cleanup)
        self.dir = Path(self._tmp.name)
        self.data = self.dir / "aircraft"
        self.data.mkdir()
        self.profile = self.dir / "profile.json"

    def put(self, stem, data):
        path = self.data / f"{stem}.json"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(data))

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
        self.put("b", airplane(propeller=False, tail=False, keys=COMMON))

    def test_clean_pass(self):
        self.write()
        code, out, _ = self.check()
        self.assertEqual(code, 0, out)
        self.assertIn("2 aircraft", out)
        self.assertIn("clean", out)

    def test_not_applicable_mechanisms_need_no_waiver(self):
        self.write()
        entry = self.load()["aircraft"]["b"]
        self.assertIn("FUEL", entry["present"])
        self.assertFalse(entry["waivers"])

    def test_added_key(self):
        self.write()
        self.put("a", airplane(keys=ALL_TIER0 + ["aero.ground_effect.extra", "aero.wing_polar"]))
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        self.assertIn("a: mechanisms changed (added: POL", out)
        self.assertIn("update the profile in the same change", out)

    def test_removed_key(self):
        self.write()
        self.put("a", airplane(keys=[p for p in ALL_TIER0 if not p.startswith("aero.ground_effect.")]))
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        self.assertIn("removed: GE", out)
        self.write()
        code, out, _ = self.check()
        self.assertEqual(code, 1, out)
        self.assertIn("a: open tier-0 gap GE", out)
        self.assertNotIn("clean", out)

    def test_policy_cannot_be_downgraded_in_the_profile(self):
        self.write()
        profile = self.load()
        profile["mechanisms"]["GE"]["tier"] = 1
        profile["mechanisms"]["DW"]["applies_to"] = "propeller"
        profile["descriptive"].append("NF")
        self.save(profile)
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        for key in ("GE", "DW", "descriptive"):
            self.assertIn(key, out)
        self.write()
        self.assertEqual(self.check()[0], 0)

    def test_deleting_a_module_does_not_remove_its_requirements(self):
        data = airplane(keys=ALL_TIER0)
        del data["aero"]["surfaces"]["horizontal"]
        del data["propulsion"]["propeller"]
        self.put("a", data)
        self.write()
        self.assertEqual(set(self.load()["aircraft"]["a"]["waivers"]), {"DW", "NF", "SS", "PF", "TA", "SPIN"})
        self.assertEqual(self.check()[0], 1)

    def test_new_aircraft_file(self):
        self.write()
        self.put("c", airplane())
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        self.assertIn("c: new aircraft file not in the profile", out)

    def test_nested_file_with_same_stem_does_not_inherit_base_waivers(self):
        self.put("a", airplane(keys=COMMON))
        self.write()
        profile = self.load()
        for waiver in profile["aircraft"]["a"]["waivers"].values():
            waiver.update(status="waived", reason="Base fixture only")
        self.save(profile)
        self.assertEqual(self.check()[0], 0)
        self.put("battery/a", airplane(keys=COMMON))
        self.write()
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        self.assertIn("battery/a: open tier-0 gap SS", out)

    def test_removed_aircraft_file(self):
        self.write()
        self.drop("b")
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        self.assertIn("b: profile lists an aircraft file that no longer exists", out)

    def test_missing_waiver(self):
        self.put("b", airplane(propeller=False, tail=False))
        self.write()
        profile = self.load()
        del profile["aircraft"]["b"]["waivers"]["GE"]
        self.save(profile)
        code, out, _ = self.check()
        self.assertEqual(code, 1)
        self.assertIn("b: tier-0 mechanism GE (all) is absent without a valid waiver", out)

    def test_waiver_without_reason_is_invalid(self):
        self.put("b", airplane(propeller=False, tail=False, keys=COMMON[1:]))
        self.write()
        profile = self.load()
        waiver = next(iter(profile["aircraft"]["b"]["waivers"].values()))
        for reason in ("", "  ", 1, LEDGER.GAP_REASON):
            with self.subTest(reason=reason):
                waiver.update(status="waived", reason=reason)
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
        self.put("b", airplane(propeller=False, tail=False))
        self.write()
        profile = self.load()
        profile["aircraft"]["b"]["waivers"]["GE"] = {"status": "waived", "reason": "decision"}
        profile["aircraft"]["b"]["waivers"]["RT"] = {"status": "not_applicable", "reason": "physical"}
        self.save(profile)
        code, out, _ = self.check()
        self.assertEqual(code, 1, out)
        self.assertIn("6 open gaps, 1 waived, 1 not applicable", out)


class WriteProfileTests(LedgerCase):
    def test_waiver_preserved(self):
        keys = [key for key in COMMON if key not in ("aero.ground_effect.induced_coefficient", "aero.surfaces.body_cy_beta")]
        self.put("b", airplane(propeller=False, tail=False, keys=keys))
        self.write()
        profile = self.load()
        profile["aircraft"]["b"]["waivers"]["GE"] = {"status": "waived", "reason": "decision 7"}
        self.save(profile)
        self.put("b", airplane(propeller=False, tail=False, keys=keys + ["aero.surfaces.body_cy_beta"]))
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
        self.put("b", airplane(propeller=False, tail=False, keys=["aero.ground_effect.induced_coefficient"]))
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
        self.put("thin", airplane(keys=ALL_TIER0))
        self.write()
        self.assertEqual(self.check()[0], 0)

    def test_absent_kind_cannot_hide_an_electric_drive(self):
        data = airplane(keys=ALL_TIER0)
        data["propulsion"]["kind"] = "absent"
        self.put("mixed", data)
        code, _, err = self.check()
        self.assertEqual(code, 2)
        self.assertIn("mixed.json: inconsistent unpowered installation", err)

    def test_receipt_exception_is_limited_to_the_trainer_visual(self):
        receipt = {"source_sha256": {}, "sha256": "", "blender": "", "triangles": 0}
        self.put("glider/model-geometry", receipt)
        self.put("a", airplane(keys=ALL_TIER0))
        self.write()
        self.assertEqual(set(self.load()["aircraft"]), {"a"})
        self.put("other/model-geometry", receipt)
        code, _, err = self.check()
        self.assertEqual(code, 2)
        self.assertIn("other/model-geometry.json", err)

    def test_bad_profile(self):
        self.put("a", airplane())
        self.profile.write_text("[]")
        code, _, err = self.check()
        self.assertEqual(code, 2)
        self.assertIn("profile.json", err)


class RealTreeTests(unittest.TestCase):
    def test_floatplanes_are_in_the_fleet_and_the_committed_profile(self):
        fleet = dict(LEDGER.load_fleet())
        profile = json.loads(LEDGER.PROFILE.read_text(encoding="utf-8"))
        for path in LEDGER.FLOATPLANES.glob("*.json"):
            name = "floatplanes/" + path.stem
            self.assertIn(name, fleet)
            self.assertIn(name, profile["aircraft"])

    def test_glider_installations_keep_distinct_requirements(self):
        fleet = dict(LEDGER.load_fleet())
        trainer = fleet["glider/glider_trainer"]
        numbers = LEDGER.numbers(trainer)
        for key in ("static_thrust_n", "thrust_to_weight", "static_rpm", "wake_q_ratio"):
            self.assertIsNone(numbers[key])
        mechanisms = LEDGER.default_mechanisms()
        trainer_required = set(LEDGER.required_absent(trainer, [], mechanisms))
        minuet_required = set(LEDGER.required_absent(fleet["glider/minuet_e"], [], mechanisms))
        self.assertTrue({"GE", "RT", "DW"} <= trainer_required)
        self.assertEqual(minuet_required - trainer_required, {"SPIN", "NF", "PF", "SS", "TA"})

    def test_geometry_change_only_reopens_affected_waivers(self):
        fleet = dict(LEDGER.load_fleet())
        profile = LEDGER.read_profile(LEDGER.PROFILE)
        stem = "synthetic_stik_electric_4s"
        fleet[stem]["propulsion"]["propeller"]["diameter"]["value"] *= 1.1
        fleet["moonrunner_x99"]["reference"]["wing_span"]["value"] *= 1.1
        refreshed = LEDGER.build_profile(fleet.items(), profile)
        for aircraft, expected in ((stem, {"NF", "PF", "SS"}), ("moonrunner_x99", {"SS"})):
            decisions = refreshed["aircraft"][aircraft]["waivers"]
            self.assertEqual({k for k, v in decisions.items() if v["status"] == "gap"}, expected)

    def test_zero_force_is_a_gap_but_zero_thrust_angles_are_valid(self):
        fleet = dict(LEDGER.load_fleet())
        original = LEDGER.read_profile(LEDGER.PROFILE)
        data = fleet["mega_stick"]
        data["aero"]["surfaces"]["body_crossflow_area"]["value"] = 0
        data["aero"]["surfaces"].pop("body_crossflow_position", None)
        prop = data["propulsion"]["propeller"]
        prop["thrust_angles"]["value"] = [0, 0]
        prop["slipstream"]["wash_factor"]["value"] = [0, 0]
        for row in prop["normal_force"]["value"]:
            row[1] = 0
        refreshed = LEDGER.build_profile(fleet.items(), original)
        self.assertEqual(set(refreshed["aircraft"]["mega_stick"]["waivers"]), {"XF", "NF", "SS"})
        self.assertEqual(LEDGER.check_fleet(fleet.items(), refreshed)[1]["gap"], 3)

    def test_pusher_exemption_does_not_follow_a_tractor_conversion(self):
        fleet = dict(LEDGER.load_fleet())
        profile = LEDGER.read_profile(LEDGER.PROFILE)
        fleet["moonrunner_x99"]["capabilities"]["propulsion_layout"] = "single_tractor"
        findings, _ = LEDGER.check_fleet(fleet.items(), profile)
        self.assertIn("moonrunner_x99: installation changed", "\n".join(findings))
        refreshed = LEDGER.build_profile(fleet.items(), profile)
        findings, counts = LEDGER.check_fleet(fleet.items(), refreshed)
        self.assertEqual(counts["gap"], 1)
        self.assertIn("moonrunner_x99: open tier-0 gap SS", "\n".join(findings))

    def test_pack_and_base_have_independent_requirements(self):
        # Mutate only a detached copy, then refresh the profile as a generator would.
        fleet = dict(LEDGER.load_fleet())
        original = LEDGER.read_profile(LEDGER.PROFILE)
        self.assertEqual(LEDGER.build_profile(fleet.items(), original), original)
        for stem, path, code in (
                ("battery/stik_electric_6s_pack", "propulsion.propeller.normal_force", "NF"),
                ("battery/moonrunner_x99_6s_pack", "aero.ground_effect", "GE"),
                ("stik_glow_61fx_2t", "propulsion.engine.glow_installation", "FUEL"),
                ("mega_stick", "propulsion.engine.shaft", "SPIN"),
                ("sebart_avanti_s_a200", "propulsion.fuel_consumption", "FUEL")):
            with self.subTest(stem=stem):
                data = copy.deepcopy(fleet[stem])
                parent, key = path.rsplit(".", 1)
                del LEDGER.node(data, parent)[key]
                candidate = {**fleet, stem: data}.items()
                refreshed = LEDGER.build_profile(candidate, original)
                findings, counts = LEDGER.check_fleet(candidate, refreshed)
                self.assertGreater(counts["gap"], 0)
                self.assertIn(f"{stem}: open tier-0 gap {code}", "\n".join(findings))

    def test_repository_profile_passes(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = LEDGER.main(["--check"])
        self.assertEqual(code, 0, out.getvalue())


if __name__ == "__main__":
    unittest.main()
