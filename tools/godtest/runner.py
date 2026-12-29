"""Owned debug-bridge launches, bounded supervision and retained source identity."""
from __future__ import annotations

import contextlib
import codecs
import errno
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import platform
import shutil
import stat as stat_module
import subprocess
import sys
import time
import uuid

from catalog import BOATS, CARS, SHADOW_CHOICES, validate

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from tools.godot.run_checked import ANSI, DIAGNOSTIC, inspect_log, run_checked

ORCHESTRATOR_SOURCES = {path.name: hashlib.sha256(path.read_bytes()).hexdigest() for path in Path(__file__).parent.glob("*.py")}
RESOURCE_SAMPLER_SOURCE_SHA256 = hashlib.sha256((ROOT / "tools/godot/resource_samples.py").read_bytes()).hexdigest()

LOG_SCAN_LIMIT = 32 * 1024 * 1024
LIVE_LOG_READ_BYTES = 256 * 1024
LIVE_LINE_CHARS = 65536
IMPORT_TIMEOUT_S = 600
CACHE_FILES = ("uid_cache.bin", "global_script_class_cache.cfg", "extension_list.cfg")
IMPORT_DESCRIPTOR_LIMIT = 8 * 1024 * 1024


# A driver heartbeat (progress.json) arrives every second while the main thread runs.
# A stalled heartbeat with a live process means a hung main thread or a silent refusal;
# waiting for the full scenario deadline would only delay the same verdict.
HEARTBEAT_STALL_S = 180.0
FIRST_HEARTBEAT_S = 90.0
LIVE_ENGINE_ERROR_RECORDS = 20
SNAPSHOT_FORMAT = "openrc-godtest-source-v1"
SNAPSHOT_KEEP = 2
SNAPSHOT_RECENT_S = 3600.0
SNAPSHOT_RESERVE_BYTES = 512 * 1024 * 1024
WINDOWS_SCRATCH_DRIVES = ("F", "U", "D")
# GOD-14i: exact, case-sensitive fragments of a lost or unavailable display server.
# Xlib prints the first two on a broken X connection; the others are Godot 4.8 strings
# confirmed in the pinned Linux engine binary. They count only for a process that exited.
DISPLAY_LOSS = (("X connection to ", " broken"), ("XIO:  fatal IO error",), ("Unable to create DisplayServer",),
                ("X11 Display is not available",), ("Can't connect to a Wayland display",), ("Can't create the Wayland display server",))
PROCESS_GONE = ("application exited before final runtime report", "launcher refused")


def default_output_root() -> Path:
    """Run and snapshot root: the override, a Windows scratch drive, or `tmp/godtest` in the checkout.

    On Windows the owner keeps the system drive free, so a checkout on it must
    have a scratch root (`F:\\OpenRC`, `U:`, `D:`) or an explicit override.
    """
    configured = os.environ.get("OPENRC_GODTEST_OUTPUT_ROOT")
    if configured:
        return Path(configured).expanduser().resolve()
    if os.name == "nt":
        candidates = [Path(f"{drive}:/OpenRC") for drive in WINDOWS_SCRATCH_DRIVES]
        selected = _windows_output_root(ROOT, os.environ.get("SystemDrive", "C:"), candidates)
        if selected is not None:
            return selected
        if _on_drive(ROOT, os.environ.get("SystemDrive", "C:")):
            raise ValueError("GOD TEST refuses to write runs and snapshots under the Windows system drive; create "
                             + " or ".join(str(candidate) for candidate in candidates) + " or set OPENRC_GODTEST_OUTPUT_ROOT")
    return ROOT / "tmp/godtest"


def _on_drive(checkout, system_drive: str) -> bool:
    return checkout.drive.casefold() == system_drive.rstrip("\\/").casefold()


def _windows_output_root(checkout, system_drive: str, candidates: list[Path]) -> Path | None:
    if not _on_drive(checkout, system_drive):
        return None
    return next((candidate / "godtest" for candidate in candidates if candidate.is_dir()), None)


def _brief(value, limit: int = 300) -> str:
    """Keep advisory text on one printable, bounded terminal line."""
    text = "".join(char if char.isprintable() else " " for char in str(value))
    return " ".join(text.split())[:limit]


class _LiveLog:
    """Incrementally check new engine output; final inspect_log remains authoritative."""

    def __init__(self, path: Path):
        self.path = path
        self.offset = 0
        self.identity = None
        self.decoder = io.IncrementalNewlineDecoder(
            codecs.getincrementaldecoder("utf-8")(errors="replace"), translate=True)
        self.characters = 0
        self.line = 1
        self.prefix = ""
        self.continuation = False
        self.pending: list[dict] = []

    def poll(self) -> dict | None:
        """The next diagnostic, oldest first; None when nothing new. Scanning never stops at a match."""
        if self.pending:
            return self.pending.pop(0)
        try:
            with self.path.open("rb") as stream:
                stat = os.fstat(stream.fileno())
                identity = (stat.st_dev, stat.st_ino)
                if self.identity is not None and self.identity[1] and stat.st_ino and identity != self.identity:
                    raise ValueError("engine log was replaced while being monitored")
                if stat.st_size < self.offset:
                    raise ValueError("engine log was truncated while being monitored")
                self.identity = identity
                stream.seek(self.offset)
                block = stream.read(LIVE_LOG_READ_BYTES)
                self.offset += len(block)
        except (FileNotFoundError, PermissionError):
            # The launcher may not have created it yet or Windows may briefly
            # deny access. The final scan still decides whether logs are valid.
            return None
        if not block:
            return self.pending.pop(0) if self.pending else None
        decoded = self.decoder.decode(block)
        self.characters += len(decoded)
        if self.characters > LOG_SCAN_LIMIT:
            raise ValueError("log grew beyond the bounded scan size")
        fragments = decoded.split("\n")
        for index, fragment in enumerate(fragments):
            if not self.continuation:
                remaining = LIVE_LINE_CHARS - len(self.prefix)
                self.prefix += fragment[:remaining]
                clean = ANSI.sub("", self.prefix).rstrip("\r")
                match = DIAGNOSTIC.match(clean)
                if match and match[1] != "WARNING" and len(self.pending) < 256:
                    self.pending.append({"kind": match[1], "line": self.line, "message": _brief(match[2])})
                if len(fragment) > remaining:
                    self.continuation = True
            if index < len(fragments) - 1:
                self.prefix = ""
                self.continuation = False
                self.line += 1
        return self.pending.pop(0) if self.pending else None


def display_loss(log: Path) -> dict | None:
    """The first retained engine-log line showing that the display server was lost or unavailable."""
    number, continuation = 0, False
    with log.open("r", encoding="utf-8", errors="replace") as stream:
        while fragment := stream.readline(65536):  # the whole log: a loss is usually its last line
            if not continuation:
                number += 1
            continuation = not fragment.endswith("\n")
            clean = ANSI.sub("", fragment).rstrip("\r\n")
            if any(all(part in clean for part in signature) for signature in DISPLAY_LOSS):
                return {"kind": "display_lost", "evidence": _brief(clean, 200), "line": number}
    return None


def _note_engine_error(capture: dict, diagnostic: dict, phase: tuple | None, elapsed_s: float, fail_fast: bool) -> None:
    """Retain a live engine diagnostic with the phase it interrupted; the final log scan stays authoritative."""
    live = capture.setdefault("engine_errors_live", {"count": 0, "first": None, "records": [], "fail_fast": fail_fast})
    record = dict(diagnostic, phase=phase[1] if phase else None, cycle=phase[0] if phase else None, elapsed_s=round(elapsed_s, 3))
    live["count"] += 1
    if live["first"] is None:
        live["first"] = record
        print(f"  engine {diagnostic['kind']} at log line {diagnostic['line']} during phase {record['phase'] or 'startup'}: "
              f"{diagnostic['message']}" + ("" if fail_fast else "; continuing (fail_fast off)"), flush=True)
    if len(live["records"]) < LIVE_ENGINE_ERROR_RECORDS:
        live["records"].append(record)


def write_json(path: Path, value: dict) -> None:
    temporary = path.with_name(path.name + ".pending")
    temporary.write_text(json.dumps(value, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    temporary.replace(path)


def read_json(path: Path, limit: int = 32 * 1024 * 1024) -> dict:
    if path.stat().st_size > limit:
        raise ValueError(f"artifact exceeds {limit} bytes: {path.name}")
    result = json.loads(path.read_text(encoding="utf-8"), parse_constant=lambda value: (_ for _ in ()).throw(ValueError(f"invalid number {value}")))
    if not isinstance(result, dict):
        raise ValueError(f"artifact must be an object: {path.name}")
    return result


def file_hash(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


IDENTITY_CACHE_FORMAT = "openrc-godtest-identity-cache-v1"


class _HashCache:
    """Hashes of unchanged files keyed by path, size and mtime, like Git's index.

    A file is rehashed whenever its size or mtime differs; a missing or
    unreadable cache only costs the hashes. The cache lives in the output root
    and is never a source of identity on its own: every entry was computed from
    the bytes at the recorded stat.
    """

    RACY_S = 2.0  # like Git: never trust a stat taken within the mtime granularity of the write

    def __init__(self, path: Path | None):
        self.path, self.entries, self.hits, self.misses, self.changed = path, {}, 0, 0, False
        if path is not None and path.is_file():
            try:
                loaded = read_json(path, 64 * 1024 * 1024)
                if loaded.get("format") == IDENTITY_CACHE_FORMAT and isinstance(loaded.get("entries"), dict) and loaded.get("root") == str(ROOT):
                    self.entries = loaded["entries"]
            except (OSError, ValueError, UnicodeError):
                self.entries = {}

    def digest(self, relative: str, path: Path) -> str:
        current = _file_stat(path)
        known = self.entries.get(relative)
        if current is not None and isinstance(known, list) and len(known) == 3 and known[:2] == current:
            self.hits += 1
            return known[2]
        digest = file_hash(path)
        self.misses += 1
        if current is not None and _file_stat(path) == current and time.time() - current[1] / 1e9 > self.RACY_S:
            self.entries[relative] = [*current, digest]
            self.changed = True
        elif relative in self.entries:
            del self.entries[relative]
            self.changed = True
        return digest

    def save(self) -> None:
        if self.path is None or not self.changed:
            return
        try:
            self.path.parent.mkdir(parents=True, exist_ok=True)
            write_json(self.path, {"format": IDENTITY_CACHE_FORMAT, "root": str(ROOT), "entries": self.entries})
        except OSError:
            pass


def drop_identity_cache() -> None:
    """Forget cached hashes after the frozen bytes contradicted the identity."""
    path = _identity_cache_path()
    if path is not None:
        with contextlib.suppress(OSError):
            path.unlink()


def _identity_cache_path() -> Path | None:
    try:
        return default_output_root() / "identity-cache.json"
    except ValueError:
        return None


def source_identity() -> dict:
    def git(*args):
        return subprocess.check_output(["git", *args], cwd=ROOT, timeout=30, creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0)
    commit = git("rev-parse", "HEAD").decode().strip()
    status = git("status", "--porcelain=v1", "-z").decode(errors="replace").split("\0")
    listed = git("ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", "app", "tools/godtest", "research/performance/godtest").decode(errors="strict").split("\0")
    # Documentation beside the orchestrator and pilots never runs; keep it out of the key.
    listed = [name for name in listed if not (name.endswith(".md") and name.startswith(("tools/godtest/", "research/performance/godtest/")))]
    # The pilot uses this exact shared input conversion helper outside its folder.
    listed.append("research/performance/sustained_input.gd")
    # The installed boat hull verifies these sources at session startup.
    if (ROOT / "app/native/boat/source.json").is_file():
        listed.extend(("research/rc-speedboat/boat.cpp", "research/rc-speedboat/build.py"))
    # Installed runtime extensions are intentionally ignored by Git but loaded by
    # the copied extension list. Their exact delivery bytes belong to this workload.
    native_root = ROOT / "app/native"
    if native_root.is_dir():
        listed.extend(path.relative_to(ROOT).as_posix() for path in native_root.rglob("*") if path.is_file())
    # Source-built model validation deliberately reads authoring receipts beside app/.
    # Freeze just those declared files, not Blender/source-delivery archives.
    def collect_authoring(value):
        if isinstance(value, dict):
            for nested in value.values(): collect_authoring(nested)
        elif isinstance(value, list):
            for nested in value: collect_authoring(nested)
        elif isinstance(value, str) and value.startswith("assets/"):
            relative = Path(value)
            if ".." in relative.parts or relative.is_absolute():
                raise ValueError("invalid aircraft authoring path")
            listed.append(relative.as_posix())
    for folder in ("aircraft_models", "aircraft_model_overlays"):
        for manifest in (ROOT / "app/data" / folder).glob("*.json"):
            collect_authoring(json.loads(manifest.read_text(encoding="utf-8")))
    hashes, missing = {}, []
    cache = _HashCache(_identity_cache_path())
    for name in sorted(set(listed) - {""}):
        path = ROOT / name
        if path.is_symlink() or not path.is_file():
            missing.append(name)
            continue
        # Refuse links/junctions to mutable external resources; do not traverse them.
        # Only links inside the checkout matter; OS links above it (macOS /var) do not.
        inside = [parent for parent in [path, *path.parents] if parent != ROOT and parent.is_relative_to(ROOT)]
        if any(parent.is_symlink() or (hasattr(parent, "is_junction") and parent.is_junction()) for parent in inside):
            missing.append(name)
            continue
        hashes[name] = cache.digest(name, path)
    cache.save()
    digest = hashlib.sha256(json.dumps(hashes, sort_keys=True, separators=(",", ":")).encode()).hexdigest()
    return dict(commit=commit, status=[line for line in status if line], digest=digest, files=hashes, excluded_or_missing=missing,
                scope="visible app/GodTest and declared aircraft authoring inputs; imports are frozen separately", imported_cache_identity="snapshot_receipt",
                hash_cache={"hits": cache.hits, "misses": cache.misses, "path": str(cache.path) if cache.path else None})


def _is_link(path: Path) -> bool:
    return path.is_symlink() or (hasattr(path, "is_junction") and path.is_junction())


def _cache_files(cache: Path) -> list[Path]:
    """Collect import payload and supporting caches without following nested links."""
    imported_dir = cache / "imported"
    if _is_link(imported_dir):
        raise ValueError(f"linked import input: {imported_dir}")
    if not imported_dir.is_dir():
        return []
    result = []

    def fail_scan(error):
        raise ValueError(f"cannot inspect import cache: {error}") from error

    for folder, dirs, files in os.walk(imported_dir, followlinks=False, onerror=fail_scan):
        for name in dirs + files:
            item = Path(folder) / name
            if _is_link(item):
                raise ValueError(f"linked import input: {item}")
            if item.is_file():
                result.append(item)
    if not result:
        return []
    for name in CACHE_FILES:
        item = cache / name
        if _is_link(item):
            raise ValueError(f"linked import input: {item}")
        if item.is_file():
            result.append(item)
    return sorted(result)


def _tracked_imports() -> set[str]:
    try:
        listed = subprocess.check_output(["git", "ls-files", "-z", "--cached", "--", "app"], cwd=ROOT, timeout=30,
                                         creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0)
        return {name for name in listed.decode("utf-8").split("\0") if name.endswith(".import")}
    except (OSError, subprocess.SubprocessError, UnicodeError) as error:
        raise ValueError(f"cannot verify tracked import descriptors: {error}") from error


def _restore_import_line_endings(destination: Path, relative: str, expected: str) -> bool:
    """Restore only a byte-verified tracked descriptor with equivalent LF/CRLF content."""
    source, target = ROOT / relative, destination / relative
    for root, item in ((ROOT, source), (destination, target)):
        inside = [parent for parent in [item, *item.parents] if parent != root and parent.is_relative_to(root)]
        if any(_is_link(parent) for parent in inside) or not item.is_file():
            return False
    if source.stat().st_size > IMPORT_DESCRIPTOR_LIMIT or target.stat().st_size > IMPORT_DESCRIPTOR_LIMIT:
        return False
    original, imported = source.read_bytes(), target.read_bytes()
    if hashlib.sha256(original).hexdigest() != expected:
        return False
    if original.replace(b"\r\n", b"\n") != imported.replace(b"\r\n", b"\n"):
        return False
    target.write_bytes(original)
    if file_hash(target) != expected:
        raise ValueError(f"restored import descriptor failed verification: {relative}")
    return True


def _checked_snapshot_import(directory: Path, destination: Path, frozen: dict, engine: Path, engine_files: dict) -> tuple[dict, dict]:
    """Import only the private snapshot under isolated data, config and temp roots."""
    from tools.graphics.launch import _research_project_settings

    app = destination / "app"
    settings, _ = _research_project_settings(app)
    if settings.get("application/config/name") != '"OpenRC Simulator"':
        raise ValueError("private import requires the canonical OpenRC Simulator project name")
    if (settings.get("application/config/use_custom_user_dir", "false") != "false"
            or settings.get("application/config/project_settings_override", '""') != '""'
            or settings.get("application/config/use_hidden_project_data_directory", "true") != "true"
            or any(os.path.lexists(app / name) for name in ("override.cfg", "project.binary"))):
        raise ValueError("private import cannot isolate this project's custom user directory, override or cache settings")
    cache = app / ".godot"
    if os.path.lexists(cache):
        raise ValueError("private import requires an empty snapshot cache location")
    profile, temporary = directory / "import-profile", directory / "import-temp"
    profile.mkdir(exist_ok=False)
    temporary.mkdir(exist_ok=False)
    env = {"APPDATA": profile, "LOCALAPPDATA": profile, "XDG_DATA_HOME": profile,
           "XDG_CONFIG_HOME": profile / "config", "XDG_CACHE_HOME": profile / "cache",
           "TMP": temporary, "TEMP": temporary, "TMPDIR": temporary,
           "OPENRC_GODTEST_CONFIG": None, "OPENRC_DEBUG_BRIDGE": None}
    command = [str(engine), "--headless", "--path", str(app), "--audio-driver", "Dummy", "--import"]
    print(f"  importing frozen source with a private profile (timeout {IMPORT_TIMEOUT_S} s); diagnostics: {directory / 'import-check'}", flush=True)
    previous_cwd = Path.cwd()
    try:
        os.chdir(destination)
        with environment(env), open(os.devnull, "w", encoding="utf-8") as quiet, contextlib.redirect_stdout(quiet):
            result = run_checked(command, directory / "import-check", timeout=IMPORT_TIMEOUT_S, label="godtest-import")
    finally:
        os.chdir(previous_cwd)
    if result.get("ok") is not True or result.get("complete") is not True:
        raise ValueError(f"private source import failed ({result.get('reason', 'unknown')}); see {result.get('report', directory / 'import-check')}")
    for name, expected in engine_files.items():
        if not Path(name).is_file() or file_hash(Path(name)) != expected:
            raise ValueError(f"engine changed during private source import: {name}")
    changed = []
    for relative, expected in frozen.items():
        item = destination / relative
        if not item.is_file() or _is_link(item) or file_hash(item) != expected:
            changed.append(relative)
    candidates = [relative for relative in changed if relative.endswith(".import")]
    tracked = _tracked_imports() if candidates else set()
    restored = [relative for relative in candidates
                if relative in tracked and _restore_import_line_endings(destination, relative, frozen[relative])]
    if restored:
        print(f"  restored {len(restored)} tracked import descriptor(s) with line-ending-only changes", flush=True)
        restored_set = set(restored)
        changed = [relative for relative in changed if relative not in restored_set]
    if changed:
        raise ValueError("private source import changed frozen inputs: " + ", ".join(changed[:12]))
    if _is_link(cache):
        raise ValueError("private source import created a linked cache")
    paths = _cache_files(cache)
    if not paths:
        raise ValueError("private source import produced no usable imported cache; inspect the checked import report")
    # Match the pre-imported route. Godot also writes editor layout, folding
    # and filesystem metadata. Keep these outside the frozen runtime tree so
    # the next case can check for genuinely new files without an exception.
    editor_state = directory / "import-editor"
    for item in cache.iterdir():
        if item.name == "imported" or item in paths:
            continue
        if _is_link(item):
            raise ValueError(f"private source import created a link: {item}")
        editor_state.mkdir(exist_ok=True)
        item.rename(editor_state / item.name)
    imported = {item.relative_to(destination).as_posix(): file_hash(item) for item in paths}
    generated = []

    def fail_scan(error):
        raise ValueError(f"cannot inspect imported source: {error}") from error

    for folder, dirs, files in os.walk(destination, followlinks=False, onerror=fail_scan):
        if Path(folder) == app and ".godot" in dirs:
            dirs.remove(".godot")
        for name in dirs + files:
            item = Path(folder) / name
            if _is_link(item):
                raise ValueError(f"private source import created a link: {item}")
            if item.is_file():
                relative = item.relative_to(destination).as_posix()
                if relative not in frozen:
                    imported[relative] = file_hash(item)
                    generated.append(relative)
    return imported, {"method": "checked_import", "report": result.get("report"), "engine_files": engine_files,
                      "generated_files": sorted(generated), "line_endings_restored": sorted(restored)}


def snapshot_bytes(identity: dict, cached_files: list[Path] | None = None) -> int:
    """Bytes a frozen copy of this identity and the live import cache needs."""
    if cached_files is None:
        cached_files = _cache_files(ROOT / "app/.godot")
    required = sum((ROOT / relative).stat().st_size for relative in identity["files"])
    return required + sum(path.stat().st_size for path in cached_files if path.is_file())


def freeze_inputs(directory: Path, identity: dict, *, engine: Path | None = None, engine_files: dict | None = None) -> dict:
    """Copy verified bytes, including dirty inputs; never link back into a changing tree.

    Uses the same before/copied-content checks as the graphics preparation tool,
    without that tool's deliberate renderer/project mutations.
    """
    directory = directory.resolve()
    cache = ROOT / "app/.godot"
    cached_files = _cache_files(cache)
    if not cached_files:
        from tools.testqueue.common import enabled
        if enabled():
            raise ValueError("managed GOD TEST requires a prepared import cache from the test-queue worker; inspect worker import preparation")
        if sys.platform == "darwin":
            raise ValueError("macOS GOD TEST requires a prepared import cache; use the pinned-engine import workflow before retrying")
    required_bytes = snapshot_bytes(identity, cached_files)
    if shutil.disk_usage(directory).free < required_bytes + SNAPSHOT_RESERVE_BYTES:
        raise ValueError(f"snapshot requires {required_bytes} bytes plus a {SNAPSHOT_RESERVE_BYTES}-byte reserve; insufficient free space")
    destination = directory / "source"
    destination.mkdir(exist_ok=False)
    frozen = {}
    last_notice = time.monotonic()
    for index, (relative, expected) in enumerate(identity["files"].items(), 1):
        source, target = ROOT / relative, destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
        # One hash of the copied bytes proves both the identity and the copy.
        if file_hash(target) != expected:
            drop_identity_cache()
            raise ValueError(f"source changed after identity collection: {relative}; retry in a fresh run directory")
        frozen[relative] = expected
        now = time.monotonic()
        if now - last_notice >= 15:
            print(f"  freezing source: {index}/{len(identity['files'])} files", flush=True)
            last_notice = now
    imported = {}
    for index, source in enumerate(cached_files, 1):
        if _is_link(source):
            raise ValueError(f"linked import input: {source}")
        if not source.is_file(): continue
        relative = source.relative_to(ROOT).as_posix()
        target = destination / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        expected = file_hash(source)
        shutil.copy2(source, target)
        if file_hash(target) != expected or file_hash(source) != expected:
            raise ValueError(f"import input changed during copy: {relative}")
        imported[relative] = expected
        now = time.monotonic()
        if now - last_notice >= 15:
            print(f"  freezing imports: {index}/{len(cached_files)} entries", flush=True)
            last_notice = now
    preparation = {"method": "prepared_cache"}
    if not imported:
        if engine is None:
            raise ValueError("no prepared Godot import cache; select the pinned engine for a private source import")
        imported, preparation = _checked_snapshot_import(directory, destination, frozen, engine, engine_files or {str(engine): file_hash(engine)})
    receipt = dict(format=SNAPSHOT_FORMAT, root=str(destination), files=frozen, imports=imported,
                   imported_digest=hashlib.sha256(json.dumps(imported, sort_keys=True).encode()).hexdigest(),
                   links=False, project_mutated=False,
                   consistency="per-file verified copy; not an atomic filesystem or Git-commit snapshot",
                   source_digest=hashlib.sha256(json.dumps(frozen, sort_keys=True).encode()).hexdigest(),
                   import_preparation=preparation)
    write_json(directory / "snapshot.json", receipt)
    return receipt


def _frozen_paths(receipt: dict) -> tuple[Path, dict]:
    """Validate the receipt shape and return its root with every path checked against that root."""
    if receipt.get("format") != SNAPSHOT_FORMAT or not isinstance(receipt.get("files"), dict) or not isinstance(receipt.get("imports"), dict):
        raise ValueError("unsupported snapshot receipt")
    root = Path(receipt.get("root", ""))
    if root.is_absolute() and not root.exists() and "app/project.godot" in receipt["files"]:
        raise ValueError(f"frozen source {root} no longer exists (pruned by godtest clean or cache make-room); start a fresh run or suite")
    if not root.is_absolute() or not root.is_dir() or "app/project.godot" not in receipt["files"]:
        raise ValueError("snapshot must identify a complete existing source project")
    resolved_root = root.resolve()
    entries = {}
    for relative, expected in {**receipt["files"], **receipt["imports"]}.items():
        if not isinstance(relative, str) or "\\" in relative or Path(relative).is_absolute() or ".." in Path(relative).parts or not isinstance(expected, str) or len(expected) != 64 or any(c not in "0123456789abcdef" for c in expected):
            raise ValueError("invalid snapshot path or digest")
        path = root / relative
        if not path.resolve().is_relative_to(resolved_root):
            raise ValueError("snapshot path escaped its root")
        entries[relative] = (path, expected)
    return root, entries


def check_frozen(receipt: dict) -> list[str]:
    """Hash every frozen file; the list of changed, missing or linked entries."""
    _, entries = _frozen_paths(receipt)
    changed = []
    for relative, (path, expected) in entries.items():
        if not path.is_file() or path.is_symlink() or file_hash(path) != expected:
            changed.append(relative)
    return changed


def check_receipt_digests(receipt: dict) -> None:
    """Refuse a receipt whose recorded digests do not describe its own file lists."""
    for section, digest_name in (("files", "source_digest"), ("imports", "imported_digest")):
        values = receipt.get(section)
        if not isinstance(values, dict) or not values or receipt.get(digest_name) != hashlib.sha256(json.dumps(values, sort_keys=True).encode()).hexdigest():
            raise ValueError(f"snapshot receipt {digest_name} does not match its frozen {section}")


def _file_stat(path: Path) -> list | None:
    try:
        info = os.lstat(path)
    except OSError:
        return None
    if not stat_module.S_ISREG(info.st_mode):
        return None
    return [info.st_size, info.st_mtime_ns]


def snapshot_stats(receipt: dict) -> dict:
    """Size and mtime of every frozen file, recorded right after the hashes were verified."""
    _, entries = _frozen_paths(receipt)
    return {relative: _file_stat(path) for relative, (path, _) in entries.items()}


def stats_path(receipt: dict) -> Path:
    return Path(receipt["root"]).parent / "snapshot-stats.json"


def verify_frozen(receipt: dict) -> dict:
    """Cheap stat verification against the recorded stats, falling back to hashing.

    Equal size and mtime for every file means the frozen copy was not rewritten
    since its hashes were verified; any difference triggers the full hash check,
    and a file the receipt does not describe fails the check. A copy without
    recorded stats (run-local or macOS launch copies) is always hashed.
    """
    path = stats_path(receipt)
    if not path.is_file():
        # A run-local or launch copy without recorded stats keeps the full hash check.
        return {"method": "hash", "changed": check_frozen(receipt), "files": len(receipt.get("files", {})) + len(receipt.get("imports", {}))}
    root, entries = _frozen_paths(receipt)
    added = _added_files(root, entries)
    try:
        recorded = read_json(path)
    except (OSError, ValueError, UnicodeError):
        recorded = None
    if isinstance(recorded, dict) and set(recorded) == set(entries) \
            and all(value is not None and value == _file_stat(entries[relative][0]) for relative, value in recorded.items()):
        return {"method": "stat", "changed": added, "files": len(entries)}
    changed = check_frozen(receipt) + added
    if not changed:
        with contextlib.suppress(OSError, ValueError):
            write_json(path, snapshot_stats(receipt))  # proven again; later checks can trust the stats
    return {"method": "hash", "changed": changed, "files": len(entries)}


def _added_files(root: Path, entries: dict, limit: int = 12) -> list[str]:
    """Files written into the frozen tree that no receipt entry describes; the shared copy must stay pristine."""
    added = []
    for folder, _, files in os.walk(root, followlinks=False):
        for name in files:
            relative = (Path(folder) / name).relative_to(root).as_posix()
            if relative not in entries:
                added.append("added: " + relative)
                if len(added) >= limit:
                    return added
    return added


def imports_fingerprint() -> str:
    """Stat fingerprint of the live import cache; a re-import changes it without hashing gigabytes."""
    cache = ROOT / "app/.godot"
    try:
        files = _cache_files(cache)
    except ValueError:
        files = []
    stats = {path.relative_to(ROOT).as_posix(): _file_stat(path) for path in files}
    return hashlib.sha256(json.dumps(stats, sort_keys=True).encode()).hexdigest()


def snapshot_key(identity: dict, engine_files: dict, imports: str | None = None) -> str:
    """Content key of a snapshot: the frozen source identity, the live imports and the engine."""
    source_digest = hashlib.sha256(json.dumps(identity["files"], sort_keys=True).encode()).hexdigest()
    engine_digest = hashlib.sha256(json.dumps(sorted(engine_files.values())).encode()).hexdigest()
    imports = imports if imports is not None else imports_fingerprint()
    return f"{source_digest[:20]}-{imports[:8]}-{engine_digest[:8]}"


def _pid_alive(pid) -> bool:
    if not isinstance(pid, int) or pid <= 0:
        return False
    if os.name == "nt":
        try:
            return bool(_bridge().alive(pid))
        except Exception:
            return True  # unknown liveness keeps the lease
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except OSError:
        return True
    return True


def lease_snapshot(entry: Path, run_dir: Path) -> Path | None:
    """Mark a cache entry as in use by this process so pruning leaves it alone."""
    if not (entry / "snapshot.json").is_file():
        return None
    leases = entry / "leases"
    leases.mkdir(exist_ok=True)
    lease = leases / f"{os.getpid()}-{uuid.uuid4().hex[:8]}.json"
    write_json(lease, {"pid": os.getpid(), "run_dir": str(run_dir), "since": time.time()})
    return lease


def release_lease(lease: Path | None) -> None:
    if lease is not None:
        with contextlib.suppress(OSError):
            lease.unlink()


def live_leases(entry: Path) -> list[dict]:
    """Leases whose owning process still exists; dead leases are removed."""
    live = []
    leases = entry / "leases"
    if not leases.is_dir():
        return live
    for lease in leases.glob("*.json"):
        try:
            record = read_json(lease, 65536)
        except (OSError, ValueError, UnicodeError):
            record = {}
        if _pid_alive(record.get("pid")):
            live.append({**record, "path": str(lease)})
        else:
            with contextlib.suppress(OSError):
                lease.unlink()
    return live


def list_snapshots(cache_root: Path) -> list[dict]:
    """Cache entries, most recently used first, with their size and live leases."""
    entries = []
    if not cache_root.is_dir():
        return entries
    for child in cache_root.iterdir():
        if not child.is_dir() or _is_link(child):
            continue
        receipt = child / "snapshot.json"
        try:
            size = sum(item.stat().st_size for item in (child / "source").rglob("*") if item.is_file()) if (child / "source").is_dir() else 0
            entries.append({"path": str(child), "key": child.name, "complete": receipt.is_file(), "used": child.stat().st_mtime,
                            "bytes": size, "partial": ".tmp-" in child.name, "leases": len(live_leases(child))})
        except OSError:
            entries.append({"path": str(child), "key": child.name, "complete": False, "used": 0, "bytes": 0, "partial": True, "leases": 0})
    entries.sort(key=lambda item: item["used"], reverse=True)
    return entries


def prune_snapshots(cache_root: Path, keep: int = SNAPSHOT_KEEP, *, dry_run: bool = False, recent_s: float = 0.0,
                    free_bytes: int = 0) -> list[dict]:
    """Remove unleased entries: complete ones beyond the newest `keep`, partial ones older than
    `recent_s`, then the oldest remaining until `free_bytes` are available on the cache volume."""
    removed, kept, now = [], 0, time.time()
    entries = list_snapshots(cache_root)
    remaining = []

    def remove(entry):
        if not dry_run:
            try:
                shutil.rmtree(entry["path"])
            except OSError as error:
                entry["error"] = f"{type(error).__name__}: {error}"
        removed.append(entry)

    for entry in entries:
        if entry["leases"]:
            continue
        if entry["partial"] or not entry["complete"]:
            # In-progress or broken work: only reap it once it has clearly been abandoned.
            if now - entry["used"] < max(recent_s, SNAPSHOT_RECENT_S):
                continue
        else:
            kept += 1
            if kept <= max(0, keep) or now - entry["used"] < recent_s:
                remaining.append(entry)
                continue
        remove(entry)
    if free_bytes and cache_root.is_dir():
        for entry in reversed(remaining):  # oldest complete, unleased entries first
            if shutil.disk_usage(cache_root).free >= free_bytes:
                break
            remove(entry)
    return removed


def prune_runs(root: Path, older_than_days: float, *, dry_run: bool = False) -> list[dict]:
    """Remove retained runs and suites directly under `root` last modified before the cutoff."""
    removed, cutoff = [], time.time() - older_than_days * 86400.0
    if not root.is_dir():
        return removed
    for child in sorted(root.iterdir()):
        if not child.is_dir() or _is_link(child) or child.name == "snapshots":
            continue
        if not ((child / "manifest.requested.json").is_file() or (child / "suite.json").is_file()):
            continue
        modified = child.stat().st_mtime
        if modified >= cutoff:
            continue
        if not dry_run:
            shutil.rmtree(child)
        removed.append({"path": str(child), "modified": modified})
    return removed


def acquire_snapshot(run_dir: Path, identity: dict, *, engine: Path, engine_files: dict, fresh: bool = False,
                     cache_root: Path | None = None) -> tuple[dict, dict]:
    """Reuse the verified cache entry for this source, imports and engine, or freeze a new one.

    Entries live under `<output root>/snapshots/<key>`; a run keeps only its
    `snapshot.json`. A reused entry is leased first, then stat-verified against
    the stats recorded when its hashes were last proven, with a hash check
    whenever stats differ. A new copy is completed, verified and leased in a
    staging directory before one rename publishes it; a leased entry is never
    removed, so a concurrent run keeps its private copy instead.
    """
    cache_root = cache_root if cache_root is not None else default_output_root() / "snapshots"
    key = snapshot_key(identity, engine_files)
    entry = cache_root / key
    reuse = {"cache_entry": str(entry), "key": key, "reused": False, "verification": None}
    if not fresh and (entry / "snapshot.json").is_file() and not _is_link(entry):
        lease = lease_snapshot(entry, run_dir)
        try:
            receipt = read_json(entry / "snapshot.json")
            check_receipt_digests(receipt)
            if Path(receipt.get("root", "")) != entry / "source" or set(receipt["files"]) != set(identity["files"]) \
                    or any(receipt["files"][name] != digest for name, digest in identity["files"].items()):
                raise ValueError("cache entry does not describe the current source identity")
            verification = verify_frozen(receipt)
        except (OSError, ValueError, UnicodeError) as error:
            verification = {"method": "receipt", "changed": [f"{type(error).__name__}: {error}"]}
        if not verification["changed"]:
            print(f"  reusing verified snapshot ({verification['method']} check, {verification['files']} files): {entry}", flush=True)
            with contextlib.suppress(OSError):
                os.utime(entry)
            write_json(run_dir / "snapshot.json", receipt)
            return receipt, {**reuse, "reused": True, "verification": verification["method"], "lease": _lease_text(lease)}
        release_lease(lease)
        print(f"  stale snapshot {entry.name}: {_brief(verification['changed'][:3])}", flush=True)
        _remove_unleased(entry, "stale")
    elif entry.exists() and not fresh:
        _remove_unleased(entry, "incomplete")
    cache_root.mkdir(parents=True, exist_ok=True)
    needed = snapshot_bytes(identity) + SNAPSHOT_RESERVE_BYTES
    pruned = prune_snapshots(cache_root, SNAPSHOT_KEEP, recent_s=SNAPSHOT_RECENT_S, free_bytes=needed)
    if pruned:
        print(f"  pruned {len(pruned)} unused snapshot(s) ({sum(item['bytes'] for item in pruned) / 1e9:.1f} GB) to keep the newest {SNAPSHOT_KEEP} and make room", flush=True)
    staging = cache_root / f"{key}.tmp-{uuid.uuid4().hex[:8]}"
    staging.mkdir(exist_ok=False)
    print(f"  freezing current source and imports into {entry}", flush=True)
    try:
        receipt = freeze_inputs(staging, identity, engine=engine, engine_files=engine_files)
        # Publish a complete entry: stats and the final receipt (naming the published root)
        # plus this run's lease all move with the single rename.
        write_json(staging / "snapshot-stats.json", snapshot_stats(receipt))
        receipt["root"] = str(entry / "source")
        write_json(staging / "snapshot.json", receipt)
        lease = lease_snapshot(staging, run_dir)
        if fresh:
            _remove_unleased(entry, "replaced")
        published = _publish(staging, entry)
        if published is not entry:
            print(f"  keeping this run's private copy at {published}: {entry.name} is held by another run", flush=True)
            receipt["root"] = str(published / "source")
            write_json(published / "snapshot.json", receipt)
            entry = published
        lease = entry / "leases" / lease.name
    except BaseException:
        shutil.rmtree(staging, ignore_errors=True)
        raise
    write_json(run_dir / "snapshot.json", receipt)
    return receipt, {**reuse, "cache_entry": str(entry), "verification": "frozen", "lease": _lease_text(lease)}


def _remove_unleased(entry: Path, why: str) -> bool:
    """Remove a cache entry unless a running God Test leases it."""
    if not entry.exists():
        return True
    if live_leases(entry):
        print(f"  keeping {why} snapshot {entry.name}: in use by another running God Test", flush=True)
        return False
    shutil.rmtree(entry)
    return True


def _publish(staging: Path, entry: Path, attempts: int = 5) -> Path:
    """Rename the staged copy to its key; the loser of a same-key race keeps its staging copy."""
    for attempt in range(attempts):
        try:
            staging.rename(entry)
            return entry
        except FileExistsError:
            return staging
        except OSError as error:
            if getattr(error, "errno", None) in (errno.ENOTEMPTY, errno.EEXIST):
                return staging
            if attempt + 1 == attempts:
                print(f"  cannot publish snapshot {entry.name} ({type(error).__name__}: {error}); keeping the private copy", flush=True)
                return staging
            time.sleep(0.2 * (attempt + 1))  # a scanner or indexer may hold the fresh tree briefly on Windows
    return staging


def _lease_text(lease: Path | None) -> str | None:
    return str(lease) if lease is not None else None


NATIVE_INSTALLS = {"win32": ("windows", "build-receipt-windows.json", "openrc_native_kernel.dll"),
                   "linux": ("linux", "build-receipt.json", "libopenrc_native_kernel.so")}


def _engine_executable(engine: Path) -> Path:
    for suffix in ("_console.exe", ".console.exe"):
        if engine.name.lower().endswith(suffix):
            return engine.with_name(engine.name[:-len(suffix)] + ".exe")
    return engine


def native_install_problem(source_root: Path, host_platform: str | None = None, engine: Path | None = None) -> str:
    """Early hint for a stale native install; not a qualification.

    native_stage.gd refuses the kernel when the engine, binary or any mirrored
    source's raw bytes differ from its receipt, and the flight then silently uses
    the GDScript reference. This repeats only those cheap byte checks; the runtime
    backend receipt stays authoritative. macOS adds a separate world-domain pin,
    so only the runtime check applies there.
    """
    install = NATIVE_INSTALLS.get(host_platform or sys.platform)
    if install is None:
        return ""
    name, receipt_name, binary_name = install
    kernel = source_root / "app/native/kernel"
    try:
        entry = json.loads((kernel / receipt_name).read_text(encoding="utf-8"))["platforms"][name]
        mirrored, binary_sha256, engine_sha256 = entry["mirrored_sources"], entry["binary_sha256"], entry["engine_sha256"]
        if not isinstance(mirrored, dict) or not mirrored:
            raise ValueError("empty mirrored sources")
    except (OSError, ValueError, KeyError, TypeError):
        return f"no readable installed native kernel receipt app/native/kernel/{receipt_name}"
    if not (kernel / binary_name).is_file() or file_hash(kernel / binary_name) != binary_sha256:
        return f"installed native binary does not match app/native/kernel/{receipt_name}"
    if engine is not None:
        # The console wrapper starts the GUI executable that the receipt binds.
        executable = _engine_executable(engine)
        if not executable.is_file() or file_hash(executable) != engine_sha256:
            return f"native kernel was verified with another Godot executable than {executable.name}"
    changed = sorted(relative for relative, expected in mirrored.items()
                     if not (source_root / relative).is_file() or file_hash(source_root / relative) != expected)
    if changed:
        return f"{len(changed)} mirrored physics source(s) changed since the native build: " + ", ".join(changed[:6])
    return ""


def _bridge():
    spec = importlib.util.spec_from_file_location("godtest_debugctl", ROOT / "tools/debug/debugctl.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


@contextlib.contextmanager
def environment(values: dict):
    previous = {key: os.environ.get(key) for key in values}
    try:
        for key, value in values.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = str(value)
        yield
    finally:
        for key, value in previous.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value


def _call(function, arguments) -> tuple[int, dict]:
    captured, errors = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(captured), contextlib.redirect_stderr(errors):
        status = function(arguments)
    lines = captured.getvalue().splitlines()
    result = {}
    for line in reversed(lines):
        try:
            parsed = json.loads(line)
        except ValueError:
            continue
        if isinstance(parsed, dict):
            result = parsed
            break
    if not result:
        result = {"detail": captured.getvalue()[-4000:]}
    # debugctl explains refusals (port in use, no display, readiness timeout) on stderr.
    if errors.getvalue().strip():
        result["stderr"] = errors.getvalue()[-4000:]
    return status, result


def rendering_options(manifest: dict, host_platform: str | None = None) -> dict:
    """Resolve this workload's renderer; actual values are checked after launch."""
    host_platform = host_platform or sys.platform
    method = manifest.get("rendering_method")
    driver = manifest.get("rendering_driver")
    if method == "auto":
        method = "mobile" if host_platform == "darwin" else "forward_plus"
    if driver == "auto":
        driver = "opengl3" if method == "gl_compatibility" else "metal" if host_platform == "darwin" else "vulkan"
    if method == "gl_compatibility" and driver not in (None, "opengl3"):
        raise ValueError("Compatibility requires the OpenGL driver")
    if method in ("mobile", "forward_plus") and driver == "opengl3":
        raise ValueError("Mobile/Forward+ require Vulkan, Metal or D3D12")
    if driver == "metal" and host_platform != "darwin":
        raise ValueError("Metal requires macOS")
    if driver == "d3d12" and host_platform != "win32":
        raise ValueError("D3D12 requires Windows")
    return {key: value for key, value in (("rendering_method", method), ("rendering_driver", driver)) if value}


def audio_output(host_platform: str | None = None, sound_dir: Path = Path("/dev/snd")) -> dict:
    """Use Godot's Dummy driver on Linux hosts without a usable ALSA playback device.

    The Dummy driver still mixes every bus at real-time pace; only the output is absent. A `pcm null`
    ALSA default never blocks instead, so Godot's mix thread spins at a full core while holding the
    AudioServer lock: on the 2026-11-22 UHD 630 hosts Home -> flight took 13.6-19.0 s against 6.5 s.
    Containers can show the host's /proc/asound/cards without any /dev/snd node, so check the nodes.
    """
    host_platform = host_platform or sys.platform
    if not host_platform.startswith("linux"):
        return {"driver": "platform_default"}
    try:
        playback = [node for node in sound_dir.glob("pcmC*D*p") if os.access(node, os.R_OK | os.W_OK)]
    except OSError:
        playback = []
    if playback:
        return {"driver": "platform_default"}
    return {"driver": "dummy", "reason": "no accessible ALSA playback device"}


def campaign_host_identity() -> dict:
    """Reuse the queue's OS identities, retaining only domain-separated hashes."""
    from tools.testqueue.processes import host_identity
    identity = host_identity()
    return {"format": "openrc-godtest-host-v1",
            **{key + "_sha256": hashlib.sha256(("openrc-godtest-" + key + ":" + identity[key]).encode()).hexdigest()
               for key in ("host", "boot")},
            "scope": "OS installation and boot; cloned machine IDs cannot distinguish physical hosts"}


def run(manifest: dict, output: Path | None = None, *, godot: str | None = None, resources: bool = False, snapshot: dict | None = None,
        fresh_snapshot: bool = False) -> tuple[Path, dict]:
    from tools.testqueue.common import enabled, inherited
    if enabled() and not inherited("rendered"):
        raise ValueError("GOD TEST on an enrolled host requires the admitted godtest.py CLI or inherited attempt")
    validate(manifest)
    render_options = rendering_options(manifest)
    if manifest.get("require_native") and not manifest["headless"] and manifest["aircraft"] not in (*CARS, *BOATS):
        # Fail before creating, freezing or launching, not after a reference-backend flight.
        stale = native_install_problem(Path(snapshot["root"]) if snapshot else ROOT,
                                       engine=Path(godot or _bridge().godot()).resolve())
        if stale:
            raise ValueError(f"rendered workload requires actual native physics: {stale}; requalify and install the native kernel first (research/native-kernel/README.md)")
    identify = manifest.get("monitor_hardware") or any(key in manifest for key in SHADOW_CHOICES)
    host_identity = campaign_host_identity() if identify else None
    resources = resources or manifest.get("monitor_hardware", False)
    if resources:
        # Fail before freezing/launching when the existing pinned CPU backend is missing.
        from tools.godot.resource_samples import load_backend
        load_backend()
    path = (output or default_output_root() / f"{manifest['id']}-{time.strftime('%Y%m%d-%H%M%S')}-{uuid.uuid4().hex[:8]}").resolve()
    if path.exists():
        raise ValueError(f"output must be new: {path}")
    path.mkdir(parents=True)
    print(f"  output: {path}", flush=True)
    print(f"  engine log: {path / 'bridge/engine.log'}", flush=True)
    requested = dict(manifest)
    manifest = dict(manifest, output_dir=str(path))
    validate(manifest, resolved=True)
    write_json(path / "manifest.requested.json", requested)
    print("  identifying current source inputs", flush=True)
    before = source_identity()
    write_json(path / "identity.before.json", before)
    if before.get("excluded_or_missing"):
        raise ValueError("required snapshot inputs are missing or linked: " + ", ".join(before["excluded_or_missing"][:12]) + "; restore the declared authoring inputs in a sparse checkout before running")
    bridge = _bridge()
    engine_path = Path(godot).resolve() if godot else Path(bridge.godot()).resolve()
    if not engine_path.is_file():
        raise ValueError(f"engine not found: {engine_path}")
    engine_files = {str(engine_path): file_hash(engine_path)}
    direct = _engine_executable(engine_path)
    if direct != engine_path and direct.is_file():
        engine_files[str(direct)] = file_hash(direct)
    if snapshot is None:
        snapshot, snapshot_reuse = acquire_snapshot(path, before, engine=engine_path, engine_files=engine_files, fresh=fresh_snapshot)
    else:
        print("  verifying shared frozen suite inputs", flush=True)
        check_receipt_digests(snapshot)
        verification = verify_frozen(snapshot)
        if verification["changed"]:
            raise ValueError("shared suite inputs changed: " + ", ".join(verification["changed"][:12]))
        write_json(path / "snapshot.json", snapshot)
        snapshot_reuse = {"cache_entry": str(Path(snapshot["root"]).parent), "reused": True, "verification": verification["method"], "shared": True,
                          "lease": _lease_text(lease_snapshot(Path(snapshot["root"]).parent, path))}
    launch_snapshot = snapshot
    try:
        if sys.platform == "darwin":
            from tools.godtest.isolation import prepare_macos_launch
            launch_snapshot = prepare_macos_launch(snapshot, path)
            isolation = launch_snapshot["profile_isolation"]
            manifest.update(isolated_user_dir=isolation["user_dir"], isolated_project_name=isolation["project_name"])
            write_json(path / "launch-snapshot.json", launch_snapshot)
        validate(manifest, resolved=True)
        write_json(path / "manifest.resolved.json", manifest)
    except BaseException:
        release_lease(Path(snapshot_reuse["lease"]) if snapshot_reuse.get("lease") else None)
        raise
    launcher = ["--app", str(Path(launch_snapshot["root"]) / "app"), "--out", str(path / "bridge"), "--profile", str(path / "profile"), "--resolution", f"{manifest['resolution'][0]}x{manifest['resolution'][1]}", "--timeout", str(min(180, manifest["timeout_s"]))]
    for key, value in render_options.items():
        launcher += ["--" + key.replace("_", "-"), value]
    if "render_thread" in manifest:
        launcher += ["--render-thread", manifest["render_thread"]]
    if manifest["headless"]:
        launcher.append("--headless")
    audio = {"driver": "dummy", "reason": "headless"} if manifest["headless"] else audio_output()
    if audio["driver"] == "dummy" and not manifest["headless"]:
        launcher.append("--mute")  # debugctl: Godot's Dummy audio driver (still mixes in real time)
    if "dynamic_resolution_fps" in manifest:
        launcher += ["--", "--experimental-dynamic-resolution"]
    capture = {"state": "starting", "launch_to_bridge_s": None, "failure": "", "shutdown": {}, "host": dict(platform=platform.platform(), machine=platform.machine()), "resource_scope": "owner-bracketed process observation after bridge readiness; startup and setup before observer construction are excluded"}
    capture["resource_sampling"] = resources
    capture["gpu_sampling"] = resources
    if host_identity is not None:
        capture["host_identity"] = host_identity
    if resources:
        capture["resource_sampler_source_sha256"] = RESOURCE_SAMPLER_SOURCE_SHA256
    capture["rendering_requested"] = render_options
    if "render_thread" in manifest:
        capture["render_thread_requested"] = manifest["render_thread"]
    capture["audio_output"] = audio
    capture["profile_isolation"] = launch_snapshot.get("profile_isolation", {"kind": "run_directory"})
    capture["snapshot"] = snapshot_reuse
    capture["orchestrator_sources"] = ORCHESTRATOR_SOURCES
    watch_requested = manifest.get("watch_frames", False)
    capture["frame_watch"] = {"requested": watch_requested, "status": "not_started" if watch_requested else "not_requested"}
    sampler = None
    gpu_sampler = None
    monitor = None
    launch = {}
    launched = False
    timed_out = False
    interrupted = False
    capture["engine_files"] = engine_files
    capture["engine_command_verified"] = False
    launch_began = time.monotonic()
    child_env = {"OPENRC_GODTEST_CONFIG": str(path / "manifest.resolved.json"), "OPENRC_SCENE_DETAIL": manifest["scene_detail"], "OPENRC_DEBUG_BRIDGE": None, "OPENRC_DIAGNOSTIC_CAPTURE_ID": path.name, "OPENRC_GODOT": str(engine_path)}
    child_env["OPENRC_GODTEST_RENDER_THREAD_TRIAL"] = "1" if "render_thread" in manifest else None
    try:
        print("  launching application and waiting for debug bridge", flush=True)
        with environment(child_env):
            status, launch = _call(bridge.launch, launcher)
        capture["launch_to_bridge_s"] = time.monotonic() - launch_began
        if status == 130:
            raise KeyboardInterrupt
        if status or not launch.get("ok"):
            raise RuntimeError(f"launcher refused: {launch}")
        launched = True
        bridge_ready_at = time.monotonic()
        print(f"  debug bridge ready after {capture['launch_to_bridge_s']:.1f} s", flush=True)
        capture["launch"] = {key: value for key, value in launch.items() if key not in ("token", "use")}
        session = bridge.session_for(int(launch["port"]))
        command = session.get("command", [])
        capture["command"] = command
        capture["engine_command_verified"] = isinstance(command, list) and any(
            isinstance(arg, str) and os.path.normcase(arg) == os.path.normcase(str(engine_path)) for arg in command)
        if not capture["engine_command_verified"]:
            raise RuntimeError("launched command does not identify the pinned engine executable")
        if watch_requested:
            from tools.godtest.frame_monitor import FrameMonitor
            monitor = FrameMonitor(bridge, int(launch["port"]), path, timeout_s=manifest["timeout_s"])
            monitor.start()
        if resources:
            from tools.godot.resource_samples import ResourceSampler
            from tools.godtest.hardware import GpuSampler
            capture["monitoring_started_perf_counter_s"] = time.perf_counter()
            capture["resource_observation"] = {
                "clock_domain": "python_perf_counter", "interval_seconds": 1, "max_samples": 4000,
                "start_requested_usec": round(capture["monitoring_started_perf_counter_s"] * 1_000_000)}
            sampler = ResourceSampler(int(launch["pid"]), interval=1, max_samples=4000, include_threads=True)
            sampler.poll(force=True)
            capture["resource_observation"]["start_returned_usec"] = round(time.perf_counter() * 1_000_000)
            capture["gpu_observation"] = {
                "clock_domain": "python_perf_counter", "interval_seconds": 1, "max_samples": 4000,
                "start_requested_usec": time.perf_counter_ns() // 1000}
            gpu_sampler = GpuSampler(interval=1, max_samples=4000)
            gpu_sampler.start()
            capture["gpu_observation"]["start_returned_usec"] = time.perf_counter_ns() // 1000
        # The driver measures its own deadline from its start, which precedes bridge
        # readiness, so it always fires first; this outer bound only catches a lost process.
        deadline = max(launch_began + float(manifest["timeout_s"]) + 10, bridge_ready_at + float(manifest["timeout_s"]) + 15)
        last_phase = None
        last_notice = time.monotonic()
        next_progress_poll = 0.0
        heartbeat = {"elapsed": None, "at": bridge_ready_at, "seen": False}
        fail_fast = bool(manifest.get("fail_fast", False))
        live_log = _LiveLog(path / "bridge/engine.log")
        while not (path / "runtime.json").exists():
            if monitor:
                monitor_failure = monitor.early_failure()
                if monitor_failure:
                    raise RuntimeError("frame watch stopped early: " + monitor_failure)
            if not bridge.alive(launch["pid"]):
                raise RuntimeError("application exited before final runtime report")
            if time.monotonic() > deadline:
                timed_out = True
                raise TimeoutError("scenario wall deadline expired")
            if sampler:
                sampler.poll()
            now = time.monotonic()
            if heartbeat["seen"] and now - heartbeat["at"] > HEARTBEAT_STALL_S:
                raise RuntimeError(f"driver heartbeat stalled for {now - heartbeat['at']:.0f} s during "
                                   f"{_brief(last_phase[1] if last_phase else 'startup')}; the main thread hung or the observer stopped")
            if not heartbeat["seen"] and now - bridge_ready_at > FIRST_HEARTBEAT_S:
                raise RuntimeError(f"no driver progress within {FIRST_HEARTBEAT_S:.0f} s of bridge readiness; "
                                   f"the benchmark observer did not start; see {live_log.path}")
            if now >= next_progress_poll:
                next_progress_poll = now + 1.0
                try:
                    progress = read_json(path / "progress.json", 65536)
                    if progress.get("elapsed_s") != heartbeat["elapsed"]:
                        heartbeat.update(elapsed=progress.get("elapsed_s"), at=now, seen=True)
                    phase = (progress.get("cycle"), progress.get("phase"), progress.get("state"), progress.get("reason"))
                    if phase != last_phase:
                        detail = f"cycle {_brief(phase[0])}, phase {_brief(phase[1] or 'finishing')}, state {_brief(phase[2] or 'unknown')}"
                        if phase[3]:
                            detail += f", reason: {_brief(phase[3])}"
                        print(f"  {detail} ({now - launch_began:.0f} s)", flush=True)
                        last_phase = phase
                        last_notice = now
                except (OSError, ValueError, UnicodeError):
                    # Progress is advisory. A replacement may be busy, absent or
                    # incomplete while the separate final report is published.
                    capture["progress_read_retries"] = capture.get("progress_read_retries", 0) + 1
            # After the progress poll so a diagnostic is attributed to the phase it interrupted.
            if now - launch_began > 2:
                while True:
                    diagnostic = live_log.poll()
                    if not diagnostic:
                        break
                    _note_engine_error(capture, diagnostic, last_phase, now - launch_began, fail_fast)
                    if fail_fast:
                        raise RuntimeError(f"engine {diagnostic['kind']} at log line {diagnostic['line']}: "
                                           f"{diagnostic['message']}; see {live_log.path}")
            if now - last_notice >= 15:
                detail = f"cycle {_brief(last_phase[0])}, phase {_brief(last_phase[1] or 'finishing')}" if last_phase else "waiting for scenario progress"
                print(f"  {detail} ({now - launch_began:.0f} s elapsed)", flush=True)
                last_notice = now
            time.sleep(0.2)
        capture["state"] = "runtime_finished"
        print("  scenario finished; collecting final evidence", flush=True)
    except (OSError, RuntimeError, ValueError, TimeoutError, KeyboardInterrupt) as error:
        interrupted = isinstance(error, KeyboardInterrupt)
        capture["failure"] = f"{type(error).__name__}: {error or 'cancelled'}"
        capture["state"] = "timeout" if timed_out else "cancelled" if interrupted else "failed"
        print(f"  {capture['failure']}; output: {path}", flush=True)
    finally:
        if sampler:
            try:
                capture["resource_observation"]["stop_requested_usec"] = round(time.perf_counter() * 1_000_000)
                resource_result = sampler.finish()
                capture["resource_observation"]["finish_returned_usec"] = round(time.perf_counter() * 1_000_000)
                write_json(path / "resources.json", resource_result)
                capture["resources_sha256"] = file_hash(path / "resources.json")
            except Exception as error:
                capture["resource_error"] = f"{type(error).__name__}: {error}"
        if resources:
            try:
                capture["resource_sampler_source_changed"] = file_hash(ROOT / "tools/godot/resource_samples.py") != RESOURCE_SAMPLER_SOURCE_SHA256
            except OSError:
                capture["resource_sampler_source_changed"] = None
        if gpu_sampler:
            try:
                capture["gpu_observation"]["stop_requested_usec"] = time.perf_counter_ns() // 1000
                gpu_result = gpu_sampler.stop()
                capture["gpu_observation"]["finish_returned_usec"] = time.perf_counter_ns() // 1000
                write_json(path / "gpu.json", gpu_result)
                capture["gpu_sha256"] = file_hash(path / "gpu.json")
            except Exception as error:
                capture["gpu_error"] = f"{type(error).__name__}: {error}"
        if monitor:
            try:
                capture["frame_watch"] = monitor.stop()
            except Exception as error:
                capture["frame_watch"] = {"requested": True, "status": "incomplete",
                                          "error": f"monitor cleanup: {type(error).__name__}: {error}"}
        elif watch_requested:
            capture["frame_watch"] = {"requested": True, "status": "incomplete",
                                      "error": "frame watch did not start"}
        if watch_requested and capture["frame_watch"].get("status") != "complete" and not capture["failure"]:
            capture["failure"] = "frame watch incomplete: " + str(capture["frame_watch"].get("error"))
            capture["state"] = "failed"
        if launched:
            print("  stopping owned application", flush=True)
            with environment({"OPENRC_DEBUG_BRIDGE": launch["port"]}):
                status, stopped = _call(bridge.stop, [])
                if not stopped.get("stopped"):
                    # Only an unstopped process justifies force; a crash report from the first
                    # attempt (exit code, signal, script stack) is the evidence and must survive.
                    forced_status, forced = _call(bridge.stop, ["--force"])
                    stopped = dict(forced, first_attempt=dict(stopped, command_status=status))
                    status = forced_status
                capture["shutdown"] = dict(stopped, command_status=status)
                if stopped.get("crash"):
                    print(f"  engine crashed: {_brief(stopped['crash'].get('reason', stopped['crash']))}", flush=True)
        if monitor and monitor.thread.is_alive():
            # A socket should have a bounded timeout; tearing down its bridge also
            # unblocks it if the initial join deadline was exceeded.
            monitor.thread.join(3.0)
            capture["frame_watch"]["thread_alive_after_shutdown"] = monitor.thread.is_alive()
        capture["elapsed_wall_s"] = time.monotonic() - launch_began
        log = path / "bridge/engine.log"
        if log.is_file():
            try:
                capture["log"] = inspect_log(log, ["GOD_TEST_FINISHED"], max_chars=LOG_SCAN_LIMIT)
                errors = [item for item in capture["log"]["diagnostics"] if item["severity"] == "error"]
                if errors:
                    first = errors[0]
                    print(f"  engine {first['kind']} at log line {first['line']}: {_brief(first['message'])}; see {log}", flush=True)
                elif capture["log"]["counts"]["error"]:
                    print(f"  engine reported {capture['log']['counts']['error']} error(s); see {log}", flush=True)
            except (OSError, ValueError) as error:
                capture["log_error"] = f"{type(error).__name__}: {error}"
                if not capture["failure"]:
                    capture["failure"] = "final engine log inspection failed: " + capture["log_error"]
                    capture["state"] = "failed"
                print(f"  final engine log inspection failed: {capture['log_error']}; see {log}", flush=True)
            # A display server lost mid-suite is an infrastructure fault, not an engine crash (GOD-14i).
            # Only a process that is gone qualifies: a driver fallback logs the same words and keeps running.
            gone = bool((capture.get("shutdown") or {}).get("crash")) or any(text in str(capture.get("failure") or "") for text in PROCESS_GONE)
            if capture["state"] != "runtime_finished" and gone:
                try:
                    lost = display_loss(log)
                except (OSError, ValueError):
                    lost = None
                if lost:
                    capture["infrastructure"] = lost
                    print(f"  display server lost at log line {lost['line']}: {lost['evidence']}", flush=True)
        print("  verifying final source and engine evidence", flush=True)
        try:
            after = source_identity()
            write_json(path / "identity.after.json", after)
            capture["working_tree_changed"] = before["digest"] != after["digest"]
            final = verify_frozen(snapshot)
            capture["changed_frozen_files"] = final["changed"]
            capture["final_verification"] = final["method"]
            if launch_snapshot is not snapshot:
                capture["changed_launch_files"] = check_frozen(launch_snapshot)
                capture["changed_frozen_files"] += ["mac-source/" + name for name in capture["changed_launch_files"]]
            capture["source_changed"] = bool(capture["changed_frozen_files"])
            changed_engine = []
            for name, digest in capture["engine_files"].items():
                try:
                    if file_hash(Path(name)) != digest:
                        changed_engine.append(name)
                except OSError:
                    changed_engine.append(name)
            capture["engine_files_changed"] = changed_engine
        except (Exception, KeyboardInterrupt) as error:
            # The receipt must still record the run; unverified identity fails closed.
            interrupted = interrupted or isinstance(error, KeyboardInterrupt)
            capture["final_verification_error"] = f"{type(error).__name__}: {error}"
            capture.setdefault("source_changed", None)
            capture.setdefault("engine_files_changed", None)
            if not capture["failure"]:
                capture["failure"] = "final source/engine verification failed: " + capture["final_verification_error"]
                capture["state"] = "cancelled" if interrupted else "failed"
            print(f"  {capture['failure']}", flush=True)
        try:
            write_json(path / "execution.json", capture)
        except OSError as error:
            print(f"  cannot write execution receipt: {error}", flush=True)
        release_lease(Path(snapshot_reuse["lease"]) if snapshot_reuse.get("lease") else None)
    if interrupted:
        raise KeyboardInterrupt
    return path, capture
