"""Failure controls for the mandatory fixed-brake reference gate."""
from __future__ import annotations

import copy
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest import mock

import fixed_brake_legacy as gate


class ComparisonTests(unittest.TestCase):
    def setUp(self) -> None:
        fixture_path = gate.ROOT / "app/tests/fixtures/fixed_brake_legacy_outputs.json"
        self.fixture = json.loads(fixture_path.read_text(encoding="utf-8"))
        self.reference = {
            "format": "openrc-fixed-brake-legacy-capture v1",
            "os": "Linux",
            "engine": self.fixture["engine"],
            "physics_hz": self.fixture["physics_hz"],
            "session_sha256": gate.SESSION_OLD,
            "trace_sha256": gate.TRACE_OLD,
            "outputs": {},
        }
        for name in gate.IDS:
            row = dict(self.fixture["outputs"][name])
            row.update(self.fixture.get("outputs_by_os", {}).get("Linux", {}).get(name, {}))
            row.update(checkpoint_value={"test": 1}, metadata_value={"test": "x"}, csv_value="row\n")
            self.reference["outputs"][name] = row

    def test_all_original_golden_digests_are_required(self) -> None:
        gate.check_goldens(self.reference, self.fixture)
        for aircraft in gate.IDS:
            for field in gate.FIELDS:
                changed = copy.deepcopy(self.reference)
                changed["outputs"][aircraft][field] = "0" * 64
                with self.subTest(aircraft=aircraft, field=field), self.assertRaises(ValueError):
                    gate.check_goldens(changed, self.fixture)

    def test_every_candidate_digest_and_full_value_is_required(self) -> None:
        gate.check_comparison(self.reference, self.reference)
        for aircraft in gate.IDS:
            for field in gate.FIELDS:
                changed = copy.deepcopy(self.reference)
                changed["outputs"][aircraft][field] = "0" * 64
                with self.subTest(aircraft=aircraft, field=field), self.assertRaises(ValueError):
                    gate.check_comparison(self.reference, changed)
            for field in ("checkpoint_value", "metadata_value", "csv_value"):
                changed = copy.deepcopy(self.reference)
                changed["outputs"][aircraft][field] = "different"
                with self.subTest(aircraft=aircraft, field=field), self.assertRaises(ValueError):
                    gate.check_comparison(self.reference, changed)

    def test_one_bit_digest_change_including_three_tick_state_fails(self) -> None:
        for field in gate.FIELDS:
            changed = copy.deepcopy(self.reference)
            row = changed["outputs"]["gp-extra-300s-60"]
            digest = row[field]
            row[field] = format(int(digest[0], 16) ^ 1, "x") + digest[1:]
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "candidate differs"):
                gate.check_comparison(self.reference, changed)

    def test_candidate_numeric_drift_is_not_normalized(self) -> None:
        reference = copy.deepcopy(self.reference)
        aircraft = "gp-extra-300s-60"
        reference["outputs"][aircraft]["checkpoint_value"] = {"state": [0.0, 1.0]}
        candidate = copy.deepcopy(reference)
        candidate["outputs"][aircraft]["checkpoint_value"]["state"][1] += 0.000001
        with self.assertRaisesRegex(ValueError, "candidate full value differs"):
            gate.check_comparison(reference, candidate)

    def test_full_values_preserve_types_and_signed_zero_even_with_a_stale_digest(self) -> None:
        aircraft = "gp-extra-300s-60"
        for old, new in ((True, 1), (1, 1.0), (0.0, -0.0)):
            reference, candidate = copy.deepcopy(self.reference), copy.deepcopy(self.reference)
            reference["outputs"][aircraft]["checkpoint_value"]["test"] = old
            candidate["outputs"][aircraft]["checkpoint_value"]["test"] = new
            with self.subTest(old=old, new=new), self.assertRaisesRegex(ValueError, "candidate full value differs"):
                gate.check_comparison(reference, candidate)

    def test_bad_host_missing_aircraft_and_missing_values_fail(self) -> None:
        for mutation in ("host", "engine", "physics_hz", "missing_aircraft", "missing_full_value", "bad_digest", "old_owner"):
            capture = copy.deepcopy(self.reference)
            row = capture["outputs"][sorted(gate.IDS)[0]]
            if mutation == "host": capture["os"] = "unknown"
            if mutation == "engine": capture["engine"] = gate.CURRENT_CAPTURE_ENGINE
            if mutation == "physics_hz": capture["physics_hz"] += 1
            if mutation == "missing_aircraft": capture["outputs"].pop(sorted(gate.IDS)[0])
            if mutation == "missing_full_value": row.pop("csv_value")
            if mutation == "bad_digest": row["checkpoint"] = "g" * 64
            if mutation == "old_owner": capture["session_sha256"] = "0" * 64
            with tempfile.TemporaryDirectory() as directory:
                path = Path(directory) / "capture.json"
                path.write_text(json.dumps(capture), encoding="utf-8")
                with self.subTest(mutation=mutation), self.assertRaises(ValueError):
                    gate.load_capture(path, self.fixture, True, self.fixture["engine"])

    def test_current_capture_uses_actual_current_engine_not_frozen_identity(self) -> None:
        current = copy.deepcopy(self.reference)
        current["engine"] = gate.CURRENT_CAPTURE_ENGINE
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "capture.json"
            path.write_text(json.dumps(current), encoding="utf-8")
            gate.load_capture(path, self.fixture, True, gate.CURRENT_CAPTURE_ENGINE)
            with self.assertRaises(ValueError):
                gate.load_capture(path, self.fixture, True, self.fixture["engine"])
        with self.assertRaises(ValueError):
            gate.check_comparison(self.reference, current)

    def test_matched_capture_requires_both_overlay_owner_identities(self) -> None:
        current = copy.deepcopy(self.reference)
        current["engine"] = gate.CURRENT_CAPTURE_ENGINE
        current["trace_sha256"] = gate.TRACE_LAW_OVERLAY
        current["session_sha256"] = gate.SESSION_IDENTITY_OVERLAY
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "capture.json"
            path.write_text(json.dumps(current), encoding="utf-8")
            gate.load_capture(path, self.fixture, True, gate.CURRENT_CAPTURE_ENGINE,
                              gate.TRACE_LAW_OVERLAY, gate.SESSION_IDENTITY_OVERLAY)
            with self.assertRaises(ValueError):
                gate.load_capture(path, self.fixture, True, gate.CURRENT_CAPTURE_ENGINE)
            current["trace_sha256"] = gate.TRACE_OLD
            path.write_text(json.dumps(current), encoding="utf-8")
            with self.assertRaises(ValueError):
                gate.load_capture(path, self.fixture, True, gate.CURRENT_CAPTURE_ENGINE,
                                  gate.TRACE_LAW_OVERLAY, gate.SESSION_IDENTITY_OVERLAY)
            current["trace_sha256"] = gate.TRACE_LAW_OVERLAY
            current["session_sha256"] = gate.SESSION_OLD
            path.write_text(json.dumps(current), encoding="utf-8")
            with self.assertRaises(ValueError):
                gate.load_capture(path, self.fixture, True, gate.CURRENT_CAPTURE_ENGINE,
                                  gate.TRACE_LAW_OVERLAY, gate.SESSION_IDENTITY_OVERLAY)

    def test_one_bit_change_to_any_candidate_input_fails(self) -> None:
        fuel = (gate.ROOT / "app/data/fuels/openrc-fuel-registry.json").read_bytes()
        avanti = (gate.ROOT / "app/data/aircraft/sebart_avanti_s_a200.json").read_bytes()
        extra = (gate.ROOT / "app" / gate.EXTRA_PATH).read_bytes()
        stik = (gate.ROOT / "app" / gate.STIK_PATH).read_bytes()
        inputs = [fuel, avanti, extra, stik]
        gate.check_input_bytes(*inputs)
        for index in range(len(inputs)):
            changed = inputs.copy()
            changed[index] = bytes([changed[index][0] ^ 1]) + changed[index][1:]
            with self.subTest(index=index), self.assertRaises(ValueError):
                gate.check_input_bytes(*changed)

    def _avanti_inputs(self) -> tuple[bytes, bytes, bytes, bytes]:
        project = gate.ROOT / "app"
        return ((project / "data/fuels/openrc-fuel-registry.json").read_bytes(),
                (project / "data/aircraft/sebart_avanti_s_a200.json").read_bytes(),
                (project / gate.EXTRA_PATH).read_bytes(), (project / gate.STIK_PATH).read_bytes())

    def _avanti_prior(self, avanti: bytes) -> bytes:
        for current_block, prior_block in gate.AVANTI_FWU_EDITS:
            avanti = gate.replace_once(avanti, current_block, prior_block, "test")
        return avanti

    def test_avanti_fwu_blocks_are_the_only_change_from_the_prior_pin(self) -> None:
        fuel, avanti, extra, stik = self._avanti_inputs()
        self.assertEqual(gate.sha(avanti), gate.AVANTI_CURRENT)
        prior = self._avanti_prior(avanti)
        self.assertEqual(gate.sha(prior), gate.AVANTI_PRIOR)
        gate.check_input_bytes(fuel, avanti, extra, stik)
        gate.check_input_bytes(fuel, prior, extra, stik)
        for current_block, _ in gate.AVANTI_FWU_EDITS:
            for altered in (avanti.replace(current_block, b"", 1), avanti + current_block,
                            avanti.replace(current_block, current_block.replace(b'"value":', b'"VALUE":', 1), 1)):
                # A refreshed current hash alone must not admit a missing,
                # duplicated or changed FWU quantity or provenance.
                with self.subTest(block=current_block[:40], length=len(altered)), \
                     mock.patch.object(gate, "AVANTI_CURRENT", gate.sha(altered)), self.assertRaises(ValueError):
                    gate.check_input_bytes(fuel, altered, extra, stik)
        altered = avanti.replace(b'"format":', b'"FORMAT":', 1)
        self.assertNotEqual(avanti, altered)
        with mock.patch.object(gate, "AVANTI_CURRENT", gate.sha(altered)), \
             self.assertRaisesRegex(ValueError, "evolution differs"):
            gate.check_input_bytes(fuel, altered, extra, stik)

    def test_avanti_cmq_is_the_only_change_from_the_r4_prior_pin(self) -> None:
        fuel, current, extra, stik = self._avanti_inputs()
        avanti = self._avanti_prior(current)
        self.assertEqual(gate.sha(avanti), gate.AVANTI_PRIOR)
        prior = gate.replace_once(avanti, gate.AVANTI_CMQ_CURRENT, gate.AVANTI_CMQ_PRIOR, "test")
        self.assertEqual(gate.sha(prior), gate.AVANTI_R4_PRIOR)
        gate.check_input_bytes(fuel, prior, extra, stik)
        block = gate.AVANTI_CMQ_CURRENT
        for altered in (avanti.replace(block, b"", 1), avanti + block,
                        avanti.replace(block, block.replace(b'-8.165939', b'-8.165938', 1), 1),
                        avanti.replace(block, block.replace(b'AV-17-R4', b'AV-17-R5', 1), 1)):
            # A refreshed prior hash alone must not admit a missing,
            # duplicated or changed Cmq quantity or provenance.
            with self.subTest(length=len(altered)), \
                 mock.patch.object(gate, "AVANTI_PRIOR", gate.sha(altered)), self.assertRaises(ValueError):
                gate.check_input_bytes(fuel, altered, extra, stik)

    def test_extra_data_must_be_exactly_the_reviewed_additions_to_the_prior_pin(self) -> None:
        project = gate.ROOT / "app"
        fuel = (project / "data/fuels/openrc-fuel-registry.json").read_bytes()
        avanti = (project / "data/aircraft/sebart_avanti_s_a200.json").read_bytes()
        extra = (project / gate.EXTRA_PATH).read_bytes()
        stik = (project / gate.STIK_PATH).read_bytes()
        gate.check_input_bytes(fuel, avanti, extra, stik)
        for block in gate.EXTRA_ADDITIONS:
            for altered in (extra.replace(block, b"", 1), extra + block,
                            extra.replace(block, block.replace(b'"value":', b'"VALUE":', 1), 1)):
                # Even an incorrectly refreshed current hash cannot admit a
                # missing, duplicated or modified EX-14 addition.
                with self.subTest(block=block[:40], length=len(altered)), \
                     mock.patch.object(gate, "EXTRA_CURRENT", gate.sha(altered)), self.assertRaises(ValueError):
                    gate.check_input_bytes(fuel, avanti, altered, stik)
        altered = extra.replace(b'"format":', b'"FORMAT":', 1)
        self.assertNotEqual(extra, altered)
        with mock.patch.object(gate, "EXTRA_CURRENT", gate.sha(altered)), \
             self.assertRaisesRegex(ValueError, "evolution differs"):
            gate.check_input_bytes(fuel, avanti, altered, stik)

    def test_current_project_matches_candidate_physics_markers(self) -> None:
        gate.check_candidate_physics_identity(gate.ROOT / "app")

    def test_candidate_physics_markers_must_each_occur_once(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            project = Path(directory)
            for path, markers in gate.CANDIDATE_IDENTITY_MARKERS.items():
                target = project / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(b"\n".join(markers))
            gate.check_candidate_physics_identity(project)
            for path, markers in gate.CANDIDATE_IDENTITY_MARKERS.items():
                target = project / path
                original = target.read_bytes()
                for marker in markers:
                    for changed in (original.replace(marker, b"missing", 1), original + b"\n" + marker):
                        target.write_bytes(changed)
                        with self.subTest(path=path, marker=marker, changed=changed), self.assertRaises(ValueError):
                            gate.check_candidate_physics_identity(project)
                    target.write_bytes(original)
            for path in (gate.AERO_PATH, gate.PROPULSION_PATH):
                target = project / path
                original = target.read_bytes()
                declaration = gate.CANDIDATE_IDENTITY_MARKERS[path][0]
                name = b"LOADS_LAW" if path == gate.AERO_PATH else b"COEFFICIENT_LAW"
                for changed in (original.replace(declaration, b"# " + declaration, 1),
                                original + b'\nconst ' + name + b' := "wrong"'):
                    target.write_bytes(changed)
                    with self.subTest(path=path, changed=changed), self.assertRaises(ValueError):
                        gate.check_candidate_physics_identity(project)
                target.write_bytes(original)

    def test_candidate_inventory_tracks_current_paths_and_detects_drift(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory)
            for name in ("main.gd", "project.godot", "data/aircraft/moonrunner_x99.json",
                         "data/fuels/openrc-fuel-registry.json", "tests/fixtures/fixed_brake_legacy_outputs.json",
                         "tests/test_fixed_gear_brake_input.gd"):
                path = app / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("before", encoding="utf-8")
            before = gate.candidate_manifest(app)
            self.assertIn("data/aircraft/moonrunner_x99.json", before)
            self.assertNotIn("data/aircraft/skywalker_x8.json", before)
            (app / "data/aircraft/moonrunner_x99.json").write_text("after", encoding="utf-8")
            self.assertNotEqual(before, gate.candidate_manifest(app))


class ReferenceLawOverlayTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.project = Path(temporary.name)
        self.originals = {
            path: b"# pinned reference\n" + declarations[0] + b"\n# retained code\n"
            for path, declarations in gate.REFERENCE_LAW_DECLARATIONS.items()
        }
        self.originals[gate.TRACE_PATH] += gate.TRACE_HEADER_ENCODING[0] + b"# after the header loop\n"
        self.originals["sim/other.gd"] = b"# another pinned source\n"
        self.fuel, self.avanti = b"fuel", b"avanti"
        self.contract = b"# reference contract\n"
        files = {**self.originals, gate.CONTRACT_PATH: self.contract, "data/fuels/openrc-fuel-registry.json": self.fuel,
                 "data/aircraft/sebart_avanti_s_a200.json": self.avanti, "project.godot": b"project\n"}
        for path, contents in files.items():
            target = self.project / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(contents)
        flight = self.originals[gate.GLOW_FLIGHT_PATH]
        trace = self.originals[gate.TRACE_PATH]
        patched_flight = flight.replace(*gate.REFERENCE_LAW_DECLARATIONS[gate.GLOW_FLIGHT_PATH])
        patched_trace = trace.replace(*gate.REFERENCE_LAW_DECLARATIONS[gate.TRACE_PATH]).replace(
            *gate.TRACE_HEADER_ENCODING)
        patches = {
            "pin_paths": mock.Mock(return_value={path: gate.sha(data) for path, data in self.originals.items()}),
            "REFERENCE_PROJECT": gate.sha(files["project.godot"]),
            "CONTRACT_OLD_LF": gate.sha(self.contract),
            "GLOW_FLIGHT_OLD_LF": gate.sha(flight),
            "GLOW_FLIGHT_LAW_OVERLAY_LF": gate.sha(patched_flight),
            "TRACE_OLD": gate.sha(trace),
            "TRACE_LAW_OVERLAY": gate.sha(patched_trace),
        }
        for name, value in patches.items():
            patcher = mock.patch.object(gate, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)

    def test_candidate_requires_one_exact_current_declaration(self) -> None:
        old, current = gate.REFERENCE_LAW_DECLARATIONS[gate.GLOW_FLIGHT_PATH]
        gate.check_candidate_glow_law(b"extends Node\n" + current + b"\n")
        for data in (old, b"# missing declaration", current + b"\n" + current,
                     current + b"\nconst LAW: String = \"wrong\""):
            with self.subTest(data=data), self.assertRaises(ValueError):
                gate.check_candidate_glow_law(data)

    def test_substitution_requires_exactly_one_original_declaration(self) -> None:
        before, after = gate.REFERENCE_LAW_DECLARATIONS[gate.GLOW_FLIGHT_PATH]
        self.assertEqual(gate.replace_once(b"prefix\n" + before + b"\nsuffix", before, after, "test"),
                         b"prefix\n" + after + b"\nsuffix")
        for data in (b"missing", before + b"\n" + before):
            with self.subTest(data=data), self.assertRaisesRegex(ValueError, "missing or duplicated"):
                gate.replace_once(data, before, after, "test")

    def test_trace_header_encoding_is_one_exact_edit_in_either_line_ending(self) -> None:
        overlay = gate.reference_law_overlay(self.project)
        old, new = gate.TRACE_HEADER_ENCODING
        expected = self.originals[gate.TRACE_PATH].replace(*gate.REFERENCE_LAW_DECLARATIONS[gate.TRACE_PATH]).replace(old, new)
        self.assertEqual(overlay[gate.TRACE_PATH], expected)
        target = self.project / gate.TRACE_PATH
        original = self.originals[gate.TRACE_PATH]
        for changed in (original.replace(old, b"missing\n", 1), original + old):
            target.write_bytes(changed)
            with self.subTest(changed=changed[-40:]), \
                 mock.patch.object(gate, "pin_paths", mock.Mock(return_value={
                     **{path: gate.sha(data) for path, data in self.originals.items()}, gate.TRACE_PATH: gate.sha(changed)})), \
                 mock.patch.object(gate, "TRACE_OLD", gate.sha(changed)), \
                 self.assertRaisesRegex(ValueError, "missing or duplicated"):
                gate.reference_law_overlay(self.project)
        crlf = original.replace(b"\n", b"\r\n")
        target.write_bytes(crlf)
        with mock.patch.object(gate, "pin_paths", mock.Mock(return_value={
                 **{path: gate.sha(data) for path, data in self.originals.items()}, gate.TRACE_PATH: gate.sha(crlf)})), \
             mock.patch.object(gate, "TRACE_OLD", gate.sha(crlf)), \
             mock.patch.object(gate, "TRACE_LAW_OVERLAY", gate.sha(expected.replace(b"\n", b"\r\n"))):
            self.assertEqual(gate.reference_law_overlay(self.project)[gate.TRACE_PATH], expected.replace(b"\n", b"\r\n"))
        target.write_bytes(original)

    def test_changed_reference_and_wrong_derived_trace_pin_fail(self) -> None:
        for path, original in self.originals.items():
            if path not in gate.REFERENCE_LAW_DECLARATIONS:
                continue
            target = self.project / path
            target.write_bytes(original + b"changed")
            with self.subTest(path=path), self.assertRaisesRegex(ValueError, "reference input changed"):
                gate.reference_law_overlay(self.project)
            target.write_bytes(original)
        with mock.patch.object(gate, "TRACE_LAW_OVERLAY", "0" * 64), self.assertRaisesRegex(ValueError, "trace overlay identity"):
            gate.reference_law_overlay(self.project)

    def test_reference_checks_every_overlaid_and_unmodified_source(self) -> None:
        gate.check_reference_inputs(self.project, self.fuel, self.avanti)
        overlay = gate.reference_law_overlay(self.project)
        for path, data in overlay.items():
            (self.project / path).write_bytes(data)
        gate.check_reference_inputs(self.project, self.fuel, self.avanti, overlay)
        for path in self.originals:
            target = self.project / path
            saved = target.read_bytes()
            target.write_bytes(saved + b"changed")
            with self.subTest(path=path), self.assertRaises(ValueError):
                gate.check_reference_inputs(self.project, self.fuel, self.avanti, overlay)
            target.write_bytes(saved)
        with self.assertRaisesRegex(ValueError, "overlay set"):
            gate.check_reference_inputs(self.project, self.fuel, self.avanti, {gate.TRACE_PATH: overlay[gate.TRACE_PATH]})
        changed = dict(overlay)
        changed[gate.TRACE_PATH] += b"changed"
        (self.project / gate.TRACE_PATH).write_bytes(changed[gate.TRACE_PATH])
        with self.assertRaisesRegex(ValueError, "overlay identity"):
            gate.check_reference_inputs(self.project, self.fuel, self.avanti, changed)


class ReferenceIdentityOverlayTests(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.project = Path(temporary.name)
        self.originals = {
            path: b"# pinned reference\n" + b"\n# between edits\n".join(before for before, _ in edits) + b"\n# retained code\n"
            for path, edits in gate.REFERENCE_IDENTITY_EDITS.items()
        }
        self.originals.update({gate.EXTRA_PATH: b"old extra", gate.STIK_PATH: b"old stik", gate.P51_PATH: b"old p51",
                               "sim/other.gd": b"another pinned source"})
        self.fuel, self.avanti = b"fuel", b"avanti"
        self.data_overlay = {gate.EXTRA_PATH: b"current extra", gate.STIK_PATH: b"current stik",
                             gate.P51_PATH: b"current p51"}
        self.contract = (b"# pinned contract\n" + gate.CONTRACT_BEFORE + b"\n"
                         + b"\n".join(before for before, _ in gate.CONTRACT_FWU22_23_EDITS) + b"\n")
        self.contract_patched = self.contract.replace(gate.CONTRACT_BEFORE, gate.CONTRACT_AFTER, 1)
        for before, after in gate.CONTRACT_FWU22_23_EDITS:
            self.contract_patched = self.contract_patched.replace(before, after, 1)
        files = {**self.originals, gate.CONTRACT_PATH: self.contract, "data/fuels/openrc-fuel-registry.json": self.fuel,
                 "data/aircraft/sebart_avanti_s_a200.json": self.avanti, "project.godot": b"project\n"}
        for path, contents in files.items():
            target = self.project / path
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(contents)
        self.hashes = {
            path: (gate.sha(self.originals[path]), gate.sha(self._patched(path)))
            for path in gate.REFERENCE_IDENTITY_EDITS
        }
        self.pins = {path: gate.sha(data) for path, data in self.originals.items()}
        patches = {
            "pin_paths": mock.Mock(return_value=self.pins),
            "REFERENCE_PROJECT": gate.sha(files["project.godot"]),
            "CONTRACT_OLD_LF": gate.sha(self.contract),
            "CONTRACT_OVERLAY_LF": gate.sha(self.contract_patched),
            "REFERENCE_IDENTITY_HASHES": self.hashes,
            "SESSION_IDENTITY_OVERLAY": self.hashes[gate.SESSION_PATH][1],
            "EXTRA_CURRENT": gate.sha(self.data_overlay[gate.EXTRA_PATH]),
            "STIK_CURRENT": gate.sha(self.data_overlay[gate.STIK_PATH]),
            "P51_CURRENT": gate.sha(self.data_overlay[gate.P51_PATH]),
        }
        for name, value in patches.items():
            patcher = mock.patch.object(gate, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)

    def _patched(self, path: str) -> bytes:
        data = self.originals[path]
        for before, after in gate.REFERENCE_IDENTITY_EDITS[path]:
            data = data.replace(before, after, 1)
        return data

    def test_exact_identity_edits_retain_all_other_bytes(self) -> None:
        overlay = gate.reference_identity_overlay(self.project)
        for path in gate.REFERENCE_IDENTITY_EDITS:
            self.assertEqual(overlay[path], self._patched(path))

    def test_contract_overlay_requires_exact_old_and_new_bytes(self) -> None:
        path = self.project / gate.CONTRACT_PATH
        overlay = gate.reference_contract_overlay(self.project)
        self.assertEqual(overlay, self.contract_patched)
        path.write_bytes(overlay)
        gate.check_reference_inputs(self.project, self.fuel, self.avanti, contract_overlay=overlay)
        for changed in (self.contract + b"changed", overlay + b"changed"):
            path.write_bytes(changed)
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                gate.check_reference_inputs(self.project, self.fuel, self.avanti,
                                            contract_overlay=overlay if changed.startswith(overlay) else None)
        path.write_bytes(self.contract)
        with mock.patch.object(gate, "CONTRACT_OVERLAY_LF", "0" * 64), \
             self.assertRaisesRegex(ValueError, "contract overlay differs"):
            gate.reference_contract_overlay(self.project)
        # Checkout line endings do not change the admitted source identity.
        path.write_bytes(self.contract.replace(b"\n", b"\r\n"))
        self.assertEqual(gate.reference_contract_overlay(self.project).replace(b"\r\n", b"\n"), overlay)

    def test_contract_anchor_cannot_be_missing_or_duplicated(self) -> None:
        path = self.project / gate.CONTRACT_PATH
        for changed in (self.contract.replace(gate.CONTRACT_BEFORE, b"missing", 1),
                        self.contract + gate.CONTRACT_BEFORE):
            path.write_bytes(changed)
            with mock.patch.object(gate, "CONTRACT_OLD_LF", gate.sha(changed)), \
                 self.assertRaisesRegex(ValueError, "missing or duplicated"):
                gate.reference_contract_overlay(self.project)

    def test_each_missing_or_duplicate_identity_anchor_fails(self) -> None:
        for path, edits in gate.REFERENCE_IDENTITY_EDITS.items():
            target = self.project / path
            original = self.originals[path]
            for before, _ in edits:
                for changed in (original.replace(before, b"missing", 1), original + before):
                    target.write_bytes(changed)
                    self.pins[path] = gate.sha(changed)
                    self.hashes[path] = (gate.sha(changed), self.hashes[path][1])
                    with self.subTest(path=path, changed=changed), \
                         self.assertRaisesRegex(ValueError, "missing or duplicated"):
                        gate.reference_identity_overlay(self.project)
            target.write_bytes(original)
            self.pins[path] = gate.sha(original)
            self.hashes[path] = (gate.sha(original), self.hashes[path][1])

    def test_changed_reference_and_wrong_derived_pin_fail(self) -> None:
        for path in gate.REFERENCE_IDENTITY_EDITS:
            target = self.project / path
            original = target.read_bytes()
            target.write_bytes(original + b"changed")
            with self.subTest(path=path), self.assertRaisesRegex(ValueError, "identity input changed"):
                gate.reference_identity_overlay(self.project)
            target.write_bytes(original)
        path = gate.AERO_PATH
        old_hashes = self.hashes[path]
        self.hashes[path] = (old_hashes[0], "0" * 64)
        with self.assertRaisesRegex(ValueError, "identity overlay differs"):
            gate.reference_identity_overlay(self.project)

    def test_overlays_and_remaining_reference_are_checked_after_capture(self) -> None:
        identity = gate.reference_identity_overlay(self.project)
        for path, contents in {**identity, **self.data_overlay}.items():
            (self.project / path).write_bytes(contents)
        gate.check_reference_inputs(self.project, self.fuel, self.avanti, None, identity, self.data_overlay)
        for path in self.originals:
            target = self.project / path
            saved = target.read_bytes()
            target.write_bytes(saved + b"changed")
            with self.subTest(path=path), self.assertRaises(ValueError):
                gate.check_reference_inputs(self.project, self.fuel, self.avanti, None, identity, self.data_overlay)
            target.write_bytes(saved)
        for overlay, name in ((identity, "identity"), (self.data_overlay, "aircraft")):
            path = next(iter(overlay))
            changed = dict(overlay)
            changed[path] += b"changed"
            (self.project / path).write_bytes(changed[path])
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "overlay identity"):
                gate.check_reference_inputs(self.project, self.fuel, self.avanti, None,
                                            changed if name == "identity" else identity,
                                            changed if name == "aircraft" else self.data_overlay)
            (self.project / path).write_bytes(overlay[path])


class RealHistoricalReferenceTests(unittest.TestCase):
    def test_historical_avanti_remains_admitted(self) -> None:
        result = subprocess.run(["git", "-C", str(gate.ROOT), "show",
                                 "fa9f387f6:app/data/aircraft/sebart_avanti_s_a200.json"],
                                capture_output=True, check=False)
        if result.returncode:
            self.skipTest("historical reference commit is not present in this checkout")
        avanti = result.stdout.replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
        self.assertEqual(gate.sha(avanti), gate.AVANTI_OLD)
        project = gate.ROOT / "app"
        fuel = (project / "data/fuels/openrc-fuel-registry.json").read_bytes()
        extra = (project / gate.EXTRA_PATH).read_bytes()
        stik = (project / gate.STIK_PATH).read_bytes()
        gate.check_input_bytes(fuel, avanti, extra, stik)

    def test_pinned_historical_sources_derive_every_supported_overlay(self) -> None:
        paths = set(gate.REFERENCE_LAW_DECLARATIONS) | set(gate.REFERENCE_IDENTITY_EDITS) | {gate.CONTRACT_PATH, gate.MODULES_PATH}
        sources = {}
        history = subprocess.run(["git", "-C", str(gate.ROOT), "cat-file", "-e", "fa9f387f6^{commit}"],
                                 capture_output=True, check=False)
        if history.returncode:
            self.skipTest("historical reference commit is not present in this checkout")
        for path in paths:
            result = subprocess.run(["git", "-C", str(gate.ROOT), "show", "fa9f387f6:app/" + path],
                                    capture_output=True, check=False)
            self.assertEqual(result.returncode, 0, path)
            sources[path] = result.stdout.replace(b"\r\n", b"\n")
        pins = gate.pin_paths()
        with tempfile.TemporaryDirectory() as directory:
            project = Path(directory)
            for path, data in sources.items():
                # Reproduce the historical checkout's pinned line endings.
                if path in pins and gate.sha(data) != pins[path]:
                    data = data.replace(b"\n", b"\r\n")
                    self.assertEqual(gate.sha(data), pins[path], path)
                target = project / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(data)
            law = gate.reference_law_overlay(project)
            identity = gate.reference_identity_overlay(project)
            contract = gate.reference_contract_overlay(project)
            self.assertEqual(gate.sha(law[gate.TRACE_PATH]), gate.TRACE_LAW_OVERLAY)
            self.assertEqual(gate.sha(law[gate.GLOW_FLIGHT_PATH].replace(b"\r\n", b"\n")),
                             gate.GLOW_FLIGHT_LAW_OVERLAY_LF)
            self.assertEqual(gate.sha(identity[gate.AIRCRAFT_DATA_PATH].replace(b"\r\n", b"\n")),
                             gate.REFERENCE_IDENTITY_HASHES[gate.AIRCRAFT_DATA_PATH][1])
            self.assertEqual(gate.sha(identity[gate.SESSION_PATH]), gate.SESSION_IDENTITY_OVERLAY)
            self.assertEqual(gate.sha(contract.replace(b"\r\n", b"\n")), gate.CONTRACT_OVERLAY_LF)
            modules = gate.reference_modules_overlay(project)
            self.assertEqual(gate.sha(modules.replace(b"\r\n", b"\n")), gate.MODULES_OVERLAY_LF)
            # FWU-22/23: only the glow propeller fields and two conditional laws are registered; all else is unchanged.
            old_registry = json.loads(sources[gate.MODULES_PATH])
            new_registry = json.loads(modules)
            self.assertEqual(new_registry["propulsion"]["glow_prop"]["sections"]["propeller"],
                             [key for key in old_registry["propulsion"]["glow_prop"]["sections"]["propeller"]
                              for key in ([key, "hover_h_force"] if key == "normal_force" else [key])])
            added = [rule for rule in new_registry["conditional_laws"] if rule not in old_registry["conditional_laws"]]
            self.assertEqual([rule["law"] for rule in added], ["propeller.hub_h_force.v1", "propeller.slipstream.hover_wing.v1"])
            for key in ("propulsion", "conditional_laws"):
                old_registry.pop(key)
                new_registry.pop(key)
            self.assertEqual(old_registry, new_registry)

    def test_p51_fwu_blocks_are_the_only_change_from_the_pinned_reference(self) -> None:
        p51 = (gate.ROOT / "app" / gate.P51_PATH).read_bytes()
        gate.check_p51_bytes(p51)
        previous = p51
        for current_block, prior_block in gate.P51_FWU_EDITS:
            previous = gate.replace_once(previous, current_block, prior_block, "test")
        # The prior is the historical reference's own pinned P-51.
        self.assertEqual(gate.sha(previous), gate.P51_PRIOR)
        self.assertEqual(gate.pin_paths()[gate.P51_PATH], gate.P51_PRIOR)
        for current_block, _ in gate.P51_FWU_EDITS:
            for altered in (p51.replace(current_block, b"", 1), p51 + current_block,
                            p51.replace(current_block, current_block.replace(b'"value":', b'"VALUE":', 1), 1)):
                with self.subTest(block=current_block[:40], length=len(altered)), \
                     mock.patch.object(gate, "P51_CURRENT", gate.sha(altered)), self.assertRaises(ValueError):
                    gate.check_p51_bytes(altered)
        altered = p51.replace(b'"format":', b'"FORMAT":', 1)
        with mock.patch.object(gate, "P51_CURRENT", gate.sha(altered)), \
             self.assertRaisesRegex(ValueError, "evolution differs"):
            gate.check_p51_bytes(altered)
        with self.assertRaisesRegex(ValueError, "not the pinned identity"):
            gate.check_p51_bytes(previous)

    def test_extra_fwu_blocks_are_the_only_change_from_the_prior_pin(self) -> None:
        project = gate.ROOT / "app"
        fuel = (project / "data/fuels/openrc-fuel-registry.json").read_bytes()
        avanti = (project / "data/aircraft/sebart_avanti_s_a200.json").read_bytes()
        extra = (project / gate.EXTRA_PATH).read_bytes()
        stik = (project / gate.STIK_PATH).read_bytes()
        gate.check_input_bytes(fuel, avanti, extra, stik)
        previous = extra
        for current_block, prior_block in gate.EXTRA_FWU_EDITS:
            previous = gate.replace_once(previous, current_block, prior_block, "test")
        self.assertEqual(gate.sha(previous), gate.EXTRA_FWU_PRIOR)
        # The prior FWU state is no longer admitted on its own.
        with self.assertRaisesRegex(ValueError, "not the pinned identity"):
            gate.check_input_bytes(fuel, avanti, previous, stik)
        for current_block, _ in gate.EXTRA_FWU_EDITS:
            for altered in (extra.replace(current_block, b"", 1), extra + current_block,
                            extra.replace(current_block, current_block.replace(b'"value":', b'"VALUE":', 1), 1)):
                with self.subTest(block=current_block[:40], length=len(altered)), \
                     mock.patch.object(gate, "EXTRA_CURRENT", gate.sha(altered)), self.assertRaises(ValueError):
                    gate.check_input_bytes(fuel, avanti, altered, stik)

    def test_stik_fwu_blocks_are_the_only_change_from_the_prior_pin(self) -> None:
        project = gate.ROOT / "app"
        fuel = (project / "data/fuels/openrc-fuel-registry.json").read_bytes()
        avanti = (project / "data/aircraft/sebart_avanti_s_a200.json").read_bytes()
        extra = (project / gate.EXTRA_PATH).read_bytes()
        stik = (project / gate.STIK_PATH).read_bytes()
        gate.check_input_bytes(fuel, avanti, extra, stik)
        previous = stik
        for current_block, prior_block in gate.STIK_FWU_EDITS:
            previous = gate.replace_once(previous, current_block, prior_block, "test")
            json.loads(previous.decode("utf-8"))  # every intermediate stays a valid aircraft document
        self.assertEqual(gate.sha(previous), gate.STIK_PRIOR)
        # The pre-promotion Stik is no longer admitted on its own.
        with self.assertRaisesRegex(ValueError, "not the pinned identity"):
            gate.check_input_bytes(fuel, avanti, extra, previous)
        for current_block, _ in gate.STIK_FWU_EDITS:
            for altered in (stik.replace(current_block, b"", 1), stik + current_block,
                            stik.replace(current_block, current_block.replace(b'"value":', b'"VALUE":', 1), 1)):
                with self.subTest(block=current_block[:40], length=len(altered)), \
                     mock.patch.object(gate, "STIK_CURRENT", gate.sha(altered)), self.assertRaises(ValueError):
                    gate.check_input_bytes(fuel, avanti, extra, altered)
        altered = stik.replace(b'"format":', b'"FORMAT":', 1)
        self.assertNotEqual(stik, altered)
        with mock.patch.object(gate, "STIK_CURRENT", gate.sha(altered)), \
             self.assertRaisesRegex(ValueError, "evolution differs"):
            gate.check_input_bytes(fuel, avanti, extra, altered)

    def test_trace_declarations_are_the_historical_laws_for_the_gate_aircraft(self) -> None:
        history = subprocess.run(["git", "-C", str(gate.ROOT), "show", "fa9f387f6:app/" + gate.SESSION_PATH],
                                 capture_output=True, check=False)
        old_decoder = subprocess.run(["git", "-C", str(gate.ROOT), "show", "fa9f387f6:app/" + gate.AIRCRAFT_DATA_PATH],
                                     capture_output=True, check=False)
        if history.returncode or old_decoder.returncode:
            self.skipTest("historical reference commit is not present in this checkout")
        # The old owner can produce none of the keys the new declarations test, so they declare its own laws.
        for key in (b"elevator_camber", b"hover_h_force", b"wing_stations"):
            self.assertNotIn(key, old_decoder.stdout)
        # All four gate aircraft (the Stik since FWU-39/33 round 2) author the FWU-33 camber fraction; only the Extra
        # authors the hub H-force and the wing stations (FWU-22/23). The backported decoders admit them, so both sides
        # declare split camber, "hub-h-force-v1" and "wing-hover-and-tail-v1" where the laws coincide.
        for path in ("data/aircraft/sebart_avanti_s_a200.json", gate.EXTRA_PATH, gate.STIK_PATH, gate.P51_PATH):
            data = (gate.ROOT / "app" / path).read_bytes()
            self.assertEqual(data.count(b'"elevator_camber_fraction"'), 1, path)
            self.assertEqual(data.count(b'"hover_h_force"'), int(path == gate.EXTRA_PATH), path)
            self.assertEqual(data.count(b'"wing_stations"'), int(path == gate.EXTRA_PATH), path)
            # FWU-44a: so the reference may declare "none" for the stopped-propeller law.
            self.assertNotIn(b'"stopped_drag"', data, path)
        decoder = old_decoder.stdout.replace(b"\r\n", b"\n")
        for before, after in gate.REFERENCE_IDENTITY_EDITS[gate.AIRCRAFT_DATA_PATH]:
            decoder = gate.replace_once(decoder, before, after, "test")
        self.assertEqual(decoder.count(b"horizontal.elevator_camber_gain = "), 1)
        self.assertEqual(decoder.count(b"out.hover_h_force = "), 1)
        self.assertEqual(decoder.count(b"out.wing_stations = "), 1)
        # The declarations land in the candidate's metadata order.
        patched = history.stdout.replace(b"\r\n", b"\n")
        for before, after in gate.REFERENCE_IDENTITY_EDITS[gate.SESSION_PATH]:
            patched = gate.replace_once(patched, before, after, "test")
        candidate = (gate.ROOT / "app" / gate.SESSION_PATH).read_bytes().replace(b"\r\n", b"\n")
        for source, propeller in ((patched, gate.PROPELLER_REFERENCE_DECLARATIONS), (candidate, gate.PROPELLER_DECLARATIONS)):
            markers = (gate.TRACE_AERO_MODEL + gate.ELEVATOR_MODEL_DECLARATION, b"\t\twing_polar_model = ",
                       gate.TRACE_PROPULSION_MODEL + propeller, gate.PROPWASH_DECLARATION)
            positions = [source.index(marker) for marker in markers]
            self.assertEqual(positions, sorted(positions))

    def test_trace_header_encoding_backports_only_the_candidate_writer(self) -> None:
        history = subprocess.run(["git", "-C", str(gate.ROOT), "show", "fa9f387f6:app/" + gate.TRACE_PATH],
                                 capture_output=True, check=False)
        if history.returncode:
            self.skipTest("historical reference commit is not present in this checkout")
        old = history.stdout.replace(b"\r\n", b"\n")
        # The flag the new condition reads already exists in the pinned owner.
        self.assertIn(b"var _liquid_trace: bool = false\n", old)
        candidate = (gate.ROOT / "app" / gate.TRACE_PATH).read_bytes().replace(b"\r\n", b"\n")
        before, after = gate.TRACE_HEADER_ENCODING
        self.assertEqual(old.count(before), 1)
        self.assertEqual(candidate.count(after), 1)
        # Both sit inside the same header loop, directly before the line write.
        for source, block in ((old, before), (candidate, after)):
            self.assertIn(b"\tfor key in written_meta:\n" + block + b'\t\tlines.append("# %s: %s" % [key, encoded])\n',
                          source)

    def test_fwu38_step2_backport_is_the_candidate_loader_law_exactly(self) -> None:
        history = subprocess.run(["git", "-C", str(gate.ROOT), "show", "fa9f387f6:app/" + gate.AIRCRAFT_DATA_PATH],
                                 capture_output=True, check=False)
        if history.returncode:
            self.skipTest("historical reference commit is not present in this checkout")
        old = history.stdout.replace(b"\r\n", b"\n")
        candidate = (gate.ROOT / "app" / gate.AIRCRAFT_DATA_PATH).read_bytes().replace(b"\r\n", b"\n")
        self.assertIn(b"envelope.induced_map = blended\n", candidate)
        for before, after in gate.FWU38_STEP2_EDITS:
            # Each historical anchor and each candidate block occurs exactly once: if the candidate's step-2 law or the
            # pinned historical loader text changes, the overlay stops applying and the gate fails before capture.
            self.assertEqual(old.count(before), 1)
            self.assertEqual(candidate.count(after), 1)
            self.assertIn(after, gate.CANDIDATE_IDENTITY_MARKERS[gate.AIRCRAFT_DATA_PATH])
        self.assertIn(b"envelope.induced_map = e_map\n", old)
        for mutation in (b"\tvar blended := antisymmetric_blend(", b"static func converged_roll_damping("):
            changed = candidate.replace(mutation, mutation.replace(b"(", b" (", 1), 1)
            self.assertNotEqual(changed, candidate)
            self.assertTrue(any(changed.count(after) != 1 for _, after in gate.FWU38_STEP2_EDITS))
        # The backport leaves the historical loader otherwise intact: reverting the blocks restores it.
        patched = old
        for before, after in gate.FWU38_STEP2_EDITS:
            patched = gate.replace_once(patched, before, after, "test")
        self.assertIn(b"envelope.induced_map = blended\n", patched)
        for before, after in reversed(gate.FWU38_STEP2_EDITS):
            patched = gate.replace_once(patched, after, before, "test")
        self.assertEqual(patched, old)

    def test_backported_decoders_and_contract_admit_exactly_the_candidate_fields(self) -> None:
        history = subprocess.run(["git", "-C", str(gate.ROOT), "show", "fa9f387f6:app/" + gate.AIRCRAFT_DATA_PATH],
                                 capture_output=True, check=False)
        old_contract = subprocess.run(["git", "-C", str(gate.ROOT), "show", "fa9f387f6:app/" + gate.CONTRACT_PATH],
                                      capture_output=True, check=False)
        if history.returncode or old_contract.returncode:
            self.skipTest("historical reference commit is not present in this checkout")
        # The decoders land in the candidate's order (insertion order is part of the normalized model) and are
        # the candidate's exact bytes; nothing else in the historical decoder changes.
        old = history.stdout.replace(b"\r\n", b"\n")
        patched = old
        for before, after in gate.REFERENCE_IDENTITY_EDITS[gate.AIRCRAFT_DATA_PATH]:
            patched = gate.replace_once(patched, before, after, "test")
        candidate = (gate.ROOT / "app" / gate.AIRCRAFT_DATA_PATH).read_bytes().replace(b"\r\n", b"\n")
        orders = ((b"out.wing_cm_ac = float(cm_ac)", gate.EXTRA_DECODER, b"out.body_crossflow_area = float(body_cda)",
                   gate.CROSSFLOW_DECODER, gate.DECODER_TAIL),
                  # FWU-33: decoded just before the downwash gradient; its gain derived right after elevator_tau.
                  (gate.DECODER_TAIL, gate.HORIZONTAL_RAW_LINE + gate.ELEVATOR_CAMBER_DECODER,
                   b'\tif horizontal_raw.get("downwash_gradient") != null:\n'),
                  (gate.ELEVATOR_TAU_LINE + gate.ELEVATOR_CAMBER_GAIN, b"\t\thorizontal.downwash_per_cl = per_cl\n"))
        for markers in orders:
            for source in (patched, candidate):
                positions = [source.index(marker) for marker in markers]
                self.assertEqual(positions, sorted(positions))
        removed = patched
        for before, after in reversed(gate.FWU22_23_DECODER_EDITS):
            removed = gate.replace_once(removed, after, before, "test")
        for before, after in reversed(gate.FWU38_STEP2_EDITS):
            removed = gate.replace_once(removed, after, before, "test")
        for block in (gate.EXTRA_DECODER, gate.CROSSFLOW_DECODER, gate.ELEVATOR_CAMBER_DECODER, gate.ELEVATOR_CAMBER_GAIN):
            removed = gate.replace_once(removed, block, b"", "test")
        self.assertEqual(removed, old)
        # Only the conventional-surfaces rule gains the two keys and the horizontal rule the camber fraction; the
        # tailless rule and every other rule are untouched.
        rules = {}
        overlaid = old_contract.stdout.replace(b"\r\n", b"\n").replace(gate.CONTRACT_BEFORE, gate.CONTRACT_AFTER, 1)
        for before, after in gate.CONTRACT_FWU22_23_EDITS:
            overlaid = gate.replace_once(overlaid, before, after, "test")
        for name, data in (("old", old_contract.stdout), ("overlay", overlaid)):
            rules[name] = json.loads(data)["object_rules"]
        surfaces = {name: [rule for rule in value if rule["path"] == "/aero/surfaces"] for name, value in rules.items()}
        self.assertEqual(surfaces["old"][0], surfaces["overlay"][0])
        self.assertNotIn("when", surfaces["overlay"][1])
        self.assertEqual(surfaces["overlay"][1]["allowed"],
                         surfaces["old"][1]["allowed"] + ["wing_separated_force_offset", "body_crossflow_position"])
        horizontal = {name: [rule for rule in value if rule["path"] == "/aero/surfaces/horizontal"]
                      for name, value in rules.items()}
        self.assertEqual(len(horizontal["old"]), 1)
        self.assertEqual(horizontal["overlay"][0]["allowed"], horizontal["old"][0]["allowed"] + ["elevator_camber_fraction"])
        self.assertEqual(horizontal["overlay"][0]["required"], horizontal["old"][0]["required"])
        # FWU-22/23: the glow propeller rule gains the hub H-force, the slipstream rule the wing stations.
        glow = {name: [rule for rule in value if rule["path"] == "/propulsion/propeller"
                       and rule.get("when", {}).get("equals") == "glow_prop"] for name, value in rules.items()}
        old_allowed = glow["old"][0]["allowed"]
        position = old_allowed.index("normal_force") + 1
        self.assertEqual(glow["overlay"][0]["allowed"], old_allowed[:position] + ["hover_h_force"] + old_allowed[position:])
        wake = {name: [rule for rule in value if rule["path"] == "/propulsion/propeller/slipstream"] for name, value in rules.items()}
        self.assertEqual(wake["overlay"][0]["allowed"], wake["old"][0]["allowed"] + ["wing_stations"])
        touched = {"/aero/surfaces", "/aero/surfaces/horizontal", "/propulsion/propeller/slipstream"}
        untouched = lambda value: [rule for rule in value if rule["path"] not in touched
                                   and not (rule["path"] == "/propulsion/propeller" and rule.get("when", {}).get("equals") == "glow_prop")]
        self.assertEqual(untouched(rules["old"]), untouched(rules["overlay"]))


if __name__ == "__main__":
    unittest.main()
