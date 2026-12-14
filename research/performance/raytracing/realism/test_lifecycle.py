import unittest

from lifecycle import transitions


class Lifecycle(unittest.TestCase):
    def setUp(self):
        self.receipt = dict(engine_exit=0, stop_reason="completed", engine_sha256="build", gpu="gpu",
                            driver="test", started_utc="start")
        self.rt = dict(ok=True, issues=[], requested=21, engine_sha256="build",
                       flights=[dict(backend=dict(backend="native"), pending=0, owns=True, active=True, rotated=True,
                                     flags=3389128, rays=[4, 3, 1], lit=10, ready_to_draw_usec=3,
                                     ready_to_settled_usec=7, memory=dict(video=200)) for _ in range(21)],
                       home=[dict(released=True, active=False, enabled=False, instances=0, table_bytes=0, pending=0,
                                  memory=dict(video=50, static=80, orphans=0)) for _ in range(22)])
        self.report = dict(shutdown=dict(rt_lifecycle=self.rt, audio_released=True, preparation_drained=True,
                                         settings_removed=True, remaining_playbacks=0), complete=True, adapter="gpu",
                           viewport_size=[1920, 1080], aircraft_id="jensen-das-ugly-stik-60",
                           input_mode="keyboard", start_choice="airborne",
                           cycles=[dict(cycle=i+1, fly_ready_usec=i or 100, return_first_draw_usec=15,
                                        fly_first_draw_usec=200, tick_at_first_draw=1) for i in range(21)])

    def test_first_and_warm_post_draw(self):
        out = transitions(self.report, self.receipt)
        self.assertEqual(out["first"]["post_draw_us"], 103)
        self.assertEqual(len(out["warm"]), 20)
        self.assertEqual(out["warm_p95"]["post_draw_us"], 22)

    def test_incomplete_or_stale(self):
        for obj, key, value in [
            (self.report["shutdown"], "audio_released", False), (self.report["shutdown"], "remaining_playbacks", 1),
            (self.report["shutdown"], "settings_removed", False), (self.report["shutdown"], "preparation_drained", False),
            (self.rt, "ok", False), (self.rt, "issues", ["leak"]), (self.receipt, "engine_exit", 2),
            (self.rt, "requested", 20), (self.rt, "home", self.rt["home"][:-1]),
            (self.rt["home"][-1], "released", False), (self.rt["home"][1], "instances", 1),
            (self.rt["home"][0], "table_bytes", 1), (self.rt["home"][8], "pending", 1),
            (self.rt["flights"][5], "backend", dict(backend="reference")),
            (self.rt["flights"][20], "owns", False), (self.rt["flights"][10], "ready_to_draw_usec", 12),
        ]:
            with self.subTest(key=key):
                original = obj[key]
                obj[key] = value
                with self.assertRaises(ValueError):
                    transitions(self.report, self.receipt)
                obj[key] = original
