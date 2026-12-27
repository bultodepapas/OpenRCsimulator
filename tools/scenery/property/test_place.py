"""SC-26: the committed club property is what place.py makes, and its rules catch a bad layout."""
import copy
import importlib.util
import json
import pathlib
import unittest
import unittest.mock

HERE = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("property_place", HERE / "place.py")
place = importlib.util.module_from_spec(spec)
spec.loader.exec_module(place)


class PropertyPlaceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = place.build()

    def test_committed_file_matches_and_passes_every_rule(self):
        self.assertEqual(place.dumps(self.data), place.OUT.read_text(encoding="utf-8"))
        self.assertEqual(place.check(self.data), [])

    def broken(self, change):
        data = copy.deepcopy(self.data)
        # One item is enough to see the rule work.
        for key in ("hedges", "outer_hedges", "fences", "trees", "shrubs", "bales", "poles", "parcels"):
            data[key] = data[key][:1]
        change(data)
        return " ".join(place.check(data))

    def test_rules_refuse_a_bad_layout(self):
        def tree(north, east, height):
            return lambda data: data["trees"][0].update(north_m=north, east_m=east, height_m=height)
        self.assertIn("limit", self.broken(tree(15.0, 90.0, 12.0)))
        self.assertIn("lake", self.broken(tree(110.0, 125.0, 1.0)))
        self.assertIn("lane", self.broken(tree(*self.data["lane"][60][:2], 6.0)))
        self.assertIn("car circuit", self.broken(tree(40.0, 0.0, 1.0)))
        self.assertIn("repeated id", self.broken(lambda data: data["hedges"].append(data["hedges"][0])))

    def test_the_club_mows_the_ground_that_it_uses(self):
        with unittest.mock.patch.object(place, "MOWN", place.MOWN[:2]):
            self.assertIn("nobody mows", " ".join(place.check(self.data)))

    def test_the_meadow_edge_is_one_line_with_the_lane_and_the_lake_cut_out(self):
        edges = self.data["meadow"]["edge"]
        self.assertGreater(sum(place.length(e) for e in edges), 700)
        for p in (p for e in edges for p in e):
            self.assertLess(abs(place.mown_distance(p)), 0.4)
            self.assertGreater(place.nearest([q[:2] for q in self.data["lane"]], p)[0], 3.4)

    def test_trees_come_in_many_sizes(self):
        heights = [t["height_m"] for t in self.data["trees"]]
        self.assertGreater(sum(h < 6 for h in heights), 20)
        self.assertGreater(sum(6 <= h < 11 for h in heights), 40)
        self.assertGreater(sum(h >= 11 for h in heights), 40)
        self.assertGreaterEqual(len({t["asset"] for t in self.data["trees"]}), 6)

    def test_every_quantity_names_its_source(self):
        for name, item in json.loads(place.OUT.read_text(encoding="utf-8"))["quantities"].items():
            self.assertEqual(set(item), {"value", "unit", "kind", "source"}, name)


if __name__ == "__main__":
    unittest.main()
