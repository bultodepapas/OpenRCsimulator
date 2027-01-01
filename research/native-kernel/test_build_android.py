#!/usr/bin/env python3
"""AND-02. Check the Android cross-build policy without downloading an SDK."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import build_android as android
from tools.android import preview


class AndroidBuildTests(unittest.TestCase):
    def setUp(self):
        self.policy = android.locked.load_lock()["android"]
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.binary = self.root / "bin"
        self.common = [str(self.binary / "clang++"), "--target=aarch64-linux-android30", "-march=armv8-a"]
        self.compile = [*self.common, "-c", "-fno-fast-math", "-ffp-contract=off", "-fPIC",
                        "-DANDROID_ENABLED", "-fno-exceptions", "-fexceptions"]
        self.link = [*self.common, "-shared", "-Wl,-z,defs", "-Wl,-z,max-page-size=16384"]

    def test_sdk_matches_exporter_and_rejects_another_installed_revision(self):
        self.assertEqual(self.policy["min_sdk"], preview.MIN_SDK)
        ndk = self.root / "ndk" / self.policy["ndk_version"]
        ndk.mkdir(parents=True)
        (ndk / "source.properties").write_text("Pkg.Revision = 28.1.13356709\n")
        with self.assertRaisesRegex(ValueError, "NDK revision"):
            android.toolchain(self.root, self.policy)

    def test_compiler_target_and_strict_order(self):
        android.verify_command(self.compile, self.binary, self.policy)
        for extra in ("-ffp-contract=fast", "-ffp-model=fast", "-fno-exceptions", "--target=aarch64-linux-android24",
                      "-march=native", "-flto", "--sysroot=/elsewhere"):
            with self.subTest(extra=extra), self.assertRaises(ValueError):
                android.verify_command([*self.compile, extra], self.binary, self.policy)
        with self.assertRaisesRegex(ValueError, "clang"):
            android.verify_command(["clang++", *self.compile[1:]], self.binary, self.policy)
        with self.assertRaisesRegex(SystemExit, "Refused"):
            android.verify_command([*self.compile, "-ffast-math"], self.binary, self.policy)

    def test_all_kernel_and_binding_units_are_checked(self):
        database = self.root / "compile_commands.json"
        sources = sorted(android.locked.SOURCES.glob("*.cpp"))
        rows = [dict(file=str(src), directory=str(self.root), arguments=self.compile) for src in sources]
        database.write_text(json.dumps(rows))
        with self.assertRaisesRegex(ValueError, "godot-cpp"):
            android.verify_units(database, self.binary, self.policy)
        rows.append(dict(file="tools/godot-cpp/src/godot.cpp", directory=str(self.root), arguments=self.compile))
        database.write_text(json.dumps(rows))
        report = android.verify_units(database, self.binary, self.policy)
        self.assertEqual(report["kernel"], [p.name for p in sources])
        with self.assertRaisesRegex(ValueError, "negative control"):
            android.verify_units(database, self.binary, self.policy, mutant=True)
        mutated = [dict(row, arguments=[*row["arguments"], "-DNK_MUTATION=1"]) for row in rows]
        database.write_text(json.dumps(mutated))
        with self.assertRaisesRegex(ValueError, "negative control"):
            android.verify_units(database, self.binary, self.policy)
        self.assertEqual(report, android.verify_units(database, self.binary, self.policy, mutant=True))
        mutated[0] = rows[0]
        database.write_text(json.dumps(mutated))
        with self.assertRaisesRegex(ValueError, "negative control"):
            android.verify_units(database, self.binary, self.policy, mutant=True)
        rows[-1]["arguments"] = [*self.compile, "-ffp-contract=fast"]
        database.write_text(json.dumps(rows))
        with self.assertRaisesRegex(ValueError, "floating-point"):
            android.verify_units(database, self.binary, self.policy)
        database.write_text(json.dumps(rows[1:]))
        with self.assertRaisesRegex(SystemExit, "misses kernel"):
            android.verify_units(database, self.binary, self.policy)

    def test_link_target_and_page_alignment(self):
        android.verify_command(self.link, self.binary, self.policy, link=True)
        for bad in (self.link[:-1], [*self.link, "-target", "x86_64-linux-android30"]):
            with self.assertRaises(ValueError):
                android.verify_command(bad, self.binary, self.policy, link=True)

    def test_library_needs_export_pow_and_shared_runtime(self):
        path = self.root / "fixture.so"
        path.write_bytes(b"fixture")
        symbols = "000000 T openrc_native_kernel_library_init\n U pow@LIBC\n"
        deps = "(NEEDED) [libc.so]\n(NEEDED) [libm.so]\n(NEEDED) [libc++_shared.so]\n"
        with patch.object(android.native, "inspect_elf", return_value={}):
            for syms, dynamic, message in ((" U pow", deps, "entry"), (symbols.splitlines()[0], deps, "pow"),
                                           (symbols, deps + "(NEEDED) [libunavailable.so]", "dependencies")):
                with self.subTest(message=message), patch.object(android.subprocess, "check_output", side_effect=[syms, dynamic]):
                    with self.assertRaisesRegex(ValueError, message):
                        android.inspect(path, self.binary)
            with patch.object(android.subprocess, "check_output", side_effect=[symbols, deps]):
                self.assertEqual(android.inspect(path, self.binary)["entry"], android.ENTRY)


if __name__ == "__main__":
    unittest.main()
