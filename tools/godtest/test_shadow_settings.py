"""Exercise the product shadow vocabulary and the boundaries of shadow comparisons."""
import copy
import hashlib
import json
from pathlib import Path
import tempfile
import unittest

import brief
import catalog
import godtest
from analysis import compare
from graphics_evidence import validate_graphics, validate_shadows
from runner import write_json
from test_godtest import artifacts
from test_graphics_evidence import fixture
from tour_report import OVERRIDES

OPTIONS = dict(shadow_technique="shadowcore", shadow_quality="high", shadow_distance="near",
               shadow_softness="hard", shadow_aircraft_cue="sun", shadow_cloud="off")


def sample(technique):
    requested = dict(OPTIONS, shadow_technique=technique)
    core = technique == "shadowcore"
    effective = dict(technique=technique, quality="high", distance_m=100, softness="hard",
                     aircraft_cue="sun", cloud_shadows=False, native=not core, projected=True)
    if core:
        effective["shadow_core_fit"] = "C++"
    return dict(requested=requested, display=requested.copy(), effective=effective,
                installed=dict(depth_projectors=0, native_projectors=0, field_maps=0), rendering_available=True)


class ShadowSettingsTests(unittest.TestCase):
    def test_plans_keep_all_choices_and_do_not_override_by_default(self):
        cli = godtest.parser()
        flags = [arg for key, value in OPTIONS.items() for arg in ("--" + key.replace("_", "-"), value)]
        for args in (["run", "porter-pass"], ["campaign", "drone-hover", "nitro-drive", "blimp-cruise"],
                     ["graphics-standard"], ["performance-tour"], ["matrix"], ["fleet"], ["quick"]):
            with self.subTest(args=args):
                for case in godtest.plan(cli.parse_args(args + flags)):
                    self.assertEqual({k: case[k] for k in OPTIONS}, OPTIONS)
                for case in godtest.plan(cli.parse_args(args)):
                    self.assertFalse(OPTIONS.keys() & case.keys())
        self.assertTrue(OPTIONS.keys() <= set(OVERRIDES))
        for key, values in catalog.SHADOW_CHOICES.items():
            for value in values:
                catalog.validate(catalog.scenario("smoke", {key: value}))
            for bad in ("invalid", True, []):
                with self.assertRaisesRegex(ValueError, key):
                    catalog.validate(dict(catalog.scenario("smoke"), **{key: bad}))

    def test_pair_is_adjacent_and_conflicts_are_rejected(self):
        cli = godtest.parser()
        args = ["campaign", "mustang-pass", "blimp-cruise", "--shadow-pair", "auto", "shadowcore",
                "--shadow-quality", "medium", "--repeats", "2"]
        cases = godtest.plan(cli.parse_args(args))
        self.assertEqual([c["shadow_technique"] for c in cases], ["auto", "shadowcore"] * 4)
        for first, second in zip(cases[::2], cases[1::2]):
            self.assertEqual(first["shadow_quality"], "medium")
            self.assertEqual(dict(first, shadow_technique="shadowcore"), second)
        for conflict in (["--shadow-technique", "native"], ["--captures"], ["--cadence-pair", "30"]):
            with self.assertRaisesRegex(ValueError, "shadow-pair"):
                godtest.plan(cli.parse_args(args + conflict))

    def test_automatic_accounts_for_requested_overrides(self):
        manifest, identity, phases = fixture()
        manifest.update(OPTIONS)
        receipt = identity["graphics"]
        receipt["recommendation"]["shadow_technique"] = "off"
        receipt["skipped"]["shadow_technique"] = "shadowcore"
        for data in (receipt["overrides"], receipt["expected"], receipt["readback"],
                     identity["effective_display"], phases[0]["graphics_preferences"]):
            data.update(OPTIONS)
        self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "complete")
        receipt["overrides"].pop("shadow_quality")
        self.assertTrue(validate_graphics(manifest, identity, phases)["issues"])

    def test_installed_fitter_does_not_imply_activity_depth(self):
        manifest = catalog.scenario("drone-hover", OPTIONS)
        phase = dict(requested=True, status="complete", id="hover", shadows=sample("shadowcore"))
        def check(candidate):
            return validate_shadows(manifest, dict(effective_display=OPTIONS), [candidate])
        result = check(phase)
        self.assertEqual(result["status"], "observed")
        self.assertEqual(result["samples"][0]["native_projectors"], 0)
        text = brief.render(dict(passed=True, setup={}, shadows=result), compact=True)
        self.assertIn("shadowcore / high (fitter C++)", text)
        for key in ("display", "effective", "installed", "requested"):
            bad = copy.deepcopy(phase)
            del bad["shadows"][key]
            self.assertTrue(check(bad)["issues"])
        phase["shadows"]["installed"]["native_projectors"] = 1
        self.assertTrue(check(phase)["issues"])

    def test_explicit_pair_keeps_the_other_gates(self):
        with tempfile.TemporaryDirectory() as root:
            paths = Path(root) / "a", Path(root) / "b"
            for path, technique in zip(paths, ("auto", "shadowcore")):
                artifacts(path)
                receipt = sample(technique)
                for name in ("manifest.requested.json", "manifest.resolved.json"):
                    config = json.loads((path / name).read_text())
                    write_json(path / name, {**config, **receipt["requested"]})
                runtime = json.loads((path / "runtime.json").read_text())
                runtime["identity"]["effective_display"] = receipt["display"].copy()
                runtime["phases"][0]["shadows"] = receipt
                write_json(path / "runtime.json", runtime)
                files = {"input": "a" * 64}
                digest = hashlib.sha256(json.dumps(files).encode()).hexdigest()
                write_json(path / "snapshot.json", dict(files=files, imports=files, source_digest=digest,
                                                       imported_digest=digest))
            self.assertFalse(compare(*paths, "startup")["eligible"])
            result = compare(*paths, "startup", vary_shadows=True)
            self.assertTrue(result["eligible"], result["reasons"])
            self.assertEqual(result["shadow_changes"], {"shadow_technique": ["auto", "shadowcore"]})
            self.assertFalse(compare(*paths, vary_shadows=True)["eligible"])
            for path in paths:
                execution = json.loads((path / "execution.json").read_text())
                execution["host_identity"] = dict(host_sha256=path.name * 64, boot_sha256="c" * 64)
                write_json(path / "execution.json", execution)
            result = compare(*paths, "startup", vary_shadows=True)
            self.assertIn("host or boot differs", result["reasons"])
            write_json(paths[0] / "execution.json", execution)
            self.assertEqual(compare(*paths, "startup", vary_shadows=True)["host_check"], "matched")
            snapshot = json.loads((paths[1] / "snapshot.json").read_text())
            changed = {"input": "b" * 64}
            write_json(paths[1] / "snapshot.json", dict(snapshot, imports=changed,
                       imported_digest=hashlib.sha256(json.dumps(changed).encode()).hexdigest()))
            result = compare(*paths, "startup", vary_shadows=True)
            self.assertIn("frozen source or imports differ", result["reasons"])
            write_json(paths[1] / "snapshot.json", snapshot)
            runtime["identity"]["effective_display"]["tree_detail"] = "simple"
            write_json(paths[1] / "runtime.json", runtime)
            self.assertFalse(compare(*paths, "startup", vary_shadows=True)["eligible"])
