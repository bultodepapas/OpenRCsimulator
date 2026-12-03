#!/usr/bin/env python3
"""NK-10 cost ledger: make a disposable, instrumented copy of app/.

Copies <source>/app to <dest>/app (including .godot and native when present) and renames each listed
function to __ledger_<name>, adding a same-named wrapper that times it through res://__ledger/ledger_runtime.gd.
The repository's own app/ is never written. Every transform is computed before anything is copied; a refusal
names the file and function and writes nothing. See README.md.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass, field
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
MANIFEST_FORMAT = "openrc-nk10-ledger-copy v1"
BUCKETS_FORMAT = "openrc-nk10-buckets v1"
GROUPS = ("transaction", "session", "crossing", "callback", "observer")
RUNTIME_DIR = "__ledger"
RUNTIME_RES = "res://__ledger/ledger_runtime.gd"
CONST_NAME = "__Ledger"
CONST_LINE = f'const {CONST_NAME} := preload("{RUNTIME_RES}")'
PREFIX = "__ledger_"
SESSION_PROBE = Path("research/performance/session_probe.gd")
# Receivers through which instrumented functions call the kernel directly; Object methods are not kernel work.
KERNEL_CALL = re.compile(r"\b(?:_native|native|checker|integrator)\.([A-Za-z_]\w*)\s*\(")
NOT_KERNEL = {"has_method", "call", "callv", "call_deferred", "get", "set", "get_class", "is_class", "get_script",
              "free", "is_queued_for_deletion", "get_instance_id", "is_empty", "size", "duplicate", "append",
              "append_array", "slice", "resize"}
HEADER = re.compile(r"^(?:@(?:tool|icon|static_unload|abstract)\b|class_name\b|extends\b)")
IDENT = re.compile(r"^[A-Za-z_]\w*$")


class InstrumentError(ValueError):
    """A refusal: nothing has been written."""


@dataclass
class Line:
    raw: str
    code: str            # comments removed, string contents blanked (quotes kept)
    starts_logical: bool  # begins a new statement (not inside brackets, a string or a continuation)
    indent: str


@dataclass
class Signature:
    static: bool
    name: str
    line: int             # the func line
    end_line: int         # the line holding the header colon
    params: list[str]
    param_names: list[str]
    returns: str | None
    after_name: list[str]  # "(" ... ":" verbatim, one entry per source line
    inline_body: str
    kernel: list[str] = field(default_factory=list)


@dataclass
class FileResult:
    text: str
    functions: list[dict] = field(default_factory=list)


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def analyse(lines: list[str]) -> list[Line]:
    """Line-level GDScript structure: strings, comments, brackets and backslash continuations."""
    out: list[Line] = []
    depth = 0
    in_string: str | None = None
    continued = False
    for raw in lines:
        starts = depth == 0 and in_string is None and not continued
        code: list[str] = []
        j, n = 0, len(raw)
        while j < n:
            c = raw[j]
            if in_string is not None:
                if c == "\\":
                    j += 2
                    continue
                if raw.startswith(in_string, j):
                    code.append(in_string)
                    j += len(in_string)
                    in_string = None
                    continue
                j += 1
                continue
            if c == "#":
                break
            if c in "\"'":
                quote = c * 3 if raw.startswith(c * 3, j) else c
                in_string = quote
                code.append(quote)
                j += len(quote)
                continue
            if c in "([{":
                depth += 1
            elif c in ")]}":
                depth = max(0, depth - 1)
            code.append(c)
            j += 1
        if in_string is not None and len(in_string) == 1:
            in_string = None  # an unterminated one-line string is a parse error; do not let it leak
        text = "".join(code).rstrip("\r")
        continued = in_string is None and text.rstrip().endswith("\\")
        indent = raw[:len(raw) - len(raw.lstrip(" \t"))]
        out.append(Line(raw, text, starts, indent))
    return out


def _definition(name: str) -> re.Pattern:
    return re.compile(r"^(?P<annotations>(?:@\w+(?:\([^)]*\))?\s+)*)(?P<static>static\s+)?func\s+"
                      + re.escape(name) + r"\s*\(")


def find_definitions(info: list[Line], name: str) -> tuple[list[int], list[int]]:
    pattern = _definition(name)
    top, nested = [], []
    for index, line in enumerate(info):
        if not line.starts_logical:
            continue
        stripped = line.code.strip()
        if pattern.match(stripped):
            (top if line.indent == "" else nested).append(index)
    return top, nested


def parse_signature(lines: list[str], index: int, name: str, label: str) -> Signature:
    """Scan from the func line to the header colon, string- and comment-aware, across lines."""
    match = re.search(r"\bfunc\s+" + re.escape(name) + r"\s*\(", lines[index])
    if match is None:
        raise InstrumentError(f"{label}: cannot locate the signature of {name}")
    static = re.search(r"\bstatic\s+func\b", lines[index][:match.end()]) is not None
    open_col = match.end() - 1
    depth = 0
    in_string: str | None = None
    params: list[str] = []
    current: list[str] = []
    returns: list[str] = []
    stage = "params"
    after_name: list[str] = []
    row, col = index, open_col
    while row < len(lines):
        raw = lines[row]
        segment_start = col
        j = col
        comment = False
        while j < len(raw):
            c = raw[j]
            if in_string is not None:
                if c == "\\":
                    if stage == "params":
                        current.append(raw[j:j + 2])
                    j += 2
                    continue
                if raw.startswith(in_string, j):
                    if stage == "params":
                        current.append(in_string)
                    j += len(in_string)
                    in_string = None
                    continue
                if stage == "params":
                    current.append(c)
                j += 1
                continue
            if c == "#":
                comment = True
                break
            if c in "\"'":
                quote = c * 3 if raw.startswith(c * 3, j) else c
                in_string = quote
                if stage == "params":
                    current.append(quote)
                j += len(quote)
                continue
            if stage == "params":
                if c in "([{":
                    depth += 1
                    if depth == 1 and c == "(" and j == open_col and row == index:
                        j += 1
                        continue
                elif c in ")]}":
                    depth -= 1
                    if depth == 0:
                        params.append("".join(current))
                        current = []
                        stage = "returns"
                        j += 1
                        continue
                elif c == "," and depth == 1:
                    params.append("".join(current))
                    current = []
                    j += 1
                    continue
                current.append(c)
            else:
                if c in "([{":
                    depth += 1
                elif c in ")]}":
                    depth -= 1
                elif c == ":" and depth == 0:
                    after_name.append(raw[segment_start:j + 1])
                    tail = "".join(returns).strip()
                    if tail and not tail.startswith("->"):
                        raise InstrumentError(f"{label}: unexpected text before the header colon of {name}")
                    rtype = tail[2:].strip() if tail else None
                    if tail and not rtype:
                        raise InstrumentError(f"{label}: empty return type on {name}")
                    cleaned = [p.strip() for p in params]
                    if cleaned and cleaned[-1] == "":
                        cleaned.pop()  # trailing comma
                    if any(p == "" for p in cleaned):
                        raise InstrumentError(f"{label}: malformed parameter list on {name}")
                    names = []
                    for param in cleaned:
                        if param.startswith("..."):
                            raise InstrumentError(f"{label}: {name} has a variadic parameter; refusing to wrap")
                        found = re.match(r"[A-Za-z_]\w*", param)
                        if found is None:
                            raise InstrumentError(f"{label}: cannot read a parameter name of {name}: {param!r}")
                        names.append(found.group(0))
                    return Signature(static, name, index, row, cleaned, names, rtype, after_name,
                                     raw[j + 1:].strip())
                returns.append(c)
            j += 1
        if in_string is not None and len(in_string) == 1:
            raise InstrumentError(f"{label}: unterminated string in the signature of {name}")
        if comment and stage == "params":
            current.append(" ")
        after_name.append(raw[segment_start:])
        row += 1
        col = 0
        if stage == "params":
            current.append(" ")
    raise InstrumentError(f"{label}: the signature of {name} has no header colon")


def body_lines(info: list[Line], sig: Signature) -> list[int]:
    """Lines after the header up to the next top-level statement."""
    out = []
    for index in range(sig.end_line + 1, len(info)):
        line = info[index]
        if line.starts_logical and line.indent == "" and line.code.strip():
            break
        out.append(index)
    return out


def decoration_start(info: list[Line], index: int) -> int:
    """Topmost line of the comment/annotation block directly above a definition."""
    start = index
    while start > 0:
        above = info[start - 1]
        stripped = above.raw.strip()
        if not above.starts_logical or above.indent != "" or not stripped:
            break
        if not (stripped.startswith("#") or stripped.startswith("@")):
            break
        start -= 1
    return start


def header_end(info: list[Line]) -> int:
    """Index after the last header line (extends, class_name and class annotations)."""
    last = -1
    index = 0
    while index < len(info):
        line = info[index]
        stripped = line.code.strip()
        if not line.starts_logical or not stripped:
            index += 1
            continue
        if line.indent == "" and HEADER.match(stripped):
            end = index
            while end + 1 < len(info) and not info[end + 1].starts_logical:
                end += 1
            last = end
            index = end + 1
            continue
        break
    return last + 1


def detect_indent(info: list[Line], body: list[int]) -> str:
    for index in body:
        line = info[index]
        if line.starts_logical and line.code.strip() and line.indent:
            return line.indent
    for line in info:
        if line.starts_logical and line.code.strip() and line.indent:
            return line.indent
    return "\t"


def wrapper_lines(sig: Signature, bucket_index: int, bucket_id: str, indent: str) -> list[str]:
    head = list(sig.after_name)
    head[0] = ("static " if sig.static else "") + "func " + sig.name + head[0]
    call = f"{PREFIX}{sig.name}({', '.join(sig.param_names)})"
    out = [f"## NK-10 ledger wrapper (disposable copy only): bucket {bucket_index} = {bucket_id}."] + head
    out.append(f"{indent}{CONST_NAME}.enter({bucket_index})")
    if sig.returns == "void":
        out += [f"{indent}{call}", f"{indent}{CONST_NAME}.leave({bucket_index})"]
    else:
        out += [f"{indent}var __ledger_value: {sig.returns or 'Variant'} = {call}",
                f"{indent}{CONST_NAME}.leave({bucket_index})", f"{indent}return __ledger_value"]
    return out + ["", ""]


def transform_source(text: str, functions: list[tuple[str, int, str]], label: str) -> FileResult:
    """Rename and wrap each (function, bucket index, bucket id). Raises InstrumentError without side effects."""
    if CONST_NAME in text or f"func {PREFIX}" in text or RUNTIME_RES in text:
        raise InstrumentError(f"{label}: already instrumented")
    newline = "\r\n" if "\r\n" in text else "\n"
    lines = text.split(newline)
    info = analyse(lines)
    code = "\n".join(line.code for line in info)
    seen: set[str] = set()
    plans: list[tuple[Signature, int, str, list[int]]] = []
    for name, bucket_index, bucket_id in functions:
        if not IDENT.match(name) or name.startswith(PREFIX):
            raise InstrumentError(f"{label}: invalid function name {name!r}")
        if name in seen:
            raise InstrumentError(f"{label}: {name} is listed twice")
        seen.add(name)
        top, nested = find_definitions(info, name)
        if len(top) > 1:
            raise InstrumentError(f"{label}: {name} is defined {len(top)} times at top level")
        if not top:
            if nested:
                raise InstrumentError(f"{label}: {name} is defined only inside an inner class or nested scope")
            raise InstrumentError(f"{label}: function {name} not found")
        if find_definitions(info, PREFIX + name)[0]:
            raise InstrumentError(f"{label}: {PREFIX}{name} already exists")
        if re.search(r"\b(?:set|get)\s*=\s*" + re.escape(name) + r"\b", code):
            raise InstrumentError(f"{label}: {name} is a property setter/getter; refusing to wrap")
        sig = parse_signature(lines, top[0], name, label)
        body = body_lines(info, sig)
        scanned = "\n".join([analyse([sig.inline_body])[0].code] + [info[i].code for i in body])
        if re.search(r"\bawait\b", scanned):
            raise InstrumentError(f"{label}: {name} contains await; a wrapper would change its coroutine behaviour")
        if re.search(r"\bsuper\s*\(", scanned):
            raise InstrumentError(f"{label}: {name} calls super() implicitly by name; renaming would break it")
        start = decoration_start(info, top[0])
        decorations = " ".join(lines[i] for i in range(start, top[0] + 1))
        if re.search(r"@rpc\b", decorations):
            raise InstrumentError(f"{label}: {name} is an @rpc function; refusing to wrap")
        sig.kernel = sorted({m for m in KERNEL_CALL.findall(scanned) if m not in NOT_KERNEL})
        plans.append((sig, bucket_index, bucket_id, body))
    result = FileResult("")
    for sig, bucket_index, bucket_id, body in sorted(plans, key=lambda plan: plan[0].line, reverse=True):
        indent = detect_indent(info, body)
        renamed = re.sub(r"(\bfunc\s+)" + re.escape(sig.name) + r"(\s*\()", r"\g<1>" + PREFIX + sig.name + r"\g<2>",
                         lines[sig.line], count=1)
        if renamed == lines[sig.line]:
            raise InstrumentError(f"{label}: cannot rename {sig.name}")
        lines[sig.line] = renamed
        at = decoration_start(info, sig.line)
        lines[at:at] = wrapper_lines(sig, bucket_index, bucket_id, indent)
        result.functions.append({"function": sig.name, "bucket_index": bucket_index, "bucket": bucket_id,
                                 "static": sig.static, "returns": sig.returns, "parameters": sig.param_names,
                                 "kernel_calls": sig.kernel})
    insert_at = header_end(info)
    lines[insert_at:insert_at] = [CONST_LINE]
    result.functions.sort(key=lambda row: row["bucket_index"])
    result.text = newline.join(lines)
    return result


def load_buckets(path: Path) -> dict:
    table = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(table, dict) or table.get("format") != BUCKETS_FORMAT:
        raise InstrumentError(f"{path}: expected format {BUCKETS_FORMAT!r}")
    buckets = table.get("buckets")
    if not isinstance(buckets, list) or not buckets:
        raise InstrumentError(f"{path}: buckets must be a non-empty list")
    ids, pairs = set(), set()
    for row in buckets:
        if not isinstance(row, dict) or not all(isinstance(row.get(k), str) and row.get(k)
                                                for k in ("id", "group", "file", "function")):
            raise InstrumentError(f"{path}: every bucket needs string id, group, file and function: {row!r}")
        if row["group"] not in GROUPS:
            raise InstrumentError(f"{path}: {row['id']}: group must be one of {', '.join(GROUPS)}")
        if not row["file"].startswith("app/") or not row["file"].endswith(".gd") or ".." in row["file"]:
            raise InstrumentError(f"{path}: {row['id']}: file must be an app/*.gd path")
        extra = row.get("kernel_methods", [])
        if not isinstance(extra, list) or not all(isinstance(m, str) and IDENT.match(m) for m in extra):
            raise InstrumentError(f"{path}: {row['id']}: kernel_methods must be a list of method names")
        if row["id"] in ids or (row["file"], row["function"]) in pairs:
            raise InstrumentError(f"{path}: duplicate bucket {row['id']} or {row['file']}:{row['function']}")
        ids.add(row["id"])
        pairs.add((row["file"], row["function"]))
    if table.get("root") not in ids:
        raise InstrumentError(f"{path}: root must name one bucket id")
    entries = table.get("tick_entries", [])
    if not isinstance(entries, list) or any(e not in ids or e == table["root"] for e in entries):
        raise InstrumentError(f"{path}: tick_entries must name non-root bucket ids")
    return table


def plan_copy(source: Path, table: dict) -> tuple[dict[str, FileResult], dict[str, dict]]:
    """All transforms in memory. Returns {file: result} and {file: before/after hashes}."""
    by_file: dict[str, list[tuple[str, int, str]]] = {}
    for index, row in enumerate(table["buckets"]):
        by_file.setdefault(row["file"], []).append((row["function"], index, row["id"]))
    results, hashes = {}, {}
    for relative, functions in by_file.items():
        path = source / relative
        if not path.is_file():
            raise InstrumentError(f"{relative}: file not found")
        data = path.read_bytes()
        try:
            text = data.decode("utf-8")
        except UnicodeDecodeError as error:
            raise InstrumentError(f"{relative}: not UTF-8: {error}") from error
        results[relative] = transform_source(text, functions, relative)
        hashes[relative] = {"before_sha256": sha256_bytes(data),
                            "after_sha256": sha256_bytes(results[relative].text.encode("utf-8"))}
    check_inheritance(source, list(by_file))
    return results, hashes


def check_inheritance(source: Path, files: list[str]) -> None:
    """Two instrumented scripts in one inheritance chain would declare the ledger constant twice."""
    names, parents = {}, {}
    for relative in files:
        info = analyse((source / relative).read_text(encoding="utf-8").splitlines())
        for line in info[:header_end(info)]:
            code = line.code.strip()
            found = re.match(r"class_name\s+(\w+)(?:\s+extends\s+(.+))?$", code)
            if found:
                names[found.group(1)] = relative
                if found.group(2):
                    parents[relative] = found.group(2).strip()
            found = re.match(r"extends\s+(.+)$", code)
            if found:
                parents[relative] = found.group(1).strip()
    for child, parent in parents.items():
        target = names.get(parent)
        if parent.startswith('"') or parent.startswith("'"):
            # analyse() blanks string contents, so read the path from the raw file.
            raw = (source / child).read_text(encoding="utf-8")
            literal = re.search(r"^extends\s+[\"']res://([^\"']+)[\"']", raw, re.M)
            target = f"app/{literal.group(1)}" if literal else None
        if target in files and target != child:
            raise InstrumentError(f"{child}: extends instrumented {target}; one inheritance chain cannot carry "
                                  "two ledger constants")


def generated_table(table: dict, functions: dict[str, FileResult]) -> tuple[str, list[dict]]:
    kernel_by_bucket = {row["bucket"]: row["kernel_calls"] for result in functions.values() for row in result.functions}
    rows = []
    for index, row in enumerate(table["buckets"]):
        kernel = sorted(set(row.get("kernel_methods", [])) | set(kernel_by_bucket.get(row["id"], [])))
        rows.append({"index": index, "id": row["id"], "group": row["group"], "file": row["file"],
                     "function": row["function"], "kernel_methods": kernel})
    names = [row["id"] for row in table["buckets"]]
    root = names.index(table["root"])
    entries = [names.index(e) for e in table.get("tick_entries", [])]
    text = ("## Generated by research/native-kernel/ledger/instrument.py for one disposable copy. Do not edit.\n"
            "extends RefCounted\n\n"
            f"const ROOT := {root}\n"
            f"const TICK_ENTRIES := {json.dumps(entries)}\n"
            f"const NAMES := {json.dumps(names, ensure_ascii=True)}\n"
            f"const BUCKETS := {json.dumps(rows, ensure_ascii=True)}\n")
    return text, rows


def git_identity(source: Path) -> dict:
    def run(*args: str) -> str:
        try:
            return subprocess.run(["git", "-C", str(source), *args], check=True, capture_output=True,
                                  text=True).stdout.strip()
        except (OSError, subprocess.CalledProcessError):
            return ""
    status = run("status", "--porcelain", "--", "app", "research/performance/session_probe.gd")
    return {"commit": run("rev-parse", "HEAD"), "branch": run("rev-parse", "--abbrev-ref", "HEAD"),
            "app_dirty": bool(status), "app_dirty_paths": status.splitlines()[:50]}


def rebind_receipts(app: Path, hashes: dict[str, dict], dest: Path) -> list[dict]:
    """The native loader refuses a receipt whose mirrored sources differ; record and rebind instrumented files only."""
    records = []
    kernel = app / "native" / "kernel"
    if not kernel.is_dir():
        return records
    for receipt in sorted(kernel.glob("build-receipt*.json")):
        data = json.loads(receipt.read_text(encoding="utf-8"))
        changed = []
        for platform, row in (data.get("platforms") or {}).items():
            sources = row.get("mirrored_sources") if isinstance(row, dict) else None
            if not isinstance(sources, dict):
                continue
            for relative, digest in hashes.items():
                if relative not in sources:
                    continue
                if sources[relative] != digest["before_sha256"]:
                    raise InstrumentError(f"{receipt.name} ({platform}): {relative} was already stale before "
                                          "instrumentation; reinstall the native library in the source first")
                sources[relative] = digest["after_sha256"]
                changed.append({"platform": platform, "file": relative, "receipt_before": digest["before_sha256"],
                                "receipt_after": digest["after_sha256"]})
        if changed:
            before = sha256_file(receipt)
            ensure_inside(dest, receipt)
            receipt.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8", newline="\n")
            records.append({"receipt": str(receipt.relative_to(app.parent)).replace("\\", "/"),
                            "sha256_before": before, "sha256_after": sha256_file(receipt), "entries": changed})
    return records


FORBIDDEN_DRIVES = ("c:",)  # owner rule for the Windows workstation; tests may narrow it
LINK_CHECKED = ("", "native", ".godot")  # app itself and the trees whose files the copy may rewrite or reuse


def is_link(path: Path) -> bool:
    """Symbolic links, and on Windows junctions and other reparse points."""
    if path.is_symlink():
        return True
    isjunction = getattr(os.path, "isjunction", None)
    if isjunction is not None and isjunction(path):
        return True
    try:
        attributes = getattr(os.lstat(path), "st_file_attributes", 0)
    except OSError:
        return False
    return bool(attributes & getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0))


def refuse_links(app: Path) -> None:
    """A link under app/native or app/.godot would let the copy's writes or imports reach the source tree."""
    for name in LINK_CHECKED:
        top = app / name if name else app
        if not os.path.lexists(top):
            continue
        if is_link(top):
            raise InstrumentError(f"source {top} is a symbolic link or junction; copy a real directory instead")
        if not name:
            continue
        for directory, dirs, files in os.walk(top, followlinks=False):
            for entry in dirs + files:
                path = Path(directory) / entry
                if is_link(path):
                    raise InstrumentError(f"source {path} is a symbolic link or junction; the copy could write "
                                          "through it into the source tree; refusing")


def ensure_inside(dest: Path, path: Path) -> Path:
    """Every write must land inside --dest after resolving links."""
    resolved = path.resolve()
    if not resolved.is_relative_to(dest.resolve()):
        raise InstrumentError(f"refusing to write {path}: it resolves to {resolved}, outside --dest")
    return path


def validate_destination(source: Path, dest: Path) -> Path:
    given = str(dest).replace("\\", "/").lower()
    dest = dest.resolve()
    source = source.resolve()
    if any(dest.drive.lower() == d or given.startswith(d) or given.startswith(f"/{d[0]}/") for d in FORBIDDEN_DRIVES):
        raise InstrumentError("--dest must not be on C: (owner rule: copies go on F:, U: or D:)")
    if dest.exists():
        raise InstrumentError(f"--dest must not exist: {dest}")
    if dest.is_relative_to(source) or source.is_relative_to(dest):
        raise InstrumentError("--dest must not overlap the source tree")
    if not dest.parent.is_dir():
        raise InstrumentError(f"--dest parent does not exist: {dest.parent}")
    return dest


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--source", type=Path, required=True, help="repository root holding app/")
    parser.add_argument("--dest", type=Path, help="new directory for the copy (not inside the source, not on C:)")
    parser.add_argument("--buckets", type=Path, default=HERE / "buckets.json")
    parser.add_argument("--check", action="store_true", help="transform in memory and report; write nothing")
    args = parser.parse_args(argv)
    try:
        source = args.source.resolve()
        if not (source / "app" / "project.godot").is_file():
            raise InstrumentError(f"--source must hold app/project.godot: {source}")
        if (source / "app" / RUNTIME_DIR).exists():
            raise InstrumentError(f"source app/{RUNTIME_DIR} exists; the source must be pristine")
        refuse_links(source / "app")
        table = load_buckets(args.buckets)
        results, hashes = plan_copy(source, table)
        table_text, rows = generated_table(table, results)
        if args.check:
            print(json.dumps({"ok": True, "buckets": rows, "files": hashes, "omitted": table.get("omitted", [])},
                             indent=2))
            return 0
        if args.dest is None:
            raise InstrumentError("--dest is required unless --check is given")
        dest = validate_destination(source, args.dest)
        probe = source / SESSION_PROBE
        if not probe.is_file():
            raise InstrumentError(f"{SESSION_PROBE} not found")
        dest.mkdir()
        app = dest / "app"
        shutil.copytree(source / "app", app, symlinks=True)
        for relative, result in results.items():
            target = ensure_inside(dest, dest / relative)
            if is_link(target) or sha256_file(target) != hashes[relative]["before_sha256"]:
                raise InstrumentError(f"{relative} is a link or changed while copying; delete {dest} and rerun")
            target.write_bytes(result.text.encode("utf-8"))
        ledger = ensure_inside(dest, app / RUNTIME_DIR)
        ledger.mkdir()
        for name, origin in (("ledger_runtime.gd", HERE / "ledger_runtime.gd"),
                             ("ledger_probe.gd", HERE / "ledger_probe.gd"), ("session_probe.gd", probe)):
            shutil.copy2(origin, ensure_inside(dest, ledger / name))
        ensure_inside(dest, ledger / "ledger_table.gd").write_text(table_text, encoding="utf-8", newline="\n")
        receipts = rebind_receipts(app, hashes, dest)
        manifest = {
            "format": MANIFEST_FORMAT, "created_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
            "source": str(source), "source_git": git_identity(source), "dest": str(dest),
            "copied": {"godot_cache": (source / "app" / ".godot").is_dir(),
                       "native": (source / "app" / "native").is_dir()},
            "root": table["root"], "tick_entries": table.get("tick_entries", []), "buckets": rows, "omitted": table.get("omitted", []),
            "buckets_sha256": sha256_file(args.buckets),
            "files": {relative: {**hashes[relative], "functions": results[relative].functions} for relative in results},
            "runtime": {name: sha256_file(ledger / name) for name in sorted(os.listdir(ledger))},
            "session_probe": {"source": str(SESSION_PROBE).replace("\\", "/"), "sha256": sha256_file(probe)},
            "receipt_rebinding": receipts,
            "scope": "Disposable measurement copy. Wrapped functions are behaviour-preserving by construction; "
                     "verify_identical.py must still show identical session fingerprints before a row is used. "
                     "Rebound receipt entries only let the unchanged native binary load beside instrumented "
                     "GDScript; they are not a qualification.",
        }
        ensure_inside(dest, dest / "ledger-manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8",
                                                   newline="\n")
        print(f"NK-10 ledger copy: {app}")
        print(f"  {len(rows)} buckets in {len(results)} files; manifest {dest / 'ledger-manifest.json'}")
        if receipts:
            print(f"  rebound {sum(len(r['entries']) for r in receipts)} mirrored-source entries in "
                  f"{len(receipts)} native receipt(s) of the copy")
        return 0
    except (InstrumentError, OSError, json.JSONDecodeError) as error:
        print(f"NK-10 instrument: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
