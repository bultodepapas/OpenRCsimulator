"""Exercise each locally tagged telemetry client against the installed receiver and its configured admission.

Run `check` from a checkout with all release tags (CI: fetch-depth 0). For a receiver without Git,
run `emit` in that checkout and supply its complete JSON output to `check --inventory -` in the
receiver's Python and service environment. The inventory contains tagged schema bytes and commit
IDs. Its provenance and completeness depend on the source checkout and transfer.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

CLIENT = "app/telemetry/telemetry_release.gd"
SCHEMA = "research/telemetry/contracts/batch.schema.json"
FIRST = "v0.2.9"
# The same admitted stable and preview syntax as the export gate, available during stdlib-only emit.
RELEASE_TAG = re.compile(r"v[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}(?:-(?:alpha|beta|rc)\.?[0-9]{1,3})?")
FORMAT = "openrc-retained-catalogues-v1"


def manifest_hash(tags):
    return hashlib.sha256(json.dumps(tags, separators=(",", ":"), sort_keys=True).encode("ascii")).hexdigest()


def git(repo, *args):
    # Disable lazy network fetches in partial clones. A missing local object is a gate failure.
    return subprocess.run(["git", "-c", "protocol.allow=never", "-C", str(repo), *args], check=True,
                          env={**os.environ, "GIT_NO_LAZY_FETCH": "1", "GIT_ALLOW_PROTOCOL": ""},
                          stdout=subprocess.PIPE).stdout


def collect(repo):
    refs = git(repo, "for-each-ref", "--sort=version:refname", "--format=%(objectname) %(refname:strip=2)",
               "refs/tags").splitlines()
    tags, schemas, blob_digests = [], {}, {}
    for ref in refs:
        oid, raw_tag = ref.split(b" ", 1)
        tag = os.fsdecode(raw_tag)
        if not RELEASE_TAG.fullmatch(tag):
            continue
        commit = git(repo, "rev-parse", oid.decode("ascii") + "^{commit}").decode("ascii").strip()
        entries = git(repo, "ls-tree", "-z", commit, "--", CLIENT, SCHEMA).split(b"\0")
        files = {}
        for entry in filter(None, entries):
            metadata, path = entry.split(b"\t", 1)
            mode, kind, blob = metadata.decode("ascii").split()
            files[path.decode("ascii")] = (mode, kind, blob)
        if CLIENT not in files:
            continue
        if SCHEMA not in files:
            raise ValueError(f"{tag}: shipped telemetry client is missing {SCHEMA}")
        for path in (CLIENT, SCHEMA):
            if files[path][:2] not in (("100644", "blob"), ("100755", "blob")):
                raise ValueError(f"{tag}: expected a regular tagged file at {path}")
        blob = files[SCHEMA][2]
        if blob not in blob_digests:
            source = git(repo, "cat-file", "blob", blob)
            digest = hashlib.sha256(source).hexdigest()
            schemas[digest] = source.decode("utf-8")
            blob_digests[blob] = digest
        tags.append({"tag": tag, "commit": commit, "sha256": blob_digests[blob]})
    return {"format": FORMAT, "tags": tags, "tags_sha256": manifest_hash(tags), "schemas": schemas}


def unique_fields(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("duplicate JSON field in catalogue inventory or schema")
        result[key] = value
    return result


def validate_refs(value):
    if isinstance(value, list):
        for item in value:
            validate_refs(item)
    if isinstance(value, dict):
        for key, item in value.items():
            if key in ("$ref", "$dynamicRef", "$recursiveRef") and not (isinstance(item, str) and item.startswith("#")):
                raise ValueError("tagged schema requires a reference outside its archived document")
            validate_refs(item)


def entries(bundle):
    if not isinstance(bundle, dict) or bundle.get("format") != FORMAT:
        raise ValueError("unrecognised retained catalogue format")
    tags, schemas = bundle.get("tags"), bundle.get("schemas")
    if not isinstance(tags, list) or not isinstance(schemas, dict):
        raise ValueError("missing tag or schema inventory")
    raw = {}
    for digest, source in schemas.items():
        if not isinstance(source, str):
            raise ValueError("invalid tagged schema source")
        data = source.encode("utf-8")
        if hashlib.sha256(data).hexdigest() != digest:
            raise ValueError("tagged schema SHA-256 mismatch")
        parsed = json.loads(data, object_pairs_hook=unique_fields)
        if not isinstance(parsed, dict):
            raise ValueError("invalid tagged schema document")
        validate_refs(parsed)
        raw[digest] = data
    result, seen, referenced = [], set(), set()
    for row in tags:
        if not isinstance(row, dict) or set(row) != {"tag", "commit", "sha256"}:
            raise ValueError("invalid tag inventory entry")
        tag, commit, digest = row["tag"], row["commit"], row["sha256"]
        if not isinstance(tag, str) or not RELEASE_TAG.fullmatch(tag) or tag in seen:
            raise ValueError("invalid or duplicate release tag")
        if not isinstance(commit, str) or not re.fullmatch(r"(?:[a-f0-9]{40}|[a-f0-9]{64})", commit):
            raise ValueError(f"{tag}: invalid tagged commit ID")
        if not isinstance(digest, str) or digest not in raw:
            raise ValueError(f"{tag}: missing tagged schema")
        seen.add(tag)
        referenced.add(digest)
        result.append((tag, commit, raw[digest]))
    if FIRST not in seen:
        raise ValueError(f"inventory lacks the first shipped client {FIRST}; use a checkout with full release tags")
    if bundle.get("tags_sha256") != manifest_hash(tags):
        raise ValueError("tag manifest SHA-256 mismatch")
    if referenced != set(raw):
        raise ValueError("inventory contains an unreferenced schema")
    return result


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="mode", required=True)
    emit = commands.add_parser("emit", help="write a portable inventory of tagged clients to stdout")
    emit.add_argument("--repo", type=Path, default=Path.cwd())
    check = commands.add_parser("check", help="validate every release in the installed receiver environment")
    source = check.add_mutually_exclusive_group()
    source.add_argument("--repo", type=Path, default=Path.cwd())
    source.add_argument("--inventory", help="trusted output of emit, file or - for stdin")
    args = parser.parse_args(argv)
    try:
        if args.mode == "check" and args.inventory:
            contents = sys.stdin.buffer.read() if args.inventory == "-" else Path(args.inventory).read_bytes()
            bundle = json.loads(contents, object_pairs_hook=unique_fields)
        else:
            bundle = collect(args.repo)
        releases = entries(bundle)
        if args.mode == "emit":
            print(json.dumps(bundle, sort_keys=True, separators=(",", ":")))
            return 0
        # Only the receiving environment needs the service package. Do not add a checkout to its import path.
        from openrc_telemetry.cli import check_release_tag
        from openrc_telemetry.config import Config
        config = Config.from_env()
        accepted = 0
        for tag, commit, schema in releases:
            ok, detail = check_release_tag(config, tag, client_schema_bytes=schema)
            print(f"{'ok' if ok else 'refused'}: {tag} commit={commit} {detail}", flush=True)
            accepted += int(ok)
        print(f"Accepted {accepted}/{len(releases)} retained release catalogues ({len(bundle['schemas'])} schemas)")
        return 0 if accepted == len(releases) else 2
    except (ImportError, OSError, UnicodeError, ValueError, subprocess.CalledProcessError) as exc:
        print(f"retained catalogue gate failed: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
