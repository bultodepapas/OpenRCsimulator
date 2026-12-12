"""The retained release gate reads immutable objects, enforces complete inputs and stays offline."""
from copy import deepcopy
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_retained_catalogues as gate


class RetainedCatalogues(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.repo = Path(temp.name)
        self.git("init", "--quiet")
        self.write(gate.SCHEMA, b'{"type":"object"}\n')
        self.commit()
        self.git("tag", "v0.2.8")  # A schema in a release that did not yet ship the runtime client.
        self.write(gate.CLIENT, b"extends RefCounted\n")
        self.commit()
        self.git("tag", "-a", "v0.2.9", "-m", "first")
        self.git("tag", "v0.3.0")
        self.git("tag", "v0.3.0-alpha.1")
        self.git("tag", "v0.3.0-beta2")
        self.git("tag", "v0.3.0-rc1")
        self.git("tag", "v0.3.0-private")
        self.git("tag", "audit/fixture")

    def git(self, *args):
        return subprocess.run(["git", "-C", str(self.repo), "-c", "user.name=Fixture",
                               "-c", "user.email=fixture@invalid.example", "-c", "commit.gpgSign=false",
                               "-c", "tag.gpgSign=false", *args], stdout=subprocess.PIPE, check=True)

    def write(self, name, data):
        path = self.repo / name
        path.parent.mkdir(exist_ok=True, parents=True)
        path.write_bytes(data)

    def commit(self):
        self.git("add", ".")
        self.git("commit", "--quiet", "-m", "disposable test fixture")

    def test_only_tagged_runtime_clients_and_exact_blob_bytes(self):
        self.write(gate.SCHEMA, b"untagged edit")
        bundle = gate.collect(self.repo)
        entries = gate.entries(bundle)
        self.assertEqual({e[0] for e in entries},
                         {"v0.2.9", "v0.3.0", "v0.3.0-alpha.1", "v0.3.0-beta2", "v0.3.0-rc1"})
        self.assertEqual(len(bundle["schemas"]), 1)
        self.assertEqual(entries[0][2], b'{"type":"object"}\n')

    def test_a_shipped_client_with_no_schema_fails_inventory_creation(self):
        (self.repo / gate.SCHEMA).unlink()
        self.commit()
        self.git("tag", "v0.3.1")
        with self.assertRaisesRegex(ValueError, "v0.3.1: shipped telemetry client is missing"):
            gate.collect(self.repo)

    def test_truncated_or_corrupted_inventory_cannot_pass(self):
        bundle = gate.collect(self.repo)
        truncated = deepcopy(bundle)
        truncated["tags"].pop(0)
        with self.assertRaisesRegex(ValueError, "first shipped client"):
            gate.entries(truncated)
        truncated = deepcopy(bundle)
        truncated["tags"].pop()
        with self.assertRaisesRegex(ValueError, "manifest SHA-256"):
            gate.entries(truncated)
        duplicate = deepcopy(bundle)
        duplicate["tags"] *= 2
        with self.assertRaisesRegex(ValueError, "duplicate"):
            gate.entries(duplicate)
        digest = next(iter(bundle["schemas"]))
        bundle["schemas"][digest] += " "
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            gate.entries(bundle)

    def test_schema_references_outside_bundle_fail_before_validation(self):
        self.write(gate.SCHEMA, b'{"allOf":[{"$ref":"https://example.invalid/remote"}]}')
        self.commit()
        self.git("tag", "v0.3.1")
        with self.assertRaisesRegex(ValueError, "outside"):
            gate.entries(gate.collect(self.repo))


if __name__ == "__main__":
    unittest.main()
