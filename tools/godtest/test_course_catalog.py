"""Portable admission tests for experimental course presets."""
import copy
import json
import unittest

import course_catalog as courses
import catalog


def resolved(partial):
    return {"landscape": "club_field", "entry": "continuous", "weather": "calm",
            "time": "day", "sky": "clear", **copy.deepcopy(partial)}


class CourseCatalogTests(unittest.TestCase):
    def test_twenty_distinct_supported_profiles(self):
        cases = courses.newcases()
        self.assertEqual(len(cases), 20)
        self.assertEqual(len({json.dumps(item, sort_keys=True) for item in cases.values()}), 20)
        self.assertEqual(sum(item['course']['kind'] == 'runway_takeoff' for item in cases.values()), 4)
        self.assertEqual(sum(item['course']['kind'] == 'drone_race' for item in cases.values()), 4)
        self.assertEqual(sum(item['course']['kind'] == 'car_track' for item in cases.values()), 12)
        for name, partial in cases.items():
            with self.subTest(name=name):
                courses.validate(resolved(partial))
                self.assertEqual(catalog.scenario(name)['course'], partial['course'])
        self.assertEqual({item['weather'] for item in cases.values() if item['course']['kind'] == 'runway_takeoff'},
                         {'calm', 'steady', 'crosswind', 'gusty'})
        self.assertEqual({(item['course']['pace'], item['course']['target_speed_mps'])
                          for item in cases.values() if item['course']['kind'] == 'car_track'},
                         {('slow', 2.3), ('fast', 4.55)})

    def test_invalid_or_ambiguous_course_requests_refuse(self):
        originals = courses.newcases()
        for name, mutation in [
            ('runway-takeoff-calm', lambda m: m['course'].update(max_lateral_m=999)),
            ('runway-takeoff-calm', lambda m: m.update(aircraft=courses.DRONE)),
            ('drone-oval-lap', lambda m: m['course'].update(laps=3)),
            ('drone-oval-lap', lambda m: m['course'].update(course_id='missing')),
            ('drone-oval-lap', lambda m: m['course'].update(extra=True)),
            ('bisonte-fast-tabletop', lambda m: m['course'].update(min_airborne_ticks=0)),
            ('bisonte-fast-tabletop', lambda m: m['course'].update(target_speed_mps=float('nan'))),
            ('bisonte-fast-tabletop', lambda m: m.update(start='runway')),
            ('bisonte-fast-tabletop', lambda m: m['phases'].append('car_course')),
            ('bisonte-fast-tabletop', lambda m: m.update(entry='isolated')),
            ('drone-oval-lap', lambda m: m.update(require_native=True)),
            ('drone-oval-lap', lambda m: m.update(dynamic_resolution_fps=0)),
            ('bisonte-fast-tabletop', lambda m: m.update(camera='flyby')),
            ('drone-oval-lap', lambda m: m.update(phases=['drone_course'])),
        ]:
            with self.subTest(case=name):
                manifest = resolved(originals[name])
                mutation(manifest)
                with self.assertRaises((ValueError, TypeError)):
                    courses.validate(manifest)

    def test_legacy_without_course_is_unchanged(self):
        self.assertIsNone(courses.validate({}))


if __name__ == '__main__':
    unittest.main()
