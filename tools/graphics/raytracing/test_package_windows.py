"""C.1 artifact checks. Tiny PE/PCK fixtures are never launched."""
from hashlib import sha256
import json
from pathlib import Path
import shutil
import struct
import tempfile
import unittest
from unittest.mock import patch

if __package__:
    from . import package_windows as rt
else:
    import package_windows as rt


def pe(code):
    return (b"MZ" + bytes(58) + struct.pack("<I4sHH12xHHH", 64, b"PE\0\0", 0x8664, 1, 2, 2, 0x20b)
            + struct.pack("<8s8xII16x", b".text", len(code), 130) + code)


def embedded(entries):
    payload = b""
    directory = struct.pack("<I", len(entries))
    for name, data in entries:
        directory += struct.pack("<I", len(name)) + name + struct.pack("<QQ16sI", len(payload), len(data), b"", 0)
        payload += data
    pack = struct.pack("<4sIIIIIQQ", b"GDPC", 4, 4, 8, 0, 2, 40, 40 + len(payload)) + payload + directory
    return pe(b"release") + pack + struct.pack("<Q4s", len(pack), b"GDPC")


class PackageTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()

    def test_staged_preset_is_isolated_and_rejected_by_normal_export(self):
        app = self.root / "app"
        app.mkdir()
        for name in ("export_presets.cfg", "project.godot"):
            shutil.copyfile(rt.ROOT / "app" / name, app / name)
        original = (app / "export_presets.cfg").read_text()
        rt.release.desktop_template_inputs(self.root, self.root)
        template = self.root / "engine pair/template.exe"
        rt.configure(app, template)
        result = (app / "export_presets.cfg").read_text()
        self.assertIn('config/name="' + rt.PRODUCT + '"', (app / "project.godot").read_text())
        self.assertIn('custom_features="' + rt.FEATURE + '"', result)
        self.assertIn("custom_template/release=" + json.dumps(template.as_posix()), result)
        self.assertIn(rt.POLICY.decode(), result)
        self.assertEqual(result.count("platform="), 1)
        self.assertEqual(original, (rt.ROOT / "app/export_presets.cfg").read_text())
        with self.assertRaises(ValueError):
            rt.release.desktop_template_inputs(self.root, self.root)

    def test_pair_is_ordered_and_cannot_swap_outputs(self):
        path = self.root / "engine-pair.json"
        data = dict(schema=1, variant="windows-rt", godot_commit=rt.PIN, scons_args=rt.OPTIONS,
                    patches=[dict(name=p.name, sha256=sha256(p.read_bytes()).hexdigest())
                             for p in sorted((rt.HERE / "patches").glob("*.patch"))])
        for target in ("template_release", "editor"):
            rel = f"godot/bin/godot.windows.{target}.x86_64.exe"
            exe = self.root / rel
            exe.parent.mkdir(parents=True, exist_ok=True)
            exe.write_bytes(pe(target.encode()))
            data[target] = dict(path=rel, sha256=rt.file_info(exe)["sha256"])
        path.write_text(json.dumps(data))
        self.assertEqual(rt.checked_pair(path), data)
        self.assertEqual(rt.code_hash(exe), sha256(b"editor").hexdigest())
        path.write_text(json.dumps(dict(data, patches=data["patches"][::-1])))
        with self.assertRaises(ValueError):
            rt.checked_pair(path)
        path.write_text(json.dumps(data))
        exe.write_bytes(pe(b"template_release"))
        with self.assertRaises(ValueError):
            rt.checked_pair(path)

    def test_incomplete_ci_kernel_install_fails_before_export(self):
        path = self.root / rt.KERNEL / "LICENSE.godot-cpp.md"
        path.parent.mkdir(parents=True)
        with self.assertRaisesRegex(ValueError, "godot-cpp license"):
            rt.check_kernel_license(self.root)
        path.write_bytes(b"unrelated")
        with self.assertRaisesRegex(ValueError, "godot-cpp license"):
            rt.check_kernel_license(self.root)
        with patch.object(rt, "read_json", side_effect=[
                {"godot_cpp": {"commit": "pin"}},
                {"sources": [{"component": "godot-cpp bindings", "revision": "pin",
                              "license_file_sha256": sha256(b"license\n").hexdigest()}]}]):
            path.write_bytes(b"license\r\n")
            rt.check_kernel_license(self.root)

    @patch.object(rt, "ground_identity")
    def test_pack_links_build_engine_and_native_receipt(self, ground):
        exe = self.root / rt.EXE
        source = dict(version="rt", commit="a" * 40, commit_date="2026-12-27")
        build = dict(format="openrc-build v1", describe=source["version"], commit=source["commit"],
                     dirty=False, commit_date=source["commit_date"], variant=rt.FEATURE)
        engine = dict(template_sha256="b" * 64)
        nk = rt.load_builder(rt.ROOT / "research/native-kernel/package.py")
        descriptor = self.root / rt.KERNEL / "openrc_native_kernel.gdextension"
        descriptor.parent.mkdir(parents=True)
        descriptor.write_bytes(nk.WINDOWS_PACKAGE_DESCRIPTOR.encode())
        backend = dict(backend="native", backend_version=nk.builder.BACKEND_VERSION, abi_version=2)
        row = dict(binary_sha256="c" * 64, engine_sha256="d" * 64, engine_version="4.8-beta2 (official)",
                   platform="windows", architecture="x86_64", mirrored_sources=nk.builder.mirrored_sources(),
                   source_sha256=nk.builder.source_digest(), lock_sha256=nk.sha(nk.HERE / "toolchain-lock.json"),
                   **backend)
        native = json.dumps(dict(format="openrc-native-kernel-package v1", platform="windows",
                                 architecture="x86_64", rt_engine=engine, engine_version=row["engine_version"],
                                 solver_sha256=nk.solver_identity(),
                                 qualification_sources={k: nk.sha(v) for k, v in nk.QUALIFICATION.items()},
                                 native_receipt=dict(format=nk.builder.RECEIPT_FORMAT, **backend,
                                                     platforms=dict(windows=row)))).encode()
        entries = [(rt.BUILD, json.dumps(build).encode()), (rt.NATIVE_PACK, native), (rt.GROUND_PACK, b"{}"),
                   (rt.POLICY, (rt.ROOT / "app" / rt.POLICY.decode()).read_bytes())]
        entries.extend((f"native/kernel/qualification/{name}".encode(), path.read_bytes())
                       for name, path in nk.QUALIFICATION.items())
        files = {rt.KERNEL + "/" + rt.KERNEL_DLL: dict(sha256=row["binary_sha256"]), rt.GROUND_DLL: dict(sha256="e" * 64)}
        artifact = dict(format="openrc-native-kernel-package-artifact v1", platform="windows",
                        editor_sha256=row["engine_sha256"], template_sha256=engine["template_sha256"],
                        native_binary_sha256=row["binary_sha256"], manifest_sha256=sha256(native).hexdigest())

        def inspect(items):
            exe.write_bytes(embedded(items))
            files[rt.EXE] = rt.file_info(exe)
            artifact["executable_sha256"] = files[rt.EXE]["sha256"]
            return rt.inspect_pack(exe, engine, source, files, artifact)

        self.assertEqual(inspect(entries)["bytes"], exe.stat().st_size - len(pe(b"release")))
        ground.assert_called_once_with({}, "e" * 64)
        for invalid in (entries[1:], entries[:-1], entries + [entries[0]], entries + [(b"telemetry_release.json", b"{}")],
                        [(rt.BUILD, json.dumps(dict(build, variant="ordinary")).encode())] + entries[1:]):
            with self.assertRaises(ValueError):
                inspect(invalid)
        broken = json.loads(native)
        del broken["solver_sha256"]
        with self.assertRaisesRegex(ValueError, "mixed native kernel"):
            inspect(entries[:1] + [(rt.NATIVE_PACK, json.dumps(broken).encode())] + entries[2:])
        artifact["template_sha256"] = "f" * 64
        with self.assertRaisesRegex(ValueError, "mixed artifact"):
            inspect(entries)
        descriptor.write_bytes(b"incorrect")
        with self.assertRaisesRegex(ValueError, "wrong native descriptor"):
            inspect(entries)


if __name__ == "__main__":
    unittest.main()
