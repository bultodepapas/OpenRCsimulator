"""Windows release ordering, compiler and inventory contracts."""
import importlib.util
from pathlib import Path
import tempfile
import unittest

if __package__:
    from . import build, payload, test_payload
else:
    import build
    import payload
    import test_payload


class BuildTest(unittest.TestCase):
    def test_native_fallback_fixtures_release_only_their_own_links(self):
        probe = build.HERE.parents[2] / "research/native-kernel/test_default_route.py"
        spec = importlib.util.spec_from_file_location("default_route", probe)
        route = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(route)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            archive = root / "portable.zip"
            test_payload.write_fixture(archive)
            tree = root / "game"
            payload.extract(archive, tree)
            exe = tree / build.manifest.WINDOWS_EXECUTABLE
            private = route.private_package(exe, root / "fallback-package")
            if not private.samefile(exe):
                self.skipTest("filesystem uses copies instead of hard links")
            with self.assertRaisesRegex(ValueError, "unsafe game file"):
                payload.verify(archive, tree)
            route.unlink_fixture_aliases(exe, root)
            self.assertFalse(private.exists())
            self.assertTrue((private.parent / payload.RECEIPT).is_file())
            payload.verify(archive, tree)

    def test_release_order_matches_game(self):
        tags = ["v0.9.9", "v0.10.0-2", "v0.10.0-10", "v0.10.0-alpha.2", "v0.10.0-alpha.10",
                "v0.10.0-beta", "v0.10.0-rc7", "v0.10.0-rc10", "v0.10.0", "v0.10.1-rc1", "v1.0.0"]
        keys = [build.order_key(tag) for tag in tags]
        self.assertEqual(keys, sorted(set(keys)))
        self.assertEqual(build.order_key("v0.1.2-rc09"), build.order_key("v0.1.2-rc9"))
        for invalid in ("v1", 'v1.2.3-"x"', "v1.2.3-rc+abc", "v1.2.3-" + "a" * 160):
            with self.assertRaises(ValueError):
                build.order_key(invalid)

    def test_generate_script_from_qualified_tree(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            tag = "v0.7.1-rc10"
            archive = root / build.manifest.artifact_names(tag)[1]
            test_payload.write_fixture(archive)
            payload.extract(archive, root / "portable")
            work = root / "compiler"
            script = build.prepare(archive, root / "portable", work, tag)
            self.assertEqual(script.read_bytes(), (build.HERE / "setup.iss").read_bytes())
            identity = (work / "identity.iss").read_text()
            self.assertIn(build.manifest.file_info(archive)["sha256"], identity)
            self.assertIn(build.manifest.setup_name(tag)[:-4], identity)
            inventory = (work / "inventory.iss").read_text()
            self.assertEqual(inventory.count("Files.Add"), len(payload.FILES))
            self.assertEqual(inventory.count("Dirs.Add"), len(payload.DIRECTORIES))
            self.assertNotIn("*", inventory)
            self.assertNotIn("DelTree", script.read_text(encoding="utf-8"))
            with self.assertRaises(ValueError):
                build.prepare(archive, root / "portable", root / "other", "v0.7.1")
