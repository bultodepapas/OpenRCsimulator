"""Synthetic recorder controls. No rendering or visual claims."""
from copy import deepcopy
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import club_compare as club
import club_shadow_review as shadows


def fixture(approach=False):
    reports = []
    end = 3360 if approach else 480
    for i, (arm, (mode, seam, rays)) in enumerate(club.ARMS.items()):
        report = dict(arm=arm, engine_sha256=str(i // 2), device="GPU", backend={"identity": {"backend": "native"}},
                      arguments=["--rt=settings", "--view=pilot", "--aircraft=jensen-das-ugly-stik-60", f"--out={i}"],
                      field="club_field", start="airborne", approach=approach, lighting={"mode": "astronomical", "local_seconds": 43200},
                      sky={}, sun="sun", exposure=1, cut="", sequence=not approach, rate=240, step_ticks=4,
                      frames=end // 4 + 1, matched=end + 1 if i else 0, tape_sha256="source", source_sha256="source" if i else "",
                      renderer="forward_plus", driver="vulkan", viewport=[1920, 1080], scale_3d=1, msaa4=True, seed="VQ-RTL",
                      field_budget="", hit_data_requested=False, quad_azimuth_requested=False, full=arm == "full",
                      admission=dict(route="settings", requested=dict(ray_tracing=mode, ray_tracing_quality="high"),
                                     self_test=dict(passed=bool(seam)), effective_mode=mode, effective_quality="high",
                                     reason="" if seam else "off_requested"),
                      coverage={"gear": "composite_candidate" if arm == "aircraft" else seam or "raster"},
                      casters=dict(whole_field=dict(live=True), admitted_nodes=1), traced_field_caster="Shelter/Roof",
                      samples=[], draws=[])
        for tick in range(0, end + 1, 4):
            frame = dict(tick=tick, view="pilot", fov=40, state=str(tick), rays=rays)
            report["draws"].append(dict(frame, clock=tick / 240, camera="eye", model="pose", support=tick >= 2748,
                                        active=bool(seam), owns_aircraft=bool(seam), engine_owner=arm == "full",
                                        cue=not seam, seam=seam, count=tick // 4 + 1 if seam else 0,
                                        traced_instances=int(arm == "full")))
            if not approach or tick % 120 == 0 or tick in (2744, 2748):
                report["samples"].append(dict(frame, transform="eye", flags=0))
        reports.append(report)
    return reports


class ClubComparison(unittest.TestCase):
    def test_blind_review_holds_back_repeated_controls(self):
        def encode(arm, samples, output):
            output.write_text(arm)

        with tempfile.TemporaryDirectory() as temp, patch.object(club, "clip", side_effect=encode) as clip:
            root = Path(temp) / "blind"
            club.blind_clips(root, list(club.ARMS), fixture())
            self.assertEqual(clip.call_count, 4)
            key = json.loads((root / "key.json").read_text())
            review = {p.name: p.read_text() for p in (root / "review").iterdir()}
            controls = {p.name: p.read_text() for p in (root / "controls").iterdir()}
            self.assertEqual(set(review), {"1A.mkv", "1B.mkv", "2A.mkv", "2B.mkv"})
            self.assertEqual(set(review.values()), set(club.ARMS))
            self.assertEqual(set(controls), {"3A.mkv", "3B.mkv"})
            self.assertEqual(set(controls.values()), {"official_off", "patched_off"})
            self.assertEqual(key, {**review, **controls})

    def test_matched(self):
        club.validate(fixture())
        club.validate(fixture(approach=True))

    def lighting_trials(self, bank=False):
        off, full = fixture(approach=not bank)[2:]
        trials = []
        for label in club.LIGHT_TRIALS:
            enabled = not label.endswith("_off")
            r = deepcopy(full if enabled else off)
            r["light_trial"] = label
            r["directional_fill"] = label.startswith("directional_")
            r["sky_reflections"] = True
            r["admission"]["profile"] = club.PROFILE if enabled else {}
            r["arguments"].append("--weather=calm")
            if bank:
                r["lighting"]["local_seconds"] = 28800
                r.update(field="green_paradise", sequence=False, receiver_only=True, traced_field_caster="")
                r["casters"]["admitted_nodes"] = 0
                r["arguments"].remove("--view=pilot")
                r["arguments"] += ["--time-of-day=08:00", "--view=closeup", "--alt=4", "--landscape=green_paradise"]
            else:
                r["arguments"].append("--time-of-day=12:00")
            if not trials:
                r.update(matched=0, source_sha256="")
            r["samples"] = []
            for d in r["draws"]:
                d["terms"] = dict(enabled=enabled, active=enabled, engine_scene=enabled,
                                  engine_shadow_ownership=enabled, debug_flags=0, pending_builds=0,
                                  frame_index=0, **(club.FULL if enabled else club.OFF))
                d["terms"].update(light_count=0, lights_matched=0, tlas_instances=int(enabled))
                if label.endswith("_half"):
                    d["terms"]["ambient_strength"] = 0.5
                if bank:
                    d["bank_deg"] = 24
                    d["view"] = "closeup" if d["tick"] < 128 else "orbit"
                elif 2100 <= d["tick"] < 2544:
                    d["view"] = "closeup"
                if d["tick"] in (club.BANK_TICKS if bank else club.LIGHT_TICKS):
                    r["samples"].append(dict(d, flags=0, transform=d["camera"]))
            trials.append(r)
        return trials

    def test_held_pilot_bank_is_separate_from_motion(self):
        reports = self.lighting_trials()[:2]
        for report in reports:
            report["arguments"].append("--physics-backend=gdscript_reference")
            report["backend"]["identity"]["backend"] = "gdscript_reference"
            report["pilot_bank"] = {}
            held = 0
            for draw in report["draws"]:
                if draw["tick"] in club.PILOT_BANK_TICKS:
                    held += 3
                if report["full"]:
                    draw["count"] += held
            report["samples"] = [dict(d, flags=0, transform=d["camera"]) for d in report["draws"]
                                 if d["tick"] in club.PILOT_ANCHORS]
        with self.assertRaisesRegex(ValueError, "engine shadows"):
            club.validate(reports, pilot_bank=True)
        for report in reports:
            report["arguments"].append("--engine_shadows")
        club.validate(reports, pilot_bank=True)
        with self.assertRaises(ValueError):
            club.validate(reports, timing=True, pilot_bank=True)
        reports[1]["draws"][1920 // 4]["count"] -= 1
        with self.assertRaisesRegex(ValueError, "unexpected draw count"):
            club.validate(reports, pilot_bank=True)

    def test_eight_ambient_changes_only_the_runtime_count(self):
        for bank in (True, False):
            reports = self.lighting_trials(bank)[:3]
            trial = reports[2]
            trial["light_trial"] = "flat_ambient8"
            for draw in trial["draws"]:
                draw["terms"].update(ambient_strength=1, ambient_samples=8)
                draw["rays"] = [16, 8, 1]
            for sample in trial["samples"]:
                sample["rays"] = [16, 8, 1]
            club.validate(reports, ambient8=True)
            for obj, change in [(trial["draws"][1]["terms"], dict(ambient_strength=0.5)),
                                (trial["draws"][1]["terms"], dict(ambient_samples=4)),
                                (trial["samples"][0], dict(rays=[16, 4, 1])),
                                (trial["admission"], dict(profile=dict(club.PROFILE, ambient_samples=8)))]:
                with patch.dict(obj, change), self.assertRaises(ValueError):
                    club.validate(reports, ambient8=True)

    def test_native_motion_checks_independent_recordings_and_every_image(self):
        build = dict(exe=dict(sha256="1"), dll=dict(sha256="kernel"), build=dict(dirty=False), omitted=[])
        for bank in (True, False):
            reports = self.lighting_trials(bank)[:2]
            for r in reports:
                r.update(accepted_sha256="a" * 64, matched=0, source_sha256="")
                r["backend"]["identity"]["binary_sha256"] = "kernel"
                r["arguments"].append("--physics-backend=native")
                r["samples"] = [dict(d, flags=0, transform=d["camera"]) for d in r["draws"]
                                if bank or d["tick"] in club.LIGHT_TICKS or 1800 <= d["tick"] < 2040
                                or 2628 <= d["tick"] < 2868]
            club.validate(reports, native_motion=build)
            for change in [dict(accepted_sha256="b" * 64), dict(samples=reports[1]["samples"][1:]),
                           dict(matched=1), dict(engine_sha256="another")]:
                with patch.dict(reports[1], change), self.assertRaises(ValueError):
                    club.validate(reports, native_motion=build)

    def test_green_requires_low_sun_and_airborne_bank(self):
        trials = self.lighting_trials(bank=True)
        club.validate(trials, light=True)
        with patch.dict(trials[1], shadow_terms={}), self.assertRaisesRegex(ValueError, "held lighting"):
            club.validate(trials, light=True)
        for target, key, bad in ((trials[2]["draws"][39], "view", "closeup"),
                                 (trials[5]["draws"][40], "bank_deg", 0),
                                 (trials[1], "receiver_only", False), (trials[0], "sequence", True)):
            with self.subTest(key=key), patch.dict(target, {key: bad}), self.assertRaises(ValueError):
                club.validate(trials, light=True)
        trials[0]["arguments"].remove("--time-of-day=08:00")
        with self.assertRaisesRegex(ValueError, "Green bank"):
            club.validate(trials, light=True)

    def test_only_held_bank_may_insert_the_extra_draws(self):
        trials = self.lighting_trials(bank=True)
        moving = deepcopy(trials[1])
        for draw in trials[1]["draws"][40:]:
            draw["count"] += 32
        with self.assertRaisesRegex(ValueError, "draw count at tick 160"):
            club.validate(trials, light=True)
        trials[1]["shadow_terms"] = {}
        club.validate(trials, light=True, moving_high=moving)
        trials[1]["draws"][40]["count"] -= 1
        with self.assertRaisesRegex(ValueError, "draw count at tick 160"):
            club.validate(trials, light=True, moving_high=moving)

    def test_lighting_needs_each_control_and_every_draw(self):
        trials = self.lighting_trials()
        club.validate(trials, light=True)
        for target, key, bad in ((trials[2]["draws"][12]["terms"], "ambient_strength", 1),
                                 (trials[4]["draws"][210]["terms"], "tlas_instances", 2),
                                 (trials[5]["draws"][677]["terms"], "light_count", 1),
                                 (trials[3], "directional_fill", False), (trials[4], "engine_sha256", "other"),
                                 (trials[5]["draws"][609], "view", "pilot"), (trials[1], "sun", "changed")):
            with self.subTest(key=key), patch.dict(target, {key: bad}), self.assertRaises(ValueError):
                club.validate(trials, light=True)

    def test_shadow_review(self):
        reports = fixture(approach=True)
        for r in reports:
            r["shadow_review"] = True
            r["arguments"].extend(["--time-of-day=12:00", "--weather=calm"])
            r["coverage"].update(dict.fromkeys(club.ROTOR_RASTER, "raster"))
            r["samples"] = [dict(d, transform=d["camera"], flags=0) for d in r["draws"]
                            if any(d["tick"] in window for window in club.PILOT_WINDOWS)]
        full = reports[-1]
        reports[1]["admission"]["memory"] = dict(status="unknown", vram_mib=0, local_allocations_mib=0,
                                                  reserve_mib=32, required_mib=0)
        full["admission"]["memory"] = dict(status="within_budget", vram_mib=8192, local_allocations_mib=500,
                                            reserve_mib=256, required_mib=756)
        club.validate(reports)
        with self.assertRaisesRegex(ValueError, "dedicated noon"):
            club.validate(reports[2:], timing=True)
        full["samples"].pop(90)
        with self.assertRaisesRegex(ValueError, "incomplete flight"):
            club.validate(reports)
        for r, chase in zip(reports, fixture(approach=True)):
            r["samples"] = chase["samples"]
            r["arguments"][1] = "--view=chase"
            for frame in r["samples"] + r["draws"]:
                frame["view"] = "chase"
        aircraft = reports[1]["admission"]
        aircraft["requested"]["ray_tracing"] = "full"
        aircraft["notes"] = ["scene_queries_unavailable"]
        club.validate(reports)
        for obj, key, wrong, error in [(aircraft, "notes", [], "admission"),
                                       (aircraft["memory"], "required_mib", 32, "unknown memory"),
                                       (reports[1]["coverage"], club.ROTOR_RASTER[2], "excluded", "rotor"),
                                       (full["admission"]["memory"], "required_mib", 256, "allowance")]:
            with self.subTest(key=key), patch.dict(obj, {key: wrong}), self.assertRaisesRegex(ValueError, error):
                club.validate(reports)

    def test_held_lighting(self):
        full = fixture(approach=True)[-1]
        for sample in full["samples"]:
            sample["sha256"] = "same"
        rows = full["shadow_terms"] = {}
        for tick in (2400, 2744):
            high = dict(samples=16, ambient_samples=4, ambient_range=5, ambient_strength=1, specular_samples=1,
                        specular_range=2.5, specular_strength=1, specular_max_roughness=0.25, frame_index=0,
                        debug_flags=0, exposure=1, camera="eye", state=str(tick), fov=40, sha256="same",
                        tlas_instances=4, traced_instances=4, tan_angular_radius=0.005, shadow_opacity=1,
                        sun_dot=1, excluded_from_shadow_maps=4)
            rows[f"{tick}_high"] = high
            rows[f"{tick}_no_bounds"] = dict(high, debug_flags=1)
            rows[f"{tick}_repeat"] = high.copy()
        high = rows["2400_high"]
        rows["2400_no_ambient"] = dict(high, ambient_samples=0)
        rows["2400_no_gloss"] = dict(high, specular_samples=0)
        rows["2400_sun_only"] = dict(high, ambient_samples=0, specular_samples=0)
        rows["2400_half_ambient"] = dict(high, ambient_strength=0.5)
        rows["2400_raster_sun"] = dict(high, specular_samples=0, sun_dot=0, excluded_from_shadow_maps=0)
        shadows.validate_terms(full)
        bank = dict(full, shadow_terms={"160_" + k[5:]: dict(v, state="160") for k, v in rows.items()
                                        if k.startswith("2400_")}, samples=[dict(tick=160, sha256="same")])
        bank["draws"][40].update(terms={"tlas_instances": 4}, traced_instances=4)
        shadows.validate_terms(bank, bank=True)
        with patch.dict(bank["draws"][40]["terms"], tlas_instances=5), self.assertRaisesRegex(ValueError, "160_high"):
            shadows.validate_terms(bank, bank=True)
        with patch.dict(bank["draws"][40], traced_instances=3), self.assertRaisesRegex(ValueError, "160_high"):
            shadows.validate_terms(bank, bank=True)
        with patch.dict(bank["shadow_terms"]["160_high"], sha256="drift"), self.assertRaisesRegex(ValueError, "160_high"):
            shadows.validate_terms(bank, bank=True)
        for label, key, wrong in [("2400_raster_sun", "excluded_from_shadow_maps", 1),
                                  ("2400_half_ambient", "ambient_strength", 1), ("2400_no_gloss", "camera", "other"),
                                  ("2744_no_bounds", "debug_flags", 0), ("2744_repeat", "sha256", "drift")]:
            with self.subTest(label=label), patch.dict(rows[label], {key: wrong}), self.assertRaisesRegex(ValueError, label):
                shadows.validate_terms(full)

    def test_green_bank_uses_separate_red_and_white_patches(self):
        from PIL import Image
        wing = Image.new("RGB", (1920, 1080))
        wing.paste((95, 36, 42), (947, 593, 969, 620))
        wing.paste((100, 100, 100), (1040, 172, 1065, 188))
        wing.paste((110, 110, 110), (1065, 172, 1090, 188))
        self.assertEqual(shadows.bank_patches(wing), dict(underside_rgb=(95, 36, 42), white_stddev=5))

    def test_shadow_repeat_requires_exact_measurement(self):
        from PIL import Image
        high = Image.new("RGB", (1920, 1080))
        restored = high.copy()
        restored.putpixel((15, 30), (1, 0, 0))
        self.assertEqual(shadows.check_baseline(high, restored, 2400), 1)
        for point, amount in [((875, 738), 1), ((875, 708), 1), ((15, 30), 2)]:
            changed = high.copy()
            changed.putpixel(point, (0, amount, 0))
            with self.assertRaisesRegex(ValueError, "baseline"):
                shadows.check_baseline(high, changed, 2400)

    def test_bad_draw_between_saved_images(self):
        for arm, key, value in [(1, "camera", "wrong"), (3, "active", False), (1, "count", 1),
                                (3, "cue", True), (2, "count", 1), (3, "engine_owner", False), (1, "support", True)]:
            with self.subTest(arm=arm, key=key):
                reports = fixture(approach=True)
                reports[arm]["draws"][1][key] = value
                with self.assertRaisesRegex(ValueError, "tick 4"):
                    club.validate(reports)

    def test_wrong_controls(self):
        for key, value in [("source_sha256", "other"), ("exposure", 2), ("engine_sha256", "other"), ("matched", 480)]:
            with self.subTest(key=key):
                reports = fixture()
                reports[3][key] = value
                with self.assertRaises(ValueError):
                    club.validate(reports)

    def test_swapped_image(self):
        reports = fixture()
        reports[2]["samples"][1]["transform"] = "other"
        with self.assertRaisesRegex(ValueError, "image metadata"):
            club.validate(reports)

    def test_aircraft_alone_cannot_confirm_full(self):
        reports = fixture()
        reports[3].pop("traced_field_caster")
        with self.assertRaisesRegex(ValueError, "Missing Full field"):
            club.validate(reports)
        reports[3].update(receiver_only=True)
        reports[3]["casters"]["admitted_nodes"] = 0
        with self.assertRaisesRegex(ValueError, "Missing Full field"):
            club.validate(reports)
        for report in reports:
            report["field"] = "green_paradise"
        club.validate(reports)
        reports[3]["casters"]["error"] = "failed build"
        with self.assertRaisesRegex(ValueError, "Missing Full field"):
            club.validate(reports)


if __name__ == "__main__":
    unittest.main()
