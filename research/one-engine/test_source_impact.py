"""Independent controls for the scope of the ONE source review."""
import hashlib
import unittest
from unittest.mock import patch

from source_impact import audit
from source_impact import COURSE, SESSIONS, digest, function, manifest_values, mirrored, preloads, proposed_imports, routes


class ImpactTests(unittest.TestCase):
    def test_comment_between_call_and_literal(self):
        source = '''print( # preload(
    "res://spurious.gd")
const A = preload( # real dependency
    "res://real.gd" # closing
)
'''
        self.assertEqual(preloads(source), ["app/real.gd"])
        with self.assertRaises(ValueError):
            preloads("preload(\x000\x00)")

    def test_companion_requires_valid_nonempty_sources(self):
        with self.assertRaises(ValueError):
            digest({}, set(), True)
        for raw in (b"", b"\xff", b"\xef\xbb\xbffoo"):
            with self.assertRaises(ValueError):
                digest({"app/a.gd": raw}, {"app/a.gd"}, True)

    def test_graph_requires_all_roots(self):
        with patch("source_impact.script_blobs", return_value=("rev", {p: b"pass" for p in SESSIONS[1:]})):
            with self.assertRaisesRegex(ValueError, "missing session roots"):
                audit("rev", [], graph_only=True)

    def test_ignore_false_edges(self):
        source = """
# preload("res://comment.gd")
const A = preload("res://a.gd")
const B = preload( 'res://b.gd' )
const C = load("res://runtime.gd")
const D = 'preload("res://string.gd")'
const E = my_preload("res://other.gd")
const F = preload("res://not.gd" + suffix)
const G = preload("res://model.tscn")
"""
        self.assertEqual(preloads(source), ["app/a.gd", "app/b.gd"])

    def test_shortest_route_in_a_cycle(self):
        graph = {"root": ["b", "a"], "a": ["root", "b"], "b": ["leaf"]}
        self.assertEqual(routes(graph, "root")["leaf"], ["root", "b", "leaf"])

    def test_scope_and_line_endings(self):
        raw = {"app/z.gd": b"a\r\n", "app/a.gd": b"b\r", "app/other.gd": b"ignored"}
        selected = {"app/z.gd", "app/a.gd"}
        self.assertEqual(digest(raw, selected, True),
                         hashlib.sha256(b"res://a.gdb\nres://z.gda\n").hexdigest())
        self.assertEqual(digest(raw, selected, False),
                         hashlib.sha256(b"res://a.gdb\rres://z.gda\r\n").hexdigest())

    def test_declarations(self):
        src = "static func foo(\n    a: int) -> int:\n    return a\n\n## Other\nfunc b():\n    pass\n"
        self.assertEqual(function(src, "foo"), "static func foo(\n    a: int) -> int:\n    return a")
        with self.assertRaises(ValueError):
            function(src + src, "foo")

    def test_literal_lists_only(self):
        pattern = r"for path in (\[.*?\]):"
        self.assertEqual(manifest_values('for path in ["res://a.gd"]:', pattern), ("app/a.gd",))
        self.assertEqual(mirrored('REFERENCE_SOURCES = ["x"]\nraise Exception()'), {"x"})
        with self.assertRaises(ValueError):
            mirrored("REFERENCE_SOURCES = fetch()")
        with self.assertRaises(ValueError):
            manifest_values('for path in ["res://a.gd", "res://a.gd"]:', pattern)

    def test_rewiring_accounts_for_new_leaf_and_preserves_truck(self):
        ground, aircraft = "app/physics/ground_surfaces.gd", "app/physics/aircraft_data.gd"
        env = "app/sim/environment.gd"
        providers = ["app/physics/ground_vehicle/course.gd", COURSE]
        graph = {SESSIONS[4]: providers, env: providers, ground: [aircraft], aircraft: ["aero"]}
        trial = proposed_imports(graph)
        self.assertEqual(graph[env], providers)
        self.assertEqual(trial[env], [])
        self.assertEqual(trial[SESSIONS[4]], providers)
        self.assertEqual(len(routes(trial, ground)), 2)
        self.assertNotIn("aero", routes(trial, ground))
        with self.assertRaises(ValueError):
            proposed_imports(trial)


if __name__ == "__main__":
    unittest.main()
