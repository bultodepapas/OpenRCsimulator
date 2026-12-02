"""Package readable licensing notices without changing a signed application.

The bundle establishes notice consistency, not ownership or full license closure.
Historical archives may omit it; new desktop exports must include it.
"""
from __future__ import annotations

import argparse
from contextlib import nullcontext
import hashlib
import json
from pathlib import Path
import posixpath
import re
import stat
import subprocess
import unicodedata
from urllib.parse import quote
import zipfile

FORMAT = "openrc-legal-notices-v1"
PREFIX = "legal/"
DOCUMENTS = ("LICENSE", "LICENSING.md", "TRADEMARKS.md", "ASSET-LICENSES.md")
HELPER = "tools/release/legal_notices.py"
FILENAMES = frozenset((*DOCUMENTS, "README.txt", "THIRD-PARTY-NOTICES.txt", "manifest.json"))
MAX_FILE = 4 * 1024 * 1024
MAX_TOTAL = 8 * 1024 * 1024
MAX_MANIFEST = 256 * 1024
MAX_SOURCES = 512
SOURCE_ENCODINGS = {
    # Retained original author note uses Windows punctuation. Hash the original
    # bytes; disclose its UTF-8 display conversion in the readable collection.
    "app/assets/landscape/night-lighting/licenses/mikodrak-YoudBetterReadMe.txt": "cp1252",
}
HEX = re.compile(r"[0-9a-f]{64}\Z")
COMMIT = re.compile(r"(?:[0-9a-f]{40}|[0-9a-f]{64})\Z")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"duplicate legal manifest key: {key}")
        result[key] = value
    return result


def identity(data):
    return {"sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)}


def looks_like_legal(name):
    # Detect aliases before accepting an otherwise absent historical bundle.
    parts = [part.rstrip(" .") if part not in (".", "..") else part
             for part in name.replace("\\", "/").split("/")]
    target = posixpath.normpath("/".join(parts)).lstrip("/")
    while target.startswith("../"):
        target = target[3:]
    return target.split("/", 1)[0].casefold() == "legal"


def check_archive_paths(infos):
    """An outside alias or link must not overwrite a validated notice on extract."""
    require(len(infos) <= 10000, "too many ZIP members accompanying legal notices")
    aliases = {}
    files = set()
    paths = []
    for info in infos:
        name = info.filename
        canonical = name[:-1] if info.is_dir() else name
        parts = canonical.split("/")
        require(name == info.orig_filename and not name.startswith("/") and "\\" not in name
                and ":" not in name and not any(ord(c) < 32 or ord(c) == 127 for c in name)
                and all(part not in ("", ".", "..") and part == part.rstrip(" .") for part in parts),
                "unsafe ZIP path accompanying legal notices")
        mode = stat.S_IFMT(info.external_attr >> 16)
        require(mode in ((0, stat.S_IFDIR) if info.is_dir() else (0, stat.S_IFREG)),
                "ZIP link or special file accompanying legal notices")
        for end in range(1, len(parts) + 1):
            parent = "/".join(parts[:end])
            key = unicodedata.normalize("NFD", parent).casefold()
            previous = aliases.setdefault(key, parent)
            require(previous == parent, "ZIP path aliases accompanying legal notices")
        if not info.is_dir():
            require(canonical not in files, "duplicate ZIP member accompanying legal notices")
            files.add(canonical)
        paths.append(parts)
    for parts in paths:
        require(not any("/".join(parts[:end]) in files for end in range(1, len(parts))),
                "ZIP file is a parent accompanying legal notices")


def notice_path(name):
    parts = name.split("/")
    if (not name.startswith("app/") or any(p in ("", ".", "..") for p in parts)
            or "\\" in name or ":" in name):
        return False
    base = parts[-1].lower()
    return (Path(base).suffix in (".txt", ".md", "")
            and (any(part.lower() in ("licenses", "licences") for part in parts[:-1])
                 or any(word in base for word in ("license", "licence", "copying", "notice", "credits", "ofl", "source"))))


def tracked_sources(root):
    """Keep new untracked root documents out of supposedly clean tagged exports."""
    names = subprocess.check_output(
        ["git", "-C", str(root), "ls-files", "-z", "--", *DOCUMENTS, HELPER, "app/"]
    ).decode("utf-8").split("\0")
    tracked = set(filter(None, names))
    missing = set((*DOCUMENTS, HELPER)) - tracked
    require(not missing, "legal notice inputs must be Git-tracked before export: " + ", ".join(sorted(missing)))
    selected = sorted(set(DOCUMENTS) | {name for name in tracked if notice_path(name)})
    require(len(selected) <= MAX_SOURCES, "too many legal notice sources")
    return selected


def read_source(root, name):
    path = root / name
    require(path.is_file() and not path.is_symlink(), f"not a regular legal notice: {name}")
    require(path.resolve().is_relative_to(root.resolve()), f"legal notice escapes source tree: {name}")
    before = path.stat()
    require(0 < before.st_size <= MAX_FILE, f"empty or oversized legal notice: {name}")
    with path.open("rb") as stream:
        data = stream.read(MAX_FILE + 1)
    after = path.stat()
    require(len(data) == before.st_size and (before.st_size, before.st_mtime_ns) ==
            (after.st_size, after.st_mtime_ns), f"legal notice changed while reading: {name}")
    return data


def build_bundle(root, source):
    commit, worktree = source.get("commit"), source.get("worktree_sha256")
    require(isinstance(commit, str) and COMMIT.fullmatch(commit), "invalid legal source commit")
    require(isinstance(worktree, str) and HEX.fullmatch(worktree), "invalid legal source worktree identity")
    names = tracked_sources(root)
    inputs = {name: read_source(root, name) for name in names}
    require(sum(map(len, inputs.values())) <= MAX_TOTAL, "legal source notices exceed size limit")
    base = f"https://github.com/bultodepapas/OpenRCsimulator/blob/{commit}/"
    result = {name: inputs[name] for name in DOCUMENTS}
    for data in result.values():
        data.decode("utf-8-sig")
    result["README.txt"] = (
        "OpenRC Simulator licensing notices\n\n"
        "Code uses MIT where covered. Assets and marks retain their own terms.\n"
        "Read LICENSING.md, ASSET-LICENSES.md and TRADEMARKS.md.\n"
        "These are copies of source documents; repository-relative references\n"
        f"can be resolved from {base}\n"
        "For a dirty development build, its local changes may not be public there.\n\n"
        "THIRD-PARTY-NOTICES.txt collects tracked application notice texts\n"
        "selected by notice filenames and license directories.\n"
        "Other resource-specific notices and native dependency notices still apply.\n"
        "This collection is not a complete asset audit or a grant of missing rights.\n"
        "manifest.json binds these notice bytes to the declared source identity;\n"
        "it does not authenticate a publisher or prove license compliance.\n"
    ).encode("utf-8")
    sections = [b"Tracked application resource notices\n\n"
                b"Original notice texts follow. Existing licenses and permissions remain applicable.\n"]
    for name in names:
        if name in DOCUMENTS:
            continue
        encoding = SOURCE_ENCODINGS.get(name, "utf-8-sig")
        text = inputs[name].decode(encoding)
        conversion = (f"Source encoding: {encoding}; displayed as UTF-8. Original byte digest in manifest.\n"
                      if name in SOURCE_ENCODINGS else "")
        sections.extend((f"\n\n===== {name} =====\n{conversion}".encode("utf-8"), text.encode("utf-8"),
                         f"\nSource: {base}{quote(name, safe='/')}\n".encode("utf-8")))
    result["THIRD-PARTY-NOTICES.txt"] = b"".join(sections)
    manifest = {"format": FORMAT, "source_commit": commit, "source_worktree_sha256": worktree,
                "files": {name: identity(data) for name, data in sorted(result.items())},
                "source_notices": {name: identity(data) for name, data in sorted(inputs.items())}}
    result["manifest.json"] = (json.dumps(manifest, indent=2, sort_keys=True) + "\n").encode("utf-8")
    validate_bundle(result)
    return result


def validate_bundle(files):
    require(set(files) == FILENAMES, "incomplete or unexpected legal bundle files")
    require(all(isinstance(data, bytes) and 0 < len(data) <= MAX_FILE for data in files.values()),
            "empty or oversized legal bundle member")
    require(sum(map(len, files.values())) <= MAX_TOTAL, "legal bundle exceeds size limit")
    for payload in files.values():
        payload.decode("utf-8-sig")
    require(len(files["manifest.json"]) <= MAX_MANIFEST, "legal manifest exceeds size limit")
    data = json.loads(files["manifest.json"].decode("utf-8"), object_pairs_hook=unique_object)
    require(isinstance(data, dict) and set(data) == {
        "format", "source_commit", "source_worktree_sha256", "files", "source_notices"},
        "invalid legal manifest fields")
    require(data["format"] == FORMAT and isinstance(data["source_commit"], str)
            and COMMIT.fullmatch(data["source_commit"]), "invalid legal manifest identity")
    require(isinstance(data["source_worktree_sha256"], str) and HEX.fullmatch(data["source_worktree_sha256"]),
            "invalid legal worktree identity")
    expected = {name: identity(payload) for name, payload in files.items() if name != "manifest.json"}
    require(data["files"] == expected, "legal bundle digest or size mismatch")
    sources = data["source_notices"]
    require(isinstance(sources, dict) and len(sources) <= MAX_SOURCES and set(DOCUMENTS) <= set(sources),
            "invalid legal source inventory")
    for name, row in sources.items():
        require(name in DOCUMENTS or notice_path(name), "unexpected legal source path")
        require(isinstance(row, dict) and set(row) == {"sha256", "bytes"}
                and isinstance(row["sha256"], str) and HEX.fullmatch(row["sha256"])
                and type(row["bytes"]) is int and 0 < row["bytes"] <= MAX_FILE,
                "invalid legal source digest")
    for name in DOCUMENTS:
        require(sources[name] == expected[name], "root legal document differs from its source identity")
    return data


def stage(root, destination, source):
    files = build_bundle(root, source)
    require(not destination.resolve().is_relative_to((root / "app").resolve()),
            "legal output must stay outside app")
    destination.mkdir(parents=True, exist_ok=False)
    for name, data in files.items():
        with (destination / name).open("xb") as stream:
            stream.write(data)
    return files


def staged_files(directory):
    require(directory.is_dir() and not directory.is_symlink(), "missing regular staged legal directory")
    require({p.name for p in directory.iterdir()} == FILENAMES, "unexpected staged legal files")
    files = {name: read_source(directory, name) for name in FILENAMES}
    validate_bundle(files)
    return files


def append_to_zip(archive, directory):
    files = staged_files(directory)
    require(not any(looks_like_legal(info.filename) for info in archive.infolist()),
            "ZIP already contains legal notices")
    check_archive_paths(archive.infolist())
    for name, data in sorted(files.items()):
        info = zipfile.ZipInfo(PREFIX + name)
        info.create_system = 3
        info.external_attr = (stat.S_IFREG | 0o644) << 16
        info.compress_type = zipfile.ZIP_DEFLATED
        archive.writestr(info, data)


def verify_archive(path_or_archive, *, expected=None, required=False):
    context = nullcontext(path_or_archive) if isinstance(path_or_archive, zipfile.ZipFile) else zipfile.ZipFile(path_or_archive)
    with context as archive:
        files = {}
        infos = archive.infolist()
        present = any(looks_like_legal(info.filename) for info in infos)
        require(present or not required, "missing legal notices in release archive")
        if not present:
            return None
        check_archive_paths(infos)
        for info in infos:
            name = info.filename
            if not (name.casefold() == "legal" or name.casefold().startswith(PREFIX)):
                continue
            require(name.startswith(PREFIX), "noncanonical legal ZIP path")
            mode = stat.S_IFMT(info.external_attr >> 16)
            if name == PREFIX:
                require(info.is_dir() and mode in (0, stat.S_IFDIR) and info.file_size == 0,
                        "invalid legal ZIP directory")
                continue
            leaf = name[len(PREFIX):]
            require(leaf in FILENAMES and leaf not in files, "unexpected or duplicate legal ZIP member")
            require(not info.is_dir() and mode in (0, stat.S_IFREG) and not info.flag_bits & 1
                    and info.compress_type in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED)
                    and 0 < info.file_size <= MAX_FILE, "unsafe legal ZIP member")
            with archive.open(info) as stream:
                payload = stream.read(MAX_FILE + 1)
            require(len(payload) == info.file_size, "legal ZIP member size mismatch")
            files[leaf] = payload
        data = validate_bundle(files)
        require(expected is None or files == expected, "packaged legal notices differ from the reviewed source")
        return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--inputs", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    try:
        captured = json.loads(args.inputs.read_text(encoding="utf-8"), object_pairs_hook=unique_object)
        require(captured.get("format") == "openrc-release-inputs-v1", "invalid release input snapshot")
        actual = subprocess.check_output(["git", "-C", str(args.root), "rev-parse", "HEAD"], text=True).strip()
        require(actual == captured["source"]["commit"], "legal source commit changed during export")
        stage(args.root.resolve(), args.output, captured["source"])
        print("Readable licensing notices staged; asset-rights clearance remains separate")
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        parser.exit(1, f"legal notices: {error}\n")


if __name__ == "__main__":
    main()
