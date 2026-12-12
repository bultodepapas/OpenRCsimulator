"""Regression checks for the ONE-0 source scanner. No simulation dependencies."""
import unittest
from unittest.mock import patch

import inventory


class InventoryTests(unittest.TestCase):
    def test_values_are_exact(self):
        source = """# "trainer"
var first = 'trainer' # "trainer"
var second := "old-trainer"
var third := "trainer-v2"
var pair = ["trainer", &'trainer']
var quoted = "the # sign" # 'trainer'
"""
        self.assertEqual(inventory.occurrences(source, {"trainer"}),
                         [(2, "trainer"), (5, "trainer"), (5, "trainer")])

    def test_skip_multiline_and_escaped_content(self):
        source = 'var text = """\n"trainer"\n"""\nvar note = "say \\"trainer\\""\nvar pilot = "trainer"'
        self.assertEqual(inventory.occurrences(source, {"trainer"}), [(5, "trainer")])

    def test_unknown_catalog_syntax_fails(self):
        for bad in ("", "const ENTRIES := [\n {\n id = RUNTIME_ID,\n },\n]"):
            with self.assertRaises(ValueError):
                inventory.declarations(bad, "ENTRIES")

    def snapshot(self):
        source = {p: "a\nb\n" for p in inventory.SESSIONS + inventory.ACTIVITIES}
        source[inventory.CATALOG] = 'const ENTRIES := [\n {\n id = "trainer",\n },\n]'
        source[inventory.ROSTER] = 'const ACTIVITIES := [\n {\n id = "quad", family = MULTIROTOR,\n },\n]'
        return source

    def test_duplicate_ids_fail(self):
        source = self.snapshot()
        source[inventory.ROSTER] = source[inventory.ROSTER].replace("quad", "trainer")
        with patch.object(inventory, "scripts", return_value=("test", source)):
            with self.assertRaises(ValueError):
                inventory.inventory("test")

    def test_new_use_in_same_file_is_visible(self):
        source = self.snapshot()
        source["app/policy.gd"] = 'if id == "quad": pass'
        with patch.object(inventory, "scripts", return_value=("test", source)):
            first = inventory.inventory("test")
            source["app/policy.gd"] += '\nif id == "quad": pass'
            second = inventory.inventory("test")
        self.assertEqual(first["literal_files_including_registries"], 3)
        self.assertEqual(second["other_literal_files"], 1)
        self.assertEqual(first["by_id"], {"quad": 1})
        self.assertEqual(second["by_id"], {"quad": 2})
        self.assertEqual(sum(second["activity_lines"].values()), 10)


if __name__ == "__main__":
    unittest.main()
